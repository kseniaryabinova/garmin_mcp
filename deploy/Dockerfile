# Garmin MCP over streamable HTTP (this fork's image; upstream's ../Dockerfile is left untouched).
# Build from the repo root:  docker build -f deploy/Dockerfile -t garmin-mcp:local .
FROM python:3.12-slim

COPY --from=ghcr.io/astral-sh/uv:0.13.10 /uv /usr/local/bin/uv

ENV PYTHONUNBUFFERED=1 \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never

WORKDIR /app

# Dependencies first (cached until uv.lock changes), same versions as the tested Mac setup.
COPY pyproject.toml uv.lock README.md ./
RUN uv sync --frozen --no-dev --no-install-project

COPY src/ ./src/
RUN uv sync --frozen --no-dev --no-editable

# Non-root user with a fixed uid, so the token volume can be chown'ed to 10001.
RUN groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app \
 && mkdir -p /data/garminconnect \
 && chown -R 10001:10001 /data \
 && chmod 700 /data/garminconnect

ENV PATH=/app/.venv/bin:$PATH \
    GARMINTOKENS=/data/garminconnect \
    GARMINTOKENS_BASE64=/data/garminconnect_base64 \
    GARMIN_MCP_TRANSPORT=streamable-http \
    GARMIN_MCP_HOST=0.0.0.0 \
    GARMIN_MCP_PORT=8000

USER app
EXPOSE 8000

# Liveness only: /readyz would mark the container unhealthy on a Garmin hiccup.
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD ["python", "-c", "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2).status == 200 else 1)"]

ENTRYPOINT ["garmin-mcp"]
