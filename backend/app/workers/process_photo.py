import json
import logging
import numpy as np
from sqlalchemy.orm import Session

from app.core.database import SessionLocal
from app.core.config import settings
from app.models.photo import Photo, FaceEmbedding, UserFaceProfile, PhotoMatch, ProcessingStatus
from app.models.room import RoomMember
from app.services import face_engine, storage

logger = logging.getLogger(__name__)


def _cosine_similarity(a: list[float], b: list[float]) -> float:
    """Pure-numpy cosine similarity. Both vectors must be 512-dim."""
    va = np.asarray(a, dtype=np.float32)
    vb = np.asarray(b, dtype=np.float32)
    denom = np.linalg.norm(va) * np.linalg.norm(vb)
    if denom < 1e-8:
        return 0.0
    return float(np.dot(va, vb) / denom)


def process_photo_job(
    photo_id: str,
    client_embeddings: list[dict] | None = None,
    photo_bytes: bytes | None = None,
):
    """
    Background worker that extracts face embeddings and matches them against
    enrolled room members across all enrolled angles.
    """
    db: Session = SessionLocal()
    try:
        photo = db.query(Photo).filter(Photo.id == photo_id).first()
        if not photo:
            return

        photo.status = ProcessingStatus.PROCESSING
        db.commit()

        # ── 1. Obtain face embeddings (client-provided or backend-detected) ────
        faces = client_embeddings or []
        if not faces:
            # Run server-side face detection
            data = photo_bytes
            if data is None:
                data = storage.download_bytes(photo.storage_key)
            if data and not photo.encrypted:
                try:
                    faces = face_engine.detect_and_embed(data)
                except Exception as err:
                    logger.error(f"Server face detection failed for photo {photo_id}: {err}")
                    faces = []

        embedding_rows = []
        for face in faces:
            emb = face.get("embedding", [])
            if len(emb) != 512:
                continue
            bbox = face.get("bbox", [0, 0, 0, 0])
            bbox_x = face.get("bbox_x", bbox[0] if len(bbox) > 0 else 0)
            bbox_y = face.get("bbox_y", bbox[1] if len(bbox) > 1 else 0)
            bbox_w = face.get("bbox_w", bbox[2] if len(bbox) > 2 else 0)
            bbox_h = face.get("bbox_h", bbox[3] if len(bbox) > 3 else 0)

            row = FaceEmbedding(
                photo_id=photo.id,
                embedding=emb,
                bbox_x=int(bbox_x),
                bbox_y=int(bbox_y),
                bbox_w=int(bbox_w),
                bbox_h=int(bbox_h),
            )
            db.add(row)
            embedding_rows.append(row)

        photo.faces_detected = len(embedding_rows)
        db.flush()

        # ── 2. Match against consenting room members across all enrolled angles ─
        consenting_members = (
            db.query(RoomMember)
            .filter(
                RoomMember.room_id == photo.room_id,
                RoomMember.consent_accepted_at.isnot(None),
            )
            .all()
        )

        for member in consenting_members:
            profile = (
                db.query(UserFaceProfile)
                .filter(UserFaceProfile.user_id == member.user_id)
                .first()
            )
            if not profile:
                continue  # user hasn't enrolled a face yet

            # Collect all enrolled angle embeddings (multi-angle representation)
            user_embeddings: list[list[float]] = []
            if profile.embeddings:
                try:
                    parsed = json.loads(profile.embeddings)
                    if isinstance(parsed, list):
                        user_embeddings = [p for p in parsed if isinstance(p, list) and len(p) == 512]
                except Exception:
                    pass

            if not user_embeddings and profile.embedding is not None:
                user_embeddings = [list(profile.embedding)]

            if not user_embeddings:
                continue

            best_score = 0.0
            for emb_row in embedding_rows:
                photo_face_emb = list(emb_row.embedding)
                for u_emb in user_embeddings:
                    score = _cosine_similarity(u_emb, photo_face_emb)
                    if score > best_score:
                        best_score = score

            if best_score >= settings.FACE_MATCH_THRESHOLD:
                score_int = int(best_score * 10000)
                existing_match = (
                    db.query(PhotoMatch)
                    .filter(
                        PhotoMatch.photo_id == photo.id,
                        PhotoMatch.user_id == member.user_id,
                    )
                    .first()
                )
                if existing_match:
                    if score_int > (existing_match.similarity_score or 0):
                        existing_match.similarity_score = score_int
                else:
                    match = PhotoMatch(
                        photo_id=photo.id,
                        user_id=member.user_id,
                        similarity_score=score_int,
                    )
                    db.add(match)

        # ── 3. Mark done ──────────────────────────────────────────────────────
        photo.status = ProcessingStatus.DONE
        db.commit()

    except Exception as e:
        logger.error(f"Error processing photo {photo_id}: {e}")
        db.rollback()
        photo = db.query(Photo).filter(Photo.id == photo_id).first()
        if photo:
            photo.status = ProcessingStatus.FAILED
            db.commit()
    finally:
        db.close()
