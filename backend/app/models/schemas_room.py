from uuid import UUID
from datetime import datetime
from typing import Optional
from pydantic import BaseModel

from app.models.room import UploadPermission


class RoomCreateRequest(BaseModel):
    name: Optional[str] = None
    upload_permission: UploadPermission = UploadPermission.ANYONE


class RoomJoinRequest(BaseModel):
    code: str
    # Must be explicitly true. This is the biometric consent gate -
    # the user is agreeing their face may be embedded and matched
    # against photos uploaded to this room.
    consent_accepted: bool


class RoomResponse(BaseModel):
    id: UUID
    code: str
    name: Optional[str]
    upload_permission: UploadPermission
    creator_id: UUID
    created_at: datetime
    is_creator: bool = False

    class Config:
        from_attributes = True


class RoomMemberResponse(BaseModel):
    id: UUID
    user_id: UUID
    is_creator: bool
    consent_accepted_at: Optional[datetime]
    joined_at: datetime

    class Config:
        from_attributes = True


class MyRoomResponse(BaseModel):
    """
    Room entry returned for the current user's room history.
    Includes both room data and the user's membership context.
    """
    id: UUID
    code: str
    name: Optional[str]
    upload_permission: UploadPermission
    creator_id: UUID
    created_at: datetime
    is_creator: bool
    joined_at: datetime

    class Config:
        from_attributes = True
