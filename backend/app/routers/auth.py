from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from pydantic import BaseModel

from app.core.database import get_db
from app.core.security import hash_password, verify_password, create_access_token, get_current_user
from app.models.user import User
from app.models.room import RoomMember
from app.models.photo import UserFaceProfile, PhotoMatch
from app.models.schemas_auth import SignupRequest, LoginRequest, TokenResponse, UserResponse

router = APIRouter(prefix="/auth", tags=["auth"])


class DeleteAccountRequest(BaseModel):
    password: str  # required re-confirmation before deleting account


@router.post("/signup", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
def signup(payload: SignupRequest, db: Session = Depends(get_db)):
    existing = db.query(User).filter(User.email == payload.email).first()
    if existing:
        raise HTTPException(status_code=400, detail="Email already registered")

    user = User(
        email=payload.email,
        hashed_password=hash_password(payload.password),
        display_name=payload.display_name,
    )
    db.add(user)
    db.commit()
    db.refresh(user)

    token = create_access_token(user.id)
    return TokenResponse(access_token=token)


@router.post("/login", response_model=TokenResponse)
def login(payload: LoginRequest, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.email == payload.email).first()
    if not user or not verify_password(payload.password, user.hashed_password):
        raise HTTPException(status_code=401, detail="Incorrect email or password")

    token = create_access_token(user.id)
    return TokenResponse(access_token=token)


@router.get("/me", response_model=UserResponse)
def get_me(current_user: User = Depends(get_current_user)):
    return current_user


@router.delete("/account", status_code=status.HTTP_200_OK)
def delete_account(
    payload: DeleteAccountRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Permanently deletes the authenticated user's account and all associated data:
    - Face profile embedding (user_face_profiles)
    - Room memberships (room_members)
    - Photo match records (photo_matches)
    - The user account itself (users)

    Requires the user's password for re-confirmation. Does NOT delete uploaded
    room photos from storage (those belong to the room, not the individual user).
    """
    if not verify_password(payload.password, current_user.hashed_password):
        raise HTTPException(status_code=401, detail="Incorrect password")

    # Delete in dependency order to satisfy foreign key constraints
    db.query(UserFaceProfile).filter(UserFaceProfile.user_id == current_user.id).delete()
    db.query(PhotoMatch).filter(PhotoMatch.user_id == current_user.id).delete()
    db.query(RoomMember).filter(RoomMember.user_id == current_user.id).delete()
    db.delete(current_user)
    db.commit()

    return {"status": "ok", "message": "Account and all associated data deleted."}
