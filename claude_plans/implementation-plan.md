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

**Status: ✅ done 2026-12-06.** T1–T8 passed (`claude_plans/phase-0-findings.md`). Key results: time/HR runs work with the builders; distance/pace works via raw `upload_workout`; strength needs Garmin exercise keys, and only raw JSON gets real rest steps + weight; scheduling reaches the watch by itself; a pushed workout stays on the watch after a library delete. Python pinned to 3.12 (`.python-version`); `.claude/settings.json` denies token reads and asks before write tools.

## Phase 1 — HTTP mode in Docker, locally · ~1 evening
→ Detailed plan: `claude_plans/phase-1-docker-http.md`
0. ✅ **Connector auth check (done 2026-12-06):** claude.ai custom connectors **can send a static `Authorization: Bearer` header** on all plans incl. Pro/Max (official docs: https://claude.com/docs/connectors/custom/remote-mcp). → **Phase 2 = option A** (built-in `GARMIN_MCP_HTTP_TOKEN`). Claude's earlier guess ("OAuth/authless only") was wrong; older GitHub issues #112/#693 predate the feature.
1. Use/adapt the repo's `Dockerfile` + `docker-compose.yml`; env: `GARMIN_MCP_TRANSPORT=streamable-http`, `GARMIN_MCP_STATELESS_HTTP=true` (avoids "session not found" after idle in claude.ai), `GARMIN_TOOL_PROFILE=workouts`. Garmin tokens mounted as a volume (not baked into the image).
2. Test with MCP Inspector against `http://localhost:8000/mcp`; check `/healthz` and `/readyz`.

**Exit criteria:** Inspector lists tools and can create a workout over HTTP; Garmin tokens live in a writable Docker volume (garminconnect writes refreshed tokens back, so read-only would lose refreshes) and never appear in logs, git or the image.
Keep the image's Python (3.12) and `.python-version` in step.
**Agentic practice:** plan mode before Claude Code edits compose; add Docker commands to `AGENTS.md`.

**Status: ✅ done 2026-12-07.** `deploy/Dockerfile` + `deploy/compose.yaml` (non-root, `uv.lock`, loopback port, `garmin-tokens` volume, compose refuses to start without `GARMIN_MCP_HTTP_TOKEN`). Inspector over HTTP with the bearer header: 27 tools, created and deleted a `TEST ` workout; tokens survive a restart. Note: without the token the server would start **open** (warning only), so the compose guard matters for hosting too.

## Phase 2 — Access protection · ~1 evening
**Status: ✅ done 2026-12-07.** Commit-guard hook (Claude PreToolUse + git pre-commit), exposure check passed.
→ Detailed plan (Phases 2 + 3 together): `claude_plans/phase-2-3-public-https.md`
The server has a built-in bearer token (`GARMIN_MCP_HTTP_TOKEN`, constant-time check; `/healthz` and `/readyz` stay open).
1. ✅ Verified 2026-12-06: the connector dialog supports **API key → Send as "Authorization: Bearer"** (enter the token alone), or a raw request header (enter `Bearer <token>`; Claude adds no prefix). Max 4 headers; header names must be approved by Anthropic; auth can't be edited later (remove and re-add). Requests come from Anthropic's cloud → server must be public HTTPS on port 443. Streamable HTTP is the default (`/sse` URLs switch to SSE).
2. Then pick:
   - **A (chosen):** built-in bearer token. The connector can send the header.
   - **B:** secret URL path (Caddy or Tailscale serve path) if the connector can only do authless URLs — optionally combined with the token on the inside.
   - **C (learning-heavy, later):** OAuth in the fork.

**Exit criteria:** unauthenticated request → 401/404; authenticated → works in Inspector.
**Agentic practice:** a Claude Code hook that blocks committing `.env` / token files (same rule stated in `AGENTS.md`).

## Phase 3 — Hosting · ~1 evening (+ Oracle signup friction)
**Status: ✅ done 2026-12-07.** Oracle signup refused → **GCP free-tier e2-micro** + Tailscale Funnel at `https://garmin-mcp.taila84488.ts.net/`; reboot-tested; only browser-SSH range open. Check Billing → Reports for IPv4 charges.
1. Oracle Cloud Always Free VM (ARM Ampere A1 or AMD micro), Ubuntu, Docker.
   Fallback: a home machine that never sleeps / Raspberry Pi.
2. Copy Garmin tokens from laptop to server (log in locally — Garmin may challenge logins from datacenter IPs).
3. Install Tailscale, enable Funnel → free public `https://<host>.<tailnet>.ts.net`.
4. Funnel → (Caddy if option B) → MCP container. `restart: unless-stopped`.
5. Firewall: no open inbound ports besides what Tailscale needs.

Note: Tailscale Funnel only serves ports 443, 8443 and 10000; with option B, Caddy sits behind Funnel.

**Exit criteria:** Inspector from another network reaches the endpoint, with auth.

## Phase 4 — Connect Claude · ~30 min
**Status: exit criteria met 2026-12-07** (first via the Mac Funnel URL; the connector now points to the GCP VM): connector added on claude.ai web, works on web and phone; a workout requested from the phone reached the watch. Open: 1b (training-context instructions). Details: progress log in `claude_plans/phase-2-3-public-https.md`.
1. claude.ai → Settings → Plugins → Connectors → Browse plugins → add custom connector.
1b. Training-context instructions (moved up from Phase 5): HR zones (Z2 114–132), paces, equipment, preferred exercises with Garmin keys, today's date/weekday for relative dates, prefer scheduling over pushing. Cheap, and it makes short phone prompts work.
2. Check that the connector shows up in the phone app (the docs don't say). Test from the phone app: "Tomorrow 40 min easy Z2", "Upper-body strength, 40 min".
3. Verify on the watch.

**Exit criteria:** full chat → watch flow from the phone.

## Phase 5 — Make it nice (open-ended, the learning playground)
Backlog from Phase 0 findings (details and order: `claude_plans/phase-0-findings.md` → "Phase 5 backlog"):
1. Fix `create_strength_workout`: rest steps as `rest` (stepTypeId 5), optional weight, clean step descriptions (upstream-PR candidate).
2. Strength exercise-name → Garmin key lookup (`Exercises.json`), so "back squat" works.
3. Builder for distance/pace runs.
4. Optional "no target" / pace targets on interval reps.
5. Turn the Phase 4 training-context instructions into a proper Claude **skill**.
6. Small upstream doc fix (`create_run_workout` "walks").
- Plus: tests + GitHub Actions CI; Claude Code subagents for review; upstream PRs for 1 and 6.

## Phase 6 — Operations
- **Token expiry (~6 months):** tokens created **2026-11-29** → reminder for ~2027-05 to re-run `garmin-mcp-auth` (separate terminal; `!` in Claude Code has no stdin) and copy tokens. The 6 months is the tool's claim; watch for the real expiry.
- Uptime ping on `/readyz` (it returns 503 when Garmin login failed) — optional.
- Pull upstream changes into the fork periodically.

---

## Open decisions
| Decision | Options | Default |
|---|---|---|
| Hosting | Oracle Free / GCP free e2-micro / home PC / Raspberry Pi | **GCP free e2-micro** (2026-12-07; Oracle signup refused) |
| Auth | Built-in bearer token / secret path / OAuth in fork | **Built-in bearer token** (connector supports static headers, checked 2026-12-06) |
| Fork vs upstream | Fork / use as-is | Fork |
| CLAUDE.md shim | `@AGENTS.md` import / symlink | Import |

## Risks to check early
- ~~Strength exercise names only stick if they match Garmin's keys → verify in Phase 0.~~ Confirmed (T4/T5): keys needed; lookup in the Phase 5 backlog.
- ~~Builders lack pace/distance targets → raw `upload_workout` or a new builder.~~ Confirmed (T3): raw JSON works; builder in the Phase 5 backlog.
- ~~claude.ai connector may not support custom headers~~ Checked 2026-12-06: it does (API key / request header).
- ~~Not covered by the docs: whether a connector added on claude.ai web also appears in the phone app~~ Checked 2026-12-07: it does.
- Garmin rate-limits logins (429 seen on 2026-11-29 for the mobile login); never retry logins in a loop.
- Oracle may reclaim idle free VMs; ARM capacity sometimes unavailable at signup.
- Garmin login rate limits / blocks from cloud IPs → authenticate locally.
- Unofficial Garmin API (via garminconnect) can break when Garmin changes things.
