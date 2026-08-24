from uuid import UUID
from datetime import datetime
from pydantic import BaseModel

from app.models.photo import ProcessingStatus


class PhotoUploadResponse(BaseModel):
    id: UUID
    status: ProcessingStatus
    encrypted: bool
    created_at: datetime

    class Config:
        from_attributes = True


class MyPhotoResponse(BaseModel):
    photo_id: UUID
    signed_url: str           # points to encrypted ciphertext; client decrypts
    similarity_score: float
    encrypted: bool
    created_at: datetime
