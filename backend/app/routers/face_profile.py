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
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Backend-driven face profile enrollment supporting Face ID-style multi-angle
    captures (Front, Left, Right) or single photo fallback.
    
    Workflow:
    1. Receives 1 to 5 photo captures in memory.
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

    angle_labels = ["Front", "Left Angle", "Right Angle", "Additional Pose", "Additional Pose"]
    all_embeddings: list[list[float]] = []

    for idx, f in enumerate(input_files):
        label = angle_labels[idx] if idx < len(angle_labels) else f"Photo {idx + 1}"
        contents = await f.read()

        if len(contents) > MAX_IMAGE_SIZE_BYTES:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"{label} photo is too large (maximum size is 25 MB).",
            )
        if len(contents) == 0:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"{label} photo is empty.",
            )

        try:
            faces = face_engine.detect_and_embed(contents)
        except Exception as e:
            logger.error(f"Error during face processing for {label}: {e}")
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Could not process image format for {label}. Please upload standard JPEG or PNG photos.",
            )
        finally:
            del contents
            gc.collect()

        if len(faces) == 0:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"No face detected in {label} photo. Please ensure your face is clearly visible and well-lit.",
            )

        if len(faces) > 1:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Multiple faces detected in {label} photo. Please ensure only you are in the frame.",
            )

        # Ensure face is sufficiently close/clear (not a distant speck)
        bbox = faces[0].get("bbox", [0, 0, 0, 0])
        bw, bh = bbox[2], bbox[3]
        if bw < 40 or bh < 40:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Face in {label} photo is too small or distant. Please hold the camera closer.",
            )

        emb = faces[0]["embedding"]
        if len(emb) != 512:
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=f"Face embedding generation produced an invalid vector for {label}.",
            )

        all_embeddings.append(emb)

    if not all_embeddings:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No valid face embeddings could be generated.",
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
    logger.info(f"User {current_user.id} face profile enrolled with {len(all_embeddings)} angles.")
    return {
        "status": "ok",
        "message": f"Face profile registered successfully with {len(all_embeddings)} angle representations.",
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
