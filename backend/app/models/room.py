import uuid
import enum
from datetime import datetime, timezone

from sqlalchemy import Column, String, DateTime, ForeignKey, Enum, Boolean
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.core.database import Base


class UploadPermission(str, enum.Enum):
    ANYONE = "anyone"
    CREATOR_ONLY = "creator_only"


class Room(Base):
    __tablename__ = "rooms"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    code = Column(String(6), unique=True, nullable=False, index=True)
    name = Column(String, nullable=True)
    creator_id = Column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False)

    # Chosen once at creation time. This is the single source of truth the
    # upload endpoint checks server-side - never trust a client-sent flag.
    upload_permission = Column(Enum(UploadPermission), nullable=False, default=UploadPermission.ANYONE)

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))

    members = relationship("RoomMember", back_populates="room", cascade="all, delete-orphan")
    photos = relationship("Photo", back_populates="room", cascade="all, delete-orphan")


class RoomMember(Base):
    __tablename__ = "room_members"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    room_id = Column(UUID(as_uuid=True), ForeignKey("rooms.id"), nullable=False)
    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False)
    is_creator = Column(Boolean, default=False)

    # Biometric consent gate. A user cannot have their face embedded/matched
    # against room photos until this is set. Enforced in the join + upload
    # + embedding worker logic, not just shown as a UI checkbox.
    consent_accepted_at = Column(DateTime(timezone=True), nullable=True)

    joined_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))

    room = relationship("Room", back_populates="members")
