from alembic import context
from sqlalchemy import create_engine

from app.core.config import settings

# Engine is built here (not from alembic.ini) so passwords never pass through ini interpolation.
# APP_ENV=test → TEST_DATABASE_URL, otherwise DATABASE_URL.


def run_migrations_online() -> None:
    engine = create_engine(settings.effective_database_url, connect_args={"connect_timeout": 10})
    with engine.connect() as connection:
        context.configure(connection=connection)
        with context.begin_transaction():
            context.run_migrations()


if context.is_offline_mode():
    raise SystemExit("Offline mode is not used in this project; run against a database.")
run_migrations_online()
