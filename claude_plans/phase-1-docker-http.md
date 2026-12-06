# Phase 1 — HTTP mode in Docker, locally (detailed plan)

Part of the master plan: `claude_plans/implementation-plan.md`.
**Goal:** the same Garmin MCP as in Phase 0, but running in a Docker container and served over streamable HTTP on `http://localhost:8000/mcp`, protected by the built-in bearer token. Still only on the laptop (no hosting yet).
**Effort:** ~1 evening.
**Branch:** `phase-1` (from `phase-0`).
**Agentic practice:** start the session in **plan mode**: let Claude Code read this doc + the repo and propose the exact file changes before editing. Afterwards add the Docker commands to `AGENTS.md`.

## Progress log
- **2026-12-06** — Plan written. Prerequisites checked: Docker 29.10.1 + Compose v5.8.1 work on the Mac (old Docker 20.10 was broken, Ksenia fixed it). Auth decided in Phase 1 step 0: built-in bearer token (claude.ai connectors can send a static `Authorization` header).

## Facts from the code (checked 2026-12-06)
- Env vars the server reads: `GARMIN_MCP_TRANSPORT` (`streamable-http`), `GARMIN_MCP_HOST` (default **127.0.0.1**, so in a container it must be `0.0.0.0`), `GARMIN_MCP_PORT` (default 8000), `GARMIN_MCP_HTTP_TOKEN`, `GARMIN_MCP_STATELESS_HTTP` (`true`/`false`), `GARMIN_TOOL_PROFILE`, `GARMIN_ENABLED_TOOLS`, `GARMINTOKENS` (token dir, default `~/.garminconnect`).
- `/healthz` (server up) and `/readyz` (Garmin login OK, else 503) skip the token check (`http_auth.py`).
- **`garminconnect` writes refreshed tokens back** to the token dir (`client.py`: `self.dump(self._tokenstore_path)` after a refresh). So the token dir in the container must be **writable**. A read-only mount of the laptop's `~/.garminconnect` would lose every refresh on restart.
- Upstream `Dockerfile`: `python:3.12-slim`, installs with `uv pip install -e .` (**ignores `uv.lock`**), runs as root, copies `tests/`.
- Upstream `docker-compose.yml`: passes `GARMIN_EMAIL`/`GARMIN_PASSWORD` as env (against our safety rules), HTTP + ports commented out, a named volume for tokens, `stdin_open`/`tty` for MFA.
- `.dockerignore` already keeps `.env`, `.garminconnect/`, `.venv/`, `.git/` out of the build context.

## Decisions
| Topic | Decision | Why |
|---|---|---|
| Upstream files | **Don't edit** upstream `Dockerfile` / `docker-compose.yml`. Put ours in `deploy/` (`deploy/Dockerfile`, `deploy/compose.yaml`) | Upstream syncs stay conflict-free |
| Dependencies | `uv sync --frozen --no-dev` from `uv.lock` | Same versions as the tested Mac setup |
| Tokens | Copy `~/.garminconnect` once into a **named Docker volume** (`garmin-tokens`), mounted writable at the container's `GARMINTOKENS` | Refreshes persist; the laptop folder is never mounted or changed by the container; tokens are never in the image |
| Credentials | **No** `GARMIN_EMAIL`/`GARMIN_PASSWORD` in the container | Token-only, like Phase 0 |
| HTTP token | `GARMIN_MCP_HTTP_TOKEN` from `deploy/.env` (gitignored, created by Ksenia with `openssl rand -hex 32`) | Claude never reads `.env` (deny rule) |
| Network | Container binds `0.0.0.0:8000`; host publishes **`127.0.0.1:8000:8000`** only | Not reachable from the LAN in Phase 1 |
| Sessions | `GARMIN_MCP_STATELESS_HTTP=true` | Avoids "session not found" after idle in claude.ai |
| Tools | `GARMIN_TOOL_PROFILE=workouts`, `GARMIN_ENABLED_TOOLS=push_workout_to_device` | Same 27 tools as Phase 0 |
| User | Run as a non-root user in the image | Cheap hardening before hosting |
| Restart | `restart: unless-stopped` | Ready for Phase 3 |

## Steps

### 1.1 Branch
- [ ] `git switch -c phase-1` (from `phase-0`).

