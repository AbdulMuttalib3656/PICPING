import random
from sqlalchemy.orm import Session

from app.models.room import Room


def generate_unique_room_code(db: Session, max_attempts: int = 20) -> str:
    """Generates a random 6-digit code, retrying on collision."""
    for _ in range(max_attempts):
        code = f"{random.randint(0, 999999):06d}"
        exists = db.query(Room).filter(Room.code == code).first()
        if not exists:
            return code
    raise RuntimeError("Could not generate a unique room code after several attempts")
