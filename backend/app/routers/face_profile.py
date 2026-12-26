import gc
import json
import logging
from datetime import datetime, timezone
import numpy as np

from fastapi import APIRouter, Depends, HTTPException, UploadFile, File, Form, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import get_current_user
from app.models.user import User
from app.models.photo import UserFaceProfile
from app.services import face_engine

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/face-profile", tags=["face-profile"])

MAX_IMAGE_SIZE_BYTES = 25 * 1024 * 1024  # 25 MB


class FaceProfileEnrollRequest(BaseModel):
    consent_accepted: bool
    embedding: list[float] = Field(..., min_length=512, max_length=512)


@router.post("/upload", status_code=status.HTTP_201_CREATED)
async def enroll_face_profile_from_photos(
    files: list[UploadFile] = File(None),
    file: UploadFile = File(None),
    consent_accepted: bool = Form(True),
    min_embeddings: int = Form(1, ge=1, le=15),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Backend-driven face profile enrollment supporting Face ID-style multi-angle
    captures (Front, Left, Right) or 1-3 gallery photos.

    Workflow:
    1. Receives photo captures in memory.
    2. Runs face detection + ArcFace embedding extraction on each.
    3. Validates exactly one clear face per sample.
    4. Computes normalized composite embedding + stores full multi-angle set.
    5. Discards raw image bytes immediately from RAM.

    PRIVACY: Photos are NEVER written to disk and NEVER saved to Supabase Storage.
    """
    if not consent_accepted:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="You must consent to face data processing to register a face profile.",
        )

    # Collect input files (supports both list 'files' and single 'file')
    input_files = []
    if files:
        input_files.extend(files)
    if file:
        input_files.append(file)

    if not input_files:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No photo files provided for enrollment.",
        )

    # Default allows 1-3 gallery photos while guided live capture can request more
    required_embeddings = min(min_embeddings, len(input_files))

    all_embeddings: list[list[float]] = []
    skipped = 0

    for idx, f in enumerate(input_files):
        label = f"Frame {idx + 1}"
        contents = await f.read()

        if len(contents) > MAX_IMAGE_SIZE_BYTES:
            logger.warning(f"Enrollment {label} too large ({len(contents)} bytes) — skipping.")
            del contents
            skipped += 1
            continue
        if len(contents) == 0:
            logger.warning(f"Enrollment {label} is empty — skipping.")
            del contents
            skipped += 1
            continue

        try:
            faces = face_engine.detect_and_embed(contents)
        except Exception as e:
            logger.warning(f"Face processing failed for enrollment {label}: {e} — skipping.")
            faces = []
        finally:
            del contents
            gc.collect()

        if len(faces) == 0:
            logger.debug(f"No face in enrollment {label} — skipping.")
            skipped += 1
            continue

        if len(faces) > 1:
            logger.debug(f"Multiple faces in enrollment {label} — skipping.")
            skipped += 1
            continue

        bbox = faces[0].get("bbox", [0, 0, 0, 0])
        bw, bh = bbox[2], bbox[3]
        if bw < 40 or bh < 40:
            logger.debug(f"Face too small in enrollment {label} (bbox {bw}×{bh}) — skipping.")
            skipped += 1
            continue

        emb = faces[0]["embedding"]
        if len(emb) != 512:
            logger.warning(f"Invalid embedding length ({len(emb)}) for enrollment {label} — skipping.")
            skipped += 1
            continue

        all_embeddings.append(emb)

    if len(all_embeddings) < required_embeddings:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                f"Enrollment produced only {len(all_embeddings)} valid face embedding(s) "
                f"from {len(input_files)} frame(s) ({skipped} rejected). "
                f"At least {required_embeddings} are required. "
                "Please re-enroll with better lighting and ensure your face is clearly visible."
            ),
        )

    # Compute normalized composite embedding for primary vector column
    avg_vec = np.mean(np.array(all_embeddings, dtype=np.float32), axis=0)
    norm = np.linalg.norm(avg_vec)
    primary_embedding = (avg_vec / (norm if norm > 1e-8 else 1.0)).tolist()

    # Serialize multi-angle embeddings to JSON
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
        f"User {current_user.id} enrolled with {len(all_embeddings)} embeddings "
        f"({skipped} frames skipped) from {len(input_files)} submitted."
    )
    return {
        "status": "ok",
        "embeddings_count": len(all_embeddings),
        "skipped_count": skipped,
        "message": (
            f"Face profile registered successfully with {len(all_embeddings)} "
            f"angle representation(s)."
        ),
    }


@router.post("", status_code=status.HTTP_201_CREATED)
def register_face_profile(
    body: FaceProfileEnrollRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Fallback JSON endpoint for pre-computed 512-dim embedding vector."""
    if not body.consent_accepted:
        raise HTTPException(
            status_code=400,
            detail="You must consent to face data processing to register a face profile.",
        )

    embedding = body.embedding
    profile = db.query(UserFaceProfile).filter(UserFaceProfile.user_id == current_user.id).first()
    if profile:
        profile.embedding = embedding
        profile.embeddings = json.dumps([embedding])
    else:
        profile = UserFaceProfile(
            user_id=current_user.id,
            embedding=embedding,
            embeddings=json.dumps([embedding]),
        )
        db.add(profile)

    db.commit()
    return {"status": "ok", "message": "Face profile registered"}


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
    Privacy-preserving helper for web clients without on-device WASM/ONNX yet.
    Extracts 512-dim ArcFace embeddings + bounding boxes strictly in RAM and
    discards the raw image bytes immediately (NEVER saved to disk or storage).
    The web client then encrypts the photo with AES-256-GCM before uploading.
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
