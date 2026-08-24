import json
import uuid
from datetime import datetime, timezone

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, UploadFile, File, Form, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import get_current_user
from app.models.user import User
from app.models.room import Room, RoomMember, UploadPermission
from app.models.photo import Photo, PhotoMatch, ProcessingStatus
from app.models.schemas_photo import PhotoUploadResponse, MyPhotoResponse
from app.services import storage
from app.workers.process_photo import process_photo_job

router = APIRouter(prefix="/rooms/{room_id}/photos", tags=["photos"])

MAX_FILE_SIZE_BYTES = 25 * 1024 * 1024  # 25 MB


@router.post("", response_model=PhotoUploadResponse, status_code=status.HTTP_201_CREATED)
async def upload_photo(
    room_id: str,
    background_tasks: BackgroundTasks,
    file: UploadFile = File(...),
    embeddings_json: str | None = Form(None),
    encrypted: bool = Form(False),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Upload a photo into a room.
    The photo is stored in private Supabase Storage and face embeddings are
    extracted (either provided by client or automatically on backend) to match
    room members.
    """
    room = db.query(Room).filter(Room.id == room_id).first()
    if not room:
        raise HTTPException(status_code=404, detail="Room not found")

    member = (
        db.query(RoomMember)
        .filter(RoomMember.room_id == room_id, RoomMember.user_id == current_user.id)
        .first()
    )
    # Self-heal creator membership if needed
    if not member and room.creator_id == current_user.id:
        member = RoomMember(
            room_id=room.id,
            user_id=current_user.id,
            is_creator=True,
            consent_accepted_at=datetime.now(timezone.utc),
        )
        db.add(member)
        db.commit()
        db.refresh(member)

    if not member:
        raise HTTPException(status_code=403, detail="Not a member of this room")

    # Server-side enforcement of upload permission.
    is_creator = member.is_creator or (room.creator_id == current_user.id)
    if room.upload_permission == UploadPermission.CREATOR_ONLY and not is_creator:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the room creator can upload photos in this room.",
        )

    contents = await file.read()
    if len(contents) > MAX_FILE_SIZE_BYTES:
        raise HTTPException(status_code=400, detail="File too large (max 25MB)")
    if len(contents) == 0:
        raise HTTPException(status_code=400, detail="Empty file uploaded")

    client_embeddings = None
    if embeddings_json:
        try:
            parsed = json.loads(embeddings_json)
            if isinstance(parsed, list):
                client_embeddings = parsed
        except Exception:
            pass

    # Store blob in private Supabase bucket
    ext = file.filename.split(".")[-1] if file.filename and "." in file.filename else "jpg"
    storage_key = f"rooms/{room_id}/{uuid.uuid4()}.{ext}"
    try:
        content_type = file.content_type or "image/jpeg"
        storage.upload_bytes(storage_key, contents, content_type=content_type)
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Storage upload failed: {str(e)}")

    photo = Photo(
        room_id=room_id,
        uploader_id=current_user.id,
        storage_key=storage_key,
        status=ProcessingStatus.PENDING,
        encrypted=encrypted,
    )
    db.add(photo)
    db.commit()
    db.refresh(photo)

    # Face detection + matching runs as background task
    background_tasks.add_task(
        process_photo_job,
        str(photo.id),
        client_embeddings=client_embeddings,
        photo_bytes=contents,
    )

    return photo


@router.get("/mine", response_model=list[MyPhotoResponse])
def get_my_matched_photos(
    room_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Returns ONLY photos matched to the current authenticated user, as
    signed URLs.
    """
    room = db.query(Room).filter(Room.id == room_id).first()
    if not room:
        raise HTTPException(status_code=404, detail="Room not found")

    member = (
        db.query(RoomMember)
        .filter(RoomMember.room_id == room_id, RoomMember.user_id == current_user.id)
        .first()
    )
    if not member and room.creator_id == current_user.id:
        member = RoomMember(
            room_id=room.id,
            user_id=current_user.id,
            is_creator=True,
            consent_accepted_at=datetime.now(timezone.utc),
        )
        db.add(member)
        db.commit()

    if not member:
        raise HTTPException(status_code=403, detail="Not a member of this room")

    matches = (
        db.query(PhotoMatch, Photo)
        .join(Photo, Photo.id == PhotoMatch.photo_id)
        .filter(PhotoMatch.user_id == current_user.id, Photo.room_id == room_id)
        .all()
    )

    results = []
    for match, photo in matches:
        try:
            signed_url = storage.generate_signed_url(photo.storage_key)
            results.append(MyPhotoResponse(
                photo_id=photo.id,
                signed_url=signed_url,
                similarity_score=match.similarity_score / 10000.0,
                created_at=photo.created_at,
                encrypted=photo.encrypted,
            ))
        except Exception:
            continue
    return results
