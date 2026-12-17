from decimal import Decimal
from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    app_env: str = "dev"  # dev | test
    database_url: str
    test_database_url: str | None = None
    jwt_secret: str = Field(min_length=32)
    jwt_expire_minutes: int = 60
    app_timezone: str = "Asia/Karachi"
    max_txn_amount: Decimal = Decimal("10000000.00")
    categorizer_adapter: str = "tfidf_lr"  # tfidf_lr | keyword
    categorizer_model_path: str = "../ml/models/categorizer_tfidf_lr_v1.joblib"
    admin_seed_name: str = "SmartSpend Admin"
    admin_seed_email: str | None = None
    admin_seed_password: str | None = None
    # D26: browser origins allowed by CORS (Flutter web dev run on a random localhost port). Empty = CORS off.
    cors_origin_regex: str = r"^http://(localhost|127\.0\.0\.1)(:\d{1,5})?$"

    @property
    def effective_database_url(self) -> str:
        if self.app_env == "test":
            if not self.test_database_url:
                raise RuntimeError("APP_ENV=test but TEST_DATABASE_URL is not set")
            return self.test_database_url
        return self.database_url


@lru_cache
def get_settings() -> Settings:
    return Settings()


settings = get_settings()
