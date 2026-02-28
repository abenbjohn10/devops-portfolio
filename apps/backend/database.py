import os
import asyncio
from sqlalchemy.ext.asyncio import create_async_engine, AsyncSession
from sqlalchemy.orm import sessionmaker, declarative_base

DATABASE_URL = os.getenv(
    "DATABASE_URL",
    "postgresql+asyncpg://taskuser:taskpassword@localhost:5432/taskdb",
)

engine = create_async_engine(DATABASE_URL, echo=False, pool_pre_ping=True)
AsyncSessionLocal = sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)
Base = declarative_base()


async def get_db():
    async with AsyncSessionLocal() as session:
        yield session


async def wait_for_db(retries: int = 10, delay: float = 2.0):
    """Retry DB connection on startup — handles slow Postgres containers."""
    from sqlalchemy import text
    for attempt in range(retries):
        try:
            async with engine.begin() as conn:
                await conn.execute(text("SELECT 1"))
            return
        except Exception as exc:
            if attempt == retries - 1:
                raise RuntimeError(f"Database never became ready: {exc}") from exc
            await asyncio.sleep(delay)
