# syntax=docker/dockerfile:1.7
# Production image for the TrialSentinel API (also used for migrations and data restore).
#   docker build -t trialsentinel-api:local .
ARG PYTHON_VERSION=3.12
ARG UV_VERSION=0.12.13

FROM ghcr.io/astral-sh/uv:${UV_VERSION} AS uv

# ---- build: resolve the locked dependencies into a virtual environment ----------------
FROM python:${PYTHON_VERSION}-slim-bookworm AS build
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/app/.venv
WORKDIR /app
COPY pyproject.toml uv.lock ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --locked --no-dev --no-install-project
COPY README.md ./
COPY src ./src
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --locked --no-dev --no-editable
# Bake the retrieval models into the image so the server never downloads them at start-up.
ENV TS_MODEL_CACHE_DIR=/app/models
RUN /app/.venv/bin/python -m trialsentinel.ops.prefetch_models

# ---- runtime: no compiler, no uv, no source tree, non-root ---------------------------
FROM python:${PYTHON_VERSION}-slim-bookworm AS runtime
RUN groupadd --system app && useradd --system --gid app --home-dir /app app
WORKDIR /app
COPY --from=build --chown=app:app /app/.venv /app/.venv
COPY --from=build --chown=app:app /app/models /app/models
COPY --chown=app:app alembic.ini ./
COPY --chown=app:app migrations ./migrations
ENV PATH=/app/.venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    TS_MODEL_CACHE_DIR=/app/models \
    TS_ENV=prod
USER app
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD ["python", "-c", "import sys, urllib.request; sys.exit(urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=4).status != 200)"]
# One worker on purpose: audit jobs are queued in this process (see ADR 0003).
CMD ["uvicorn", "trialsentinel.api.main:app", "--host", "0.0.0.0", "--port", "8000", "--workers", "1"]
