import gc
import hashlib
import json
import logging
import numpy as np

from fastapi import APIRouter, Depends, HTTPException, UploadFile, File, Form, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import get_current_user
from app.models.user import User
from app.models.photo import UserFaceProfile
from app.services import face_engine, liveness_challenge

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/face-profile", tags=["face-profile"])

MAX_IMAGE_SIZE_BYTES = 25 * 1024 * 1024  # 25 MB


@router.get("/challenge", status_code=status.HTTP_200_OK)
def get_enrollment_challenge(
    current_user: User = Depends(get_current_user),
):
    """
    Issue a short-lived (120 s), single-use live selfie pose challenge required
    for POST /face-profile/upload. Raw embedding submission has been removed to
    prevent impersonation via arbitrary vectors.
    """
    return liveness_challenge.issue_challenge(str(current_user.id))


@router.post("/upload", status_code=status.HTTP_201_CREATED)
async def enroll_face_profile_from_photos(
    challenge_token: str = Form(...),
    files: list[UploadFile] = File(None),
    file: UploadFile = File(None),
    consent_accepted: bool = Form(False),
    min_embeddings: int = Form(3, ge=3, le=15),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Server-verified live selfie challenge enrollment.

    Requires:
      1. Explicit `consent_accepted=true`.
      2. A valid, unused, non-expired `challenge_token` from GET /face-profile/challenge.
      3. At least 3 distinct live selfie frames spanning center, left, and right
         poses of the same person.

    All image bytes are processed strictly in RAM and discarded immediately;
    only the resulting 512-dim ArcFace embeddings are stored in Postgres.

    LIMITATION: Server-side pose checks cannot fully stop high-res video replay,
    rotated printed photos, or deepfake/virtual-camera injection.
    """
    if not consent_accepted:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="You must consent to face data processing to register a face profile.",
        )

    try:
        liveness_challenge.verify_and_consume_challenge(challenge_token, str(current_user.id))
    except ValueError as err:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(err))

    input_files = []
    if files:
        input_files.extend(files)
    if file:
        input_files.append(file)

    if len(input_files) < 3:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least 3 live selfie frames (center, left, right) are required.",
        )

    seen_hashes: set[str] = set()
    accepted_samples: list[dict] = []
    skipped = 0

    for idx, f in enumerate(input_files):
        label = f"Frame {idx + 1}"
        contents = await f.read()

        if len(contents) > MAX_IMAGE_SIZE_BYTES or len(contents) == 0:
            del contents
            skipped += 1
            continue

        digest = hashlib.sha256(contents).hexdigest()
        if digest in seen_hashes:
            logger.debug(f"Duplicate enrollment {label} rejected.")
            del contents
            skipped += 1
            continue
        seen_hashes.add(digest)

        try:
            faces = face_engine.detect_and_embed(contents)
        except Exception as e:
            logger.warning(f"Face processing failed for enrollment {label}: {e} — skipping.")
            faces = []
        finally:
            del contents
            gc.collect()

        if len(faces) != 1:
            skipped += 1
            continue

        bbox = faces[0].get("bbox", [0, 0, 0, 0])
        if bbox[2] < 40 or bbox[3] < 40:
            skipped += 1
            continue

        emb = faces[0]["embedding"]
        if len(emb) != 512:
            skipped += 1
            continue

        yaw_ratio = liveness_challenge.estimate_yaw_ratio(faces[0].get("kps"))
        accepted_samples.append({"embedding": emb, "yaw_ratio": yaw_ratio})

    required_embeddings = min(min_embeddings, len(input_files))
    if len(accepted_samples) < required_embeddings:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                f"Enrollment produced only {len(accepted_samples)} valid unique face frame(s) "
                f"from {len(input_files)} submitted ({skipped} rejected). "
                f"At least {required_embeddings} are required."
            ),
        )

    ok, reason = liveness_challenge.validate_challenge_frames(accepted_samples)
    if not ok:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=reason)

    all_embeddings = [s["embedding"] for s in accepted_samples]
    avg_vec = np.mean(np.array(all_embeddings, dtype=np.float32), axis=0)
    norm = np.linalg.norm(avg_vec)
    primary_embedding = (avg_vec / (norm if norm > 1e-8 else 1.0)).tolist()
    embeddings_json_str = json.dumps(all_embeddings)

    profile = db.query(UserFaceProfile).filter(UserFaceProfile.user_id == current_user.id).first()
    if profile:
        profile.embedding = primary_embedding
        profile.embeddings = embeddings_json_str
    else:
        profile = UserFaceProfile(
            user_id=current_user.id,
            embedding=primary_embedding,
            embeddings=embeddings_json_str,
        )
        db.add(profile)

    db.commit()
    logger.info(
        f"User {current_user.id} enrolled via live challenge with {len(all_embeddings)} "
        f"embeddings ({skipped} frames skipped) from {len(input_files)} submitted."
    )
    return {
        "status": "ok",
        "embeddings_count": len(all_embeddings),
        "skipped_count": skipped,
        "message": (
            f"Face profile registered via live selfie challenge with {len(all_embeddings)} "
            f"angle representation(s)."
        ),
    }


@router.get("/status")
def get_face_profile_status(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Returns whether the current user has an enrolled face profile."""
    profile = db.query(UserFaceProfile).filter(UserFaceProfile.user_id == current_user.id).first()
    if profile:
        return {
            "enrolled": True,
            "enrolled_at": profile.created_at.isoformat() if profile.created_at else None,
        }
    return {"enrolled": False, "enrolled_at": None}


@router.delete("", status_code=status.HTTP_200_OK)
def delete_face_profile(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Permanently deletes the current user's face embedding."""
    profile = db.query(UserFaceProfile).filter(UserFaceProfile.user_id == current_user.id).first()
    if not profile:
        raise HTTPException(status_code=404, detail="No face profile found to delete.")
    db.delete(profile)
    db.commit()
    return {"status": "ok", "message": "Face profile deleted successfully"}


@router.post("/detect-embeddings", status_code=status.HTTP_200_OK)
async def detect_embeddings_in_ram(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
):
    """
    Web helper for clients without an in-browser face model.
    The unencrypted photo is sent to the server, processed strictly in RAM to
    extract 512-dim ArcFace embeddings + bounding boxes, and discarded right
    away (never written to disk or object storage).
    """
    contents = await file.read()
    if len(contents) == 0:
        raise HTTPException(status_code=400, detail="Empty file uploaded.")
    if len(contents) > MAX_IMAGE_SIZE_BYTES:
        raise HTTPException(status_code=400, detail="File too large (max 25MB).")

    try:
        faces = face_engine.detect_and_embed(contents)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    except Exception as e:
        logger.error(f"RAM embedding extraction failed: {e}")
        raise HTTPException(status_code=500, detail="Face detection failed on server.")
    finally:
        del contents
        gc.collect()

    formatted = []
    for f in faces:
        emb = f.get("embedding", [])
        if len(emb) != 512:
            continue
        bbox = f.get("bbox", [0, 0, 0, 0])
        formatted.append({
            "embedding": emb,
            "bbox_x": int(bbox[0]) if len(bbox) > 0 else 0,
            "bbox_y": int(bbox[1]) if len(bbox) > 1 else 0,
            "bbox_w": int(bbox[2]) if len(bbox) > 2 else 0,
            "bbox_h": int(bbox[3]) if len(bbox) > 3 else 0,
            "det_score": float(f.get("det_score", 1.0)),
        })

    return {"faces_detected": len(formatted), "embeddings": formatted}
