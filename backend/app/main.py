import logging

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text

from app.ai.categorization import get_categorizer
from app.core.config import settings
from app.core.db import engine
from app.core.errors import register_error_handlers
from app.routers import admin, auth, health, wallet

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("smartspend")

app = FastAPI(title="SmartSpend AI API", version="0.3.0")
if settings.cors_origin_regex:
    # D26: lets the Flutter web dev build (http://localhost:<port>) call the API. Auth is a Bearer
    # header, not cookies, so credentials stay off.
    app.add_middleware(CORSMiddleware, allow_origin_regex=settings.cors_origin_regex,
                       allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE"],
                       allow_headers=["Authorization", "Content-Type"], allow_credentials=False, max_age=600)
register_error_handlers(app)
app.include_router(auth.router)
app.include_router(wallet.router)
app.include_router(admin.router)
app.include_router(health.router)


@app.on_event("startup")
def _warm_up() -> None:
    get_categorizer()  # load the model once at startup, not on the first request


@app.get("/health", tags=["health"])
def health():
    try:
        with engine.connect() as conn:
            db_time = conn.execute(text("SELECT now()")).scalar_one()
    except Exception as exc:
        logger.error("Database check failed: %s", type(exc).__name__)
        return JSONResponse(status_code=503, content={"api": "ok", "database": "error", "db_time": None})
    return {"api": "ok", "database": "connected", "db_time": db_time.isoformat(),
            "categorizer": get_categorizer().name}
