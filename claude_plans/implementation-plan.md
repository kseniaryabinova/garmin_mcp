# Garmin MCP — Implementation Plan (master plan)

**Goal:** describe a workout in a Claude chat (phone) → Claude calls a self-hosted Garmin MCP → workout appears in Garmin Connect → syncs to the Forerunner.
**Base:** fork of [Taxuspt/garmin_mcp](https://github.com/Taxuspt/garmin_mcp). Has workout builders (`create_run_workout`, `create_run_interval_workout`, `create_strength_workout`, `schedule_week`, …), raw `upload_workout`, `push_workout_to_device`; supports `GARMIN_MCP_TRANSPORT=streamable-http` with an optional built-in bearer token (`GARMIN_MCP_HTTP_TOKEN`).
**Budget:** 0 € target (Oracle Always Free or a home machine + Tailscale Funnel).
**Side goal:** learn agentic coding — each phase lists a Claude Code feature to practise.

Detailed per-phase plans live next to this file (`claude_plans/phase-N-*.md`).

---

## Agent instructions convention
- **`AGENTS.md`** (repo root) is the single, tool-agnostic source of truth for coding agents: project overview, setup/run/test commands, code style, repo layout, safety rules (never commit Garmin tokens / `.env`, never print secrets). Upstream's `CLAUDE.md` is moved here.
- **`CLAUDE.md`** is only a thin shim so Claude Code picks it up: a single line `@AGENTS.md` (Claude Code import syntax), plus optional Claude-only notes (hooks, skills, subagents) below it. Alternative: symlink `CLAUDE.md -> AGENTS.md`.
- Subfolders may get their own `AGENTS.md` when they need specific rules (e.g. `deploy/AGENTS.md`).
- Claude-specific config (`.claude/settings.json`, hooks, skills) stays in `.claude/`; everything general goes in `AGENTS.md`.
- Upstream changes to `CLAUDE.md` must be ported into `AGENTS.md` by hand when syncing.
- Plans, progress logs, findings and reviews live in `claude_plans/` (moved there from claude.ai project docs on 2026-11-28).

## Phase 0 — Local spike (prove the idea, no infra) · ~1–2 evenings
→ Detailed plan: `claude_plans/phase-0-local-spike.md`
Fork, `uv sync`, tests green; `AGENTS.md` + shim; `garmin-mcp-auth` locally; inspect tools with MCP Inspector; add to Claude Code via project `.mcp.json` with `GARMIN_TOOL_PROFILE=workouts`; run a test matrix (run, intervals, pace/distance run, strength, scheduling, push to device, cleanup) and verify on the watch.

**Exit criteria:** both workout types land on the watch correctly; findings + backlog written.

## Phase 1 — HTTP mode in Docker, locally · ~1 evening
1. Use/adapt the repo's `Dockerfile` + `docker-compose.yml`; env: `GARMIN_MCP_TRANSPORT=streamable-http`, `GARMIN_MCP_STATELESS_HTTP=true` (avoids "session not found" after idle in claude.ai), `GARMIN_TOOL_PROFILE=workouts`. Garmin tokens mounted as a volume (not baked into the image).
2. Test with MCP Inspector against `http://localhost:8000/mcp`; check `/healthz` and `/readyz`.

**Exit criteria:** Inspector lists tools and can create a workout over HTTP.
**Agentic practice:** plan mode before Claude Code edits compose; add Docker commands to `AGENTS.md`.

## Phase 2 — Access protection · ~1 evening
The server has a built-in bearer token (`GARMIN_MCP_HTTP_TOKEN`, constant-time check; `/healthz` and `/readyz` stay open).
1. **First verify** what auth a claude.ai custom connector can send (custom `Authorization` header? OAuth only? authless only?).
2. Then pick:
   - **A:** built-in bearer token, if the connector can send the header.
   - **B:** secret URL path (Caddy or Tailscale serve path) if the connector can only do authless URLs — optionally combined with the token on the inside.
   - **C (learning-heavy, later):** OAuth in the fork.

**Exit criteria:** unauthenticated request → 401/404; authenticated → works in Inspector.
**Agentic practice:** a Claude Code hook that blocks committing `.env` / token files (same rule stated in `AGENTS.md`).

## Phase 3 — Hosting · ~1 evening (+ Oracle signup friction)
1. Oracle Cloud Always Free VM (ARM Ampere A1 or AMD micro), Ubuntu, Docker.
   Fallback: a home machine that never sleeps / Raspberry Pi.
2. Copy Garmin tokens from laptop to server (log in locally — Garmin may challenge logins from datacenter IPs).
3. Install Tailscale, enable Funnel → free public `https://<host>.<tailnet>.ts.net`.
4. Funnel → (Caddy if option B) → MCP container. `restart: unless-stopped`.
5. Firewall: no open inbound ports besides what Tailscale needs.

**Exit criteria:** Inspector from another network reaches the endpoint, with auth.

## Phase 4 — Connect Claude · ~30 min
1. claude.ai → Settings → Connectors → add custom connector.
2. Test from the phone app: "Tomorrow 40 min easy Z2", "Upper-body strength, 40 min".
3. Verify on the watch.

**Exit criteria:** full chat → watch flow from the phone.

## Phase 5 — Make it nice (open-ended, the learning playground)
Backlog seeded from Phase 0 findings. Likely:
- Builder for distance/pace-based runs (current builders are time + HR only).
- Strength exercise-name → Garmin key lookup (`Exercises.json`), so names show on the watch.
- A Claude **skill/project instructions** with your training context (zones, paces, equipment) so requests can be short.
- Tests + GitHub Actions CI; Claude Code subagents for review; consider upstream PRs.

## Phase 6 — Operations
- **Token expiry (~6 months):** scheduled reminder to re-run `garmin-mcp-auth` and copy tokens.
- Uptime ping on `/readyz` (it returns 503 when Garmin login failed) — optional.
- Pull upstream changes into the fork periodically.

---

## Open decisions
| Decision | Options | Default |
|---|---|---|
| Hosting | Oracle Free / home PC / Raspberry Pi | Oracle Free |
| Auth | Built-in bearer token / secret path / OAuth in fork | Decide after checking claude.ai connector auth (Phase 2) |
| Fork vs upstream | Fork / use as-is | Fork |
| CLAUDE.md shim | `@AGENTS.md` import / symlink | Import |

## Risks to check early
- Strength exercise names only stick if they match Garmin's keys → verify in Phase 0.
- Builders lack pace/distance targets → raw `upload_workout` or a new builder.
- claude.ai connector may not support custom headers → affects Phase 2 choice.
- Oracle may reclaim idle free VMs; ARM capacity sometimes unavailable at signup.
- Garmin login rate limits / blocks from cloud IPs → authenticate locally.
- Unofficial Garmin API (via garminconnect) can break when Garmin changes things.
