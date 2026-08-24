import uuid
import enum
from datetime import datetime, timezone

from sqlalchemy import Column, String, DateTime, ForeignKey, Enum, Integer, Boolean
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship
from pgvector.sqlalchemy import Vector

from app.core.database import Base


class ProcessingStatus(str, enum.Enum):
    PENDING = "pending"
    PROCESSING = "processing"
    DONE = "done"
    FAILED = "failed"


class Photo(Base):
    __tablename__ = "photos"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    room_id = Column(UUID(as_uuid=True), ForeignKey("rooms.id"), nullable=False)
    uploader_id = Column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False)

    # Path/key inside the Supabase bucket - never a public URL. Signed URLs are
    # generated on demand when a user is authorized to view a match.
    storage_key = Column(String, nullable=False)

    status = Column(Enum(ProcessingStatus), default=ProcessingStatus.PENDING, nullable=False)
    faces_detected = Column(Integer, default=0)

    # True for all photos uploaded by the new client (AES-256-GCM encrypted before upload).
    # The server stores and serves the encrypted ciphertext only — it cannot read the content.
    encrypted = Column(Boolean, default=True, server_default="true", nullable=False)

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))

    room = relationship("Room", back_populates="photos")
    embeddings = relationship("FaceEmbedding", back_populates="photo", cascade="all, delete-orphan")


class FaceEmbedding(Base):
    """
    One row per detected face within an uploaded photo.
    embedding: 512-dim ArcFace vector (computed on-device by the uploader's phone).
    The server never runs face detection — it only stores and matches these vectors.
    """
    __tablename__ = "face_embeddings"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    photo_id = Column(UUID(as_uuid=True), ForeignKey("photos.id"), nullable=False)
    embedding = Column(Vector(512), nullable=False)
    bbox_x = Column(Integer)
    bbox_y = Column(Integer)
    bbox_w = Column(Integer)
    bbox_h = Column(Integer)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))

    photo = relationship("Photo", back_populates="embeddings")


class UserFaceProfile(Base):
    """
    A user's own reference face embedding, generated on-device and sent to the
    server as a pre-computed 512-dim vector. The source photo is NEVER uploaded.
    Used to match against photo embeddings server-side (pure cosine similarity).
    """
    __tablename__ = "user_face_profiles"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False, unique=True)
    embedding = Column(Vector(512), nullable=False)
    embeddings = Column(String, nullable=True)  # JSON-serialized list of multi-angle 512-dim vectors
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))


class PhotoMatch(Base):
    """
    Result of matching a user's face profile against a photo's detected faces.
    This table is the server-side enforcement point for "view only your own
    matches" - queries for a user's photos always filter through this table
    scoped to that user_id, never returning other users' matches.
    """
    __tablename__ = "photo_matches"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    photo_id = Column(UUID(as_uuid=True), ForeignKey("photos.id"), nullable=False)
    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False)
    similarity_score = Column(Integer)  # stored as int(score*10000) for indexing simplicity
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))
