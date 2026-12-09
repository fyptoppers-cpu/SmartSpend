"""Single source of 'today' (Asia/Karachi). Tests may monkeypatch `today`."""
from datetime import date, datetime
from zoneinfo import ZoneInfo

from app.core.config import settings

_TZ = ZoneInfo(settings.app_timezone)  # needs the `tzdata` package on Windows


def now() -> datetime:
    return datetime.now(_TZ)


def today() -> date:
    return now().date()
