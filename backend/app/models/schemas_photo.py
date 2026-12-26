from uuid import UUID
from datetime import datetime
from pydantic import BaseModel, ConfigDict

from app.models.photo import ProcessingStatus


class PhotoUploadResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    status: ProcessingStatus
    encrypted: bool
    created_at: datetime


class RoomPhotoStatusResponse(BaseModel):
    """Privacy-safe photo metadata (no signed URLs or plaintext)."""
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    uploader_id: UUID
    status: ProcessingStatus
    faces_detected: int
    encrypted: bool
    created_at: datetime


class RoomStatsResponse(BaseModel):
    members_count: int
    total_photos: int
    processed_photos: int
    pending_photos: int
    failed_photos: int
    faces_detected: int
    my_matches: int


class MyPhotoResponse(BaseModel):
    photo_id: UUID
    signed_url: str           # points to encrypted ciphertext; client decrypts
    similarity_score: float
    encrypted: bool
    created_at: datetime
