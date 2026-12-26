"""
Central configuration. All values are pulled from environment variables
(loaded from `.env` in development). Nothing sensitive is hardcoded here.
"""
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    # Database
    DATABASE_URL: str

    # Supabase Storage (file storage - card-free free tier)
    SUPABASE_URL: str
    SUPABASE_SERVICE_ROLE_KEY: str
    SUPABASE_STORAGE_BUCKET: str = "facelinkai-photos"

    # Auth
    JWT_SECRET_KEY: str
    JWT_ALGORITHM: str = "HS256"
    JWT_EXPIRE_MINUTES: int = 10080

    # App
    ENVIRONMENT: str = "development"
    CORS_ORIGINS: str = "http://localhost:3000,http://localhost:5173,https://picping.vercel.app"
    FACE_MATCH_THRESHOLD: float = 0.50
    SIGNED_URL_EXPIRE_SECONDS: int = 3600

    @property
    def cors_origins_list(self) -> list[str]:
        origins = [
            o.strip().rstrip("/")
            for o in self.CORS_ORIGINS.split(",")
            if o.strip()
        ]
        for required in (
            "https://picping.vercel.app",
            "http://localhost:5173",
            "http://localhost:3000",
        ):
            if required not in origins:
                origins.append(required)
        return origins

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")


settings = Settings()
