from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text

from app.core.config import settings
from app.core.database import Base, engine
from app.routers import auth, rooms, photos, face_profile
from app.services import storage

# Import models so SQLAlchemy's metadata knows about all tables before create_all
from app.models import user, room, photo  # noqa: F401

app = FastAPI(
    title="PICPING API",
    description="Privacy-first face-matching photo sharing backend. "
                "Photos are encrypted client-side with AES-256-GCM; the server stores and serves "
                "encrypted blobs only and matches L2-normalized 512-dim ArcFace embeddings.",
    version="2.1.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins_list,
    allow_origin_regex=r"^https://picping(-[a-z0-9-]+)?\.vercel\.app$",
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(rooms.router)
app.include_router(photos.router)
app.include_router(face_profile.router)


@app.on_event("startup")
def on_startup():
    # 1. Enable pgvector extension if available
    try:
        with engine.begin() as conn:
            conn.execute(text("CREATE EXTENSION IF NOT EXISTS vector;"))
    except Exception:
        pass

    # 2. Ensure all database tables exist
    Base.metadata.create_all(bind=engine)

    # 3. Ensure columns exist on tables
    try:
        with engine.begin() as conn:
            conn.execute(
                text("ALTER TABLE photos ADD COLUMN IF NOT EXISTS encrypted boolean DEFAULT false NOT NULL;")
            )
            conn.execute(
                text("ALTER TABLE user_face_profiles ADD COLUMN IF NOT EXISTS embeddings text;")
            )
    except Exception:
        pass

    # 4. Ensure Supabase Storage bucket exists
    storage.ensure_bucket_exists()


@app.get("/health")
def health_check():
    return {
        "status": "ok",
        "app": "PICPING",
        "version": "2.1.0",
        "environment": settings.ENVIRONMENT,
    }
