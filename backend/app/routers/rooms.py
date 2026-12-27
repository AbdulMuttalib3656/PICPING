from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import get_current_user
from app.models.user import User
from app.models.room import Room, RoomMember
from app.models.photo import Photo, PhotoMatch
from app.models.schemas_room import (
    RoomCreateRequest,
    RoomJoinRequest,
    RoomResponse,
    RoomMemberResponse,
    MyRoomResponse,
)
from app.services.rate_limit import (
    client_ip,
    enforce_rate_limit,
    room_join_ip_limiter,
    room_join_user_limiter,
)
from app.services.room_code import generate_unique_room_code

router = APIRouter(prefix="/rooms", tags=["rooms"])


@router.post("", response_model=RoomResponse, status_code=status.HTTP_201_CREATED)
def create_room(
    payload: RoomCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    code = generate_unique_room_code(db)
    room = Room(
        code=code,
        name=payload.name,
        creator_id=current_user.id,
        upload_permission=payload.upload_permission,
    )
    db.add(room)
    db.flush()

    # Creator is auto-joined with consent recorded
    member = RoomMember(
        room_id=room.id,
        user_id=current_user.id,
        is_creator=True,
        consent_accepted_at=datetime.now(timezone.utc),
    )
    db.add(member)
    db.commit()
    db.refresh(room)

    return RoomResponse(
        id=room.id,
        code=room.code,
        name=room.name,
        upload_permission=room.upload_permission,
        creator_id=room.creator_id,
        created_at=room.created_at,
        is_creator=True,
    )


@router.post("/join", response_model=RoomResponse)
def join_room(
    payload: RoomJoinRequest,
    request: Request,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    ip = client_ip(request)
    enforce_rate_limit(
        room_join_user_limiter,
        f"user:{current_user.id}",
        "Too many room join attempts. Please wait a minute and try again.",
    )
    enforce_rate_limit(
        room_join_ip_limiter,
        f"ip:{ip}",
        "Too many room join attempts from this network. Please wait and try again.",
    )
    if not payload.consent_accepted:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="You must accept the face-matching consent notice to join a room.",
        )

    clean_code = payload.code.strip()
    room = db.query(Room).filter(Room.code == clean_code).first()
    if not room:
        raise HTTPException(
            status_code=404,
            detail=f"Room with code '{clean_code}' not found.",
        )

    existing = (
        db.query(RoomMember)
        .filter(RoomMember.room_id == room.id, RoomMember.user_id == current_user.id)
        .first()
    )
    if existing:
        return RoomResponse(
            id=room.id,
            code=room.code,
            name=room.name,
            upload_permission=room.upload_permission,
            creator_id=room.creator_id,
            created_at=room.created_at,
            is_creator=existing.is_creator,
        )

    is_creator = room.creator_id == current_user.id
    member = RoomMember(
        room_id=room.id,
        user_id=current_user.id,
        is_creator=is_creator,
        consent_accepted_at=datetime.now(timezone.utc),
    )
    db.add(member)
    db.commit()

    return RoomResponse(
        id=room.id,
        code=room.code,
        name=room.name,
        upload_permission=room.upload_permission,
        creator_id=room.creator_id,
        created_at=room.created_at,
        is_creator=is_creator,
    )


@router.get("/mine", response_model=list[MyRoomResponse])
def get_my_rooms(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    memberships = (
        db.query(RoomMember, Room)
        .join(Room, Room.id == RoomMember.room_id)
        .filter(RoomMember.user_id == current_user.id)
        .order_by(RoomMember.joined_at.desc())
        .all()
    )
    return [
        MyRoomResponse(
            id=room.id,
            code=room.code,
            name=room.name,
            upload_permission=room.upload_permission,
            creator_id=room.creator_id,
            created_at=room.created_at,
            is_creator=member.is_creator or (room.creator_id == current_user.id),
            joined_at=member.joined_at,
        )
        for member, room in memberships
    ]


@router.get("/{room_id}/members", response_model=list[RoomMemberResponse])
def list_members(
    room_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    _require_membership(db, room_id, current_user.id)
    members = db.query(RoomMember).filter(RoomMember.room_id == room_id).all()
    return members


@router.delete("/{room_id}/leave", status_code=status.HTTP_200_OK)
def leave_room_and_withdraw_consent(
    room_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Withdraw biometric consent for a room and leave it.
    Deletes the user's RoomMember record and all PhotoMatch entries for this room.
    """
    room = db.query(Room).filter(Room.id == room_id).first()
    if not room:
        raise HTTPException(status_code=404, detail="Room not found")

    member = (
        db.query(RoomMember)
        .filter(RoomMember.room_id == room_id, RoomMember.user_id == current_user.id)
        .first()
    )
    if not member:
        raise HTTPException(status_code=404, detail="Not a member of this room")

    photo_ids = [
        row[0] for row in db.query(Photo.id).filter(Photo.room_id == room_id).all()
    ]
    if photo_ids:
        (
            db.query(PhotoMatch)
            .filter(
                PhotoMatch.user_id == current_user.id,
                PhotoMatch.photo_id.in_(photo_ids),
            )
            .delete(synchronize_session=False)
        )

    db.delete(member)
    db.commit()

    return {
        "status": "ok",
        "message": "Consent withdrawn, room left, and match records deleted.",
    }


def _require_membership(db: Session, room_id: str, user_id) -> RoomMember:
    room = db.query(Room).filter(Room.id == room_id).first()
    if not room:
        raise HTTPException(status_code=404, detail="Room not found")

    member = (
        db.query(RoomMember)
        .filter(RoomMember.room_id == room_id, RoomMember.user_id == user_id)
        .first()
    )
    if not member and room.creator_id == user_id:
        member = RoomMember(
            room_id=room.id,
            user_id=user_id,
            is_creator=True,
            consent_accepted_at=datetime.now(timezone.utc),
        )
        db.add(member)
        db.commit()
        db.refresh(member)

    if not member:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Not a member of this room",
        )
    return member