### 1.2 Plan mode review (agentic practice)
- [ ] Start Claude Code in plan mode; ask it to read this doc and propose `deploy/Dockerfile`, `deploy/compose.yaml`, `.gitignore` changes. Approve or adjust.

### 1.3 Image (`deploy/Dockerfile`)
- [ ] `python:3.12-slim` + uv; copy `pyproject.toml`, `uv.lock`, `README.md`, `src/`; `uv sync --frozen --no-dev`.
- [ ] Non-root user; token dir owned by that user; `ENV GARMINTOKENS=/data/garminconnect`.
- [ ] `EXPOSE 8000`; `HEALTHCHECK` against `http://127.0.0.1:8000/healthz` (python one-liner, no curl in slim).
- [ ] Entry point: `garmin-mcp` (from the venv).
- [ ] `docker build -f deploy/Dockerfile -t garmin-mcp:local .` succeeds; `docker run --rm garmin-mcp:local` without tokens fails with a clear "no tokens" error, not a password prompt.

### 1.4 Compose (`deploy/compose.yaml`)
- [ ] Service `garmin-mcp`: env as in Decisions, `env_file: .env` (only `GARMIN_MCP_HTTP_TOKEN`), port `127.0.0.1:8000:8000`, volume `garmin-tokens:/data/garminconnect`, `restart: unless-stopped`, no `stdin_open`/`tty`.
- [ ] `deploy/.env` in `.gitignore`; a committed `deploy/.env.example` with an empty `GARMIN_MCP_HTTP_TOKEN=`.

### 1.5 Tokens into the volume (Ksenia, one time)
- [ ] **Ksenia:** create `deploy/.env` with `GARMIN_MCP_HTTP_TOKEN=$(openssl rand -hex 32)`.
- [ ] **Ksenia:** copy tokens into the volume with a throwaway container, e.g.
  `docker run --rm -v garmin-tokens:/data -v ~/.garminconnect:/src:ro alpine sh -c 'mkdir -p /data/garminconnect && cp -a /src/. /data/garminconnect/ && chown -R <uid>:<uid> /data/garminconnect'`
  (uid = the image's non-root user). Claude writes the exact command in 1.3 but doesn't run it (token files).

### 1.6 Run + test
- [ ] `docker compose -f deploy/compose.yaml up -d --build`; logs show the token login and "workouts (26) + 1".
- [ ] Claude: `curl -s localhost:8000/healthz` → 200; `/readyz` → 200 (Garmin login OK).
- [ ] Claude: `POST /mcp` **without** token → 401.
- [ ] **Ksenia:** MCP Inspector → transport *Streamable HTTP*, URL `http://localhost:8000/mcp`, header `Authorization: Bearer <token>` → list tools (27), call `get_workouts`.
- [ ] Create one `TEST ` workout over HTTP (Inspector or a temporary Claude Code HTTP server entry), check in the Garmin app, delete it (library + calendar).
- [ ] `docker compose restart` → `/readyz` still 200 (tokens persist in the volume).

### 1.7 Wrap up
- [ ] Add Docker commands (build, up, logs, down, token copy) to `AGENTS.md`.
- [ ] Unit + integration tests still green (`uv run pytest tests/unit tests/integration`) if any Python changed.
- [ ] Progress log, master plan status, `AGENTS.md` Status; commit; push `phase-1`.

## Exit criteria
- Inspector over HTTP with the bearer token lists the 27 tools and creates (then deletes) a `TEST ` workout.
- Without the token → 401; `/healthz` and `/readyz` → 200.
- Tokens live only in the Docker volume and on the laptop: not in the image, not in git, not in logs.
- Restarting the container keeps the login working.

## Risks / gotchas
- Garmin rate limits (429): the container logs in from tokens, not a password, so it should be fine; never loop restarts on a login failure (`restart: unless-stopped` + a failing login could hammer Garmin; check logs right after `up`).
- Two token copies (laptop + volume) can drift after refreshes. That's fine: each one refreshes itself. If one expires, re-copy from the laptop after `garmin-mcp-auth`.
- Non-root user + volume ownership: wrong uid → "permission denied" on token refresh. Fix with the `chown` in 1.5.
- Apple Silicon builds `linux/arm64`; Phase 3 on Oracle ARM is also arm64. An AMD VM would need `--platform linux/amd64`.
