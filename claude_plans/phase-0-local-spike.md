# Phase 0 — Local spike (detailed plan)

Part of the master plan: `claude_plans/implementation-plan.md`.
**Goal:** prove that "describe a workout in Claude → it appears on the Forerunner" works, on your laptop only (stdio MCP, no server, no hosting).
**Effort:** ~1–2 evenings.
**Repo:** `/Users/ksenia/progas/claude_mcp`, branch `phase-0`.

## Progress log
- **2026-11-27** — Claude did 0.2 (minus the GitHub fork), 0.3 and the `.mcp.json` part of 0.6. Commit `d737d6d` (was `7a53de9` before the author fix) on `phase-0`. Baseline: 1273 unit + integration tests pass (run in Claude's Linux sandbox, not yet on the Mac). Verified the server starts with the configured profile and lists 27 tools.
- **2026-11-27** — Ksenia installed `uv` and Node.js.
- **2026-11-28** — Practice review done (`claude_plans/review-2026-11-28.md`). Plans moved from claude.ai project docs into `claude_plans/` in the repo; findings will go here too (not `docs/`, which upstream gitignores). Chat/session routine added to the project instructions and `claude_plans/README.md`. Same day: repo-local git identity set and the Phase 0 commit re-authored (`7a53de9` → `d737d6d`). Next: fork on GitHub and push, `uv sync` + tests on the Mac.
- **2026-11-29** — Fork + push were already done (`origin` = `kseniaryabinova/garmin_mcp`, `phase-0` tracks `origin/phase-0`). `uv sync` failed on the Mac: uv picked Python 3.15, and `pydantic-core` / `rpds-py` can't build for it (PyO3 supports ≤ 3.14). Fixed by pinning `.python-version` to 3.12 (same as the Dockerfile). Then **1273 unit + integration tests passed on the Mac**. Added `.claude/settings.json` (review #5): deny Read/Edit of `~/.garminconnect/**` and `.env*`; ask before every Garmin write tool, e2e tests and `garmin-mcp-auth`. Note: `.claude/settings.local.json` currently has `garmin` in `disabledMcpjsonServers`, so enable it in `/mcp` after 0.4. Next (all yours): 0.4 auth → 0.5 Inspector → 0.6 enable server → T1–T8.
- **2026-11-29** — 0.4 done: tokens saved and verified. The mobile login returned 429 (Garmin IP rate limit) and the tool fell back to another login method, which worked. Don't retry logins in a loop. Added `~/.garminconnect_base64` to the deny rules.
- **2026-11-29** — 0.5 done. Ksenia opened the Inspector (first try had a typo `garmin-mc`; fixed in the UI). Claude checked the same thing with a small stdio MCP client script: the token login works, 27 tools, `get_workouts` returns 5 existing **real** strength workouts (`Legs`, `Legs 2` and 3 Garmin ones). Don't touch them; only `TEST ` workouts get cleaned up. Idea for T4/T5: read `Legs` with `get_workout_by_id` to see how Garmin stores exercise keys, and copy that format. Next: 0.6, turn on `garmin` in `/mcp`, restart, then T1.
- **2026-11-29** — 0.6 done: `garmin` connected in Claude Code. HR zones (`get_heart_rate_zones`): only a DEFAULT profile, HR_MAX method, max 190, Z2 = 114–132 bpm. No RUNNING profile. Next: T1.
- **2026-11-29** — T1 ✅ (workout `1777291218`, warm-up/Z2 alert/steps all fine on the watch). Started `claude_plans/phase-0-findings.md`. Next: T2.
- **2026-11-29** — T2 ✅ (workout `1777307608`). Repeat block fine on the watch. Builder can't omit the HR target on reps (backlog). Next: T3 (distance + pace via raw `upload_workout`).
- **2026-11-29** — T3 ✅ (workout `1777343696`): distance + pace target via raw JSON works on the watch. Next: T4 (strength, free-text names).
- **2026-11-29 / 12-06** — T4 ⚠️ (workout `1777363833`): structure fine; names dropped (`--`), no weight field, rest shown as a timed exercise (builder uses `recovery`, not `rest`). Read `Legs` for the reference format; keys checked in Garmin's catalogue. Next: T5.
- **2026-12-06** — T5 ✅: T5a builder + keys (`1784856906`): names fine, rest/weight still wrong. T5b raw (`1784857444`): names, real rest, 60 kg all correct on the app and watch → target format for a Phase 5 builder fix. Next: T6 (scheduling).
- **2026-12-06** — T6 ✅: T1 → 12-07, T5b → 12-13 (calendar entries `1863917390`, `1863917463`); visible in the app and on the watch. Next: T7 (push to device).
- **2026-12-06** — T7 ✅: `push_workout_to_device` (default device `3649922844`) put T2 back on the watch once after sync. Next: T8 (cleanup).
- **2026-12-06** — T8 ✅: unscheduled 2 calendar entries, previewed then deleted the 6 TEST workouts; the library has the 5 real ones, the calendar is clean. **Test matrix T1–T8 done.** Next: 0.8 findings summary + backlog, update the master plan.
- **2026-12-06** — Watch copies of the TEST workouts survived the library delete, a sync and a restart; Ksenia deleted them on the watch. 0.8 done: summary + Phase 5 backlog in the findings doc, master plan updated, `AGENTS.md` Status/limits updated. **Phase 0 complete.** Still open from the 0.3 practice step and the review: #4 (stale `AGENTS.md` upstream sections), #6, #9, #10. Next: Phase 1 (Docker + HTTP), after the claude.ai connector auth check.
- **2026-12-06** — Connector auth check done (Phase 1 step 0): claude.ai connectors support a static `Authorization: Bearer` header on Pro/Max → Phase 2 uses the built-in `GARMIN_MCP_HTTP_TOKEN`. Master plan updated. Docker on the Mac is broken (CLI 20.10, `docker info` panics); Ksenia is fixing it. Next: Phase 1 plan doc + Docker/compose changes.

## What the repo already gives us (checked 2026-11-27)
- Workout builder tools in `src/garmin_mcp/workout_builders.py`: `create_run_workout`, `create_run_interval_workout`, `create_walk_run_workout`, `create_z2_walk_workout`, `create_strength_workout`, `schedule_week`.
- Lower-level tools in `workouts.py` / `devices.py`: `upload_workout` (raw Garmin JSON), `schedule_workout`, `delete_workout` (two-step confirm), `push_workout_to_device`.
- **Builders are time + heart-rate based only.** No distance steps, no pace targets. "8 km easy at 6:00/km" has to go through raw `upload_workout`. The `create_run_workout` docstring calls warm-up/cool-down *walks*, but T1 showed they are normal warm-up/cool-down steps.
- **Strength:** exercise names are kept only if they match Garmin's exercise keys (`Exercises.json`); other names are accepted but stored empty (text survives in the step description). `category` must be a valid Garmin category or omitted.
- `GARMIN_TOOL_PROFILE=workouts` limits the server to 26 workout/calendar tools (default is 155). **It does not include `push_workout_to_device`** — added via `GARMIN_ENABLED_TOOLS=push_workout_to_device` → 27 tools.
- Upstream `.gitignore` ignores `.mcp.json` (removed in the fork) and `docs/*` (that's why plans and findings live in `claude_plans/`).
- Upstream `CLAUDE.md` has stale numbers (says 224 integration tests; there are 1273 unit + integration tests).

## Steps

### 0.1 Prerequisites (laptop)
- [x] git, GitHub account
- [x] `uv` (brings Python 3.12)
- [x] Node.js (for MCP Inspector via `npx`)
- [x] Claude Code CLI

### 0.2 Fork & build
- [x] Cloned upstream into the repo folder; remote renamed to `upstream`; branch `phase-0`.
- [x] Set git identity (repo-local, 2026-11-28) and reset the author of the Phase 0 commit. ~~You: set git identity (`git config user.name/user.email`), then fix the author of the Phase 0 commits (`git rebase --exec 'git commit --amend --reset-author --no-edit' upstream/main` or amend if it's one commit).~~
- [x] **You:** fork `Taxuspt/garmin_mcp` on GitHub, then `git remote add origin git@github.com:<you>/garmin_mcp.git` and `git push -u origin phase-0`.
- [x] `uv sync` on the Mac (2026-11-29, after pinning Python 3.12 in `.python-version`; uv had picked 3.15, which has no wheels for `pydantic-core`).
- [x] `uv run pytest tests/unit tests/integration` **on the Mac**: 1273 passed (2026-11-29).

### 0.3 `AGENTS.md` convention
- [x] `git mv CLAUDE.md AGENTS.md`
- [x] New `CLAUDE.md` containing `@AGENTS.md` + a comment for Claude-only notes.
- [x] "This fork" section at the top of `AGENTS.md`: purpose, status, how it's run, safety rules, known limits.
- [x] Committed on `phase-0` (`d737d6d`, was `7a53de9` before the author fix).
- Trade-off: upstream edits to `CLAUDE.md` won't merge automatically into `AGENTS.md`; port them by hand when syncing upstream.
- [ ] **Agentic practice:** ask Claude Code (in plan mode) to review `AGENTS.md` against the codebase and propose missing commands/conventions (e.g. fix the stale test counts).

### 0.4 Garmin authentication (you do this — Claude must not type your password)
- [x] `uv run garmin-mcp-auth` → email, password, MFA code (2026-11-29, in a separate terminal: the `!` prefix in Claude Code has no stdin).
- [x] Tokens go to `~/.garminconnect` and `~/.garminconnect_base64` (outside the repo). `uv run garmin-mcp-auth --verify` passed.
- [x] Token date: **2026-11-29** (tool says ~6 months → re-auth around 2027-05; feeds the Phase 6 reminder).

### 0.5 Look at the raw MCP with Inspector (learning step)
- [x] `GARMIN_TOOL_PROFILE=workouts GARMIN_ENABLED_TOOLS=push_workout_to_device npx @modelcontextprotocol/inspector uv run garmin-mcp` (Inspector 2.17.0)
- [x] Browse tool list and schemas; call `get_workouts` (read-only) by hand. 27 tools; `get_workouts` returns `{count, workouts:[{id, name, sport, created_date, ...}]}`.
- Goal: see what Claude sees — tool names, descriptions, JSON schemas.

### 0.6 Wire it into Claude Code
- [x] `.mcp.json` (project scope): `uv run garmin-mcp` with `GARMIN_TOOL_PROFILE=workouts` and `GARMIN_ENABLED_TOOLS=push_workout_to_device`. No secrets; committed.
- [x] **You:** start `claude` in the repo, approve the project MCP server, check `/mcp` shows `garmin` connected (27 tools, 5 resources). Gotcha: a server in `disabledMcpjsonServers` (`settings.local.json`) is **hidden** from `/mcp`; Claude moved it to `enabledMcpjsonServers`, then a restart was needed.

### 0.7 Test matrix (natural-language prompts → check app → sync → check watch)
Prefix every test workout name with `TEST ` so cleanup is easy.
**Done 2026-11-29 – 12-06, all T1–T8 run. Results: `claude_plans/phase-0-findings.md`.**

| # | Prompt (example) | Expected tool | Check on watch |
|---|---|---|---|
| T1 | "40 min easy run in Z2, 5 min warm-up, 5 min cool-down" | `create_run_workout` | steps, HR target alerts |
| T2 | "6×20 s strides, 60 s easy jog between, 10 min warm-up/cool-down" | `create_run_interval_workout` | repeat block, durations |
| T3 | "8 km easy at 6:00–6:30 /km" | raw `upload_workout` (distance + pace) | pace target shows, distance step ends correctly |
| T4 | "Full body: 3×10 back squat 60 kg, 3×8 push-ups, 3×12 dumbbell row, 90 s rest" | `create_strength_workout` | exercise names/animations vs blank names, rest steps |
| T5 | Same as T4 but ask Claude to use Garmin exercise keys from `Exercises.json` | `create_strength_workout` | does the watch now show proper exercises? |
| T6 | "Schedule T1 for tomorrow and T4 for Sunday" | `schedule_workout` / `schedule_week` | appears in watch calendar / "Today" |
| T7 | "Send T2 to my watch" | `push_workout_to_device` | appears under Workouts after sync |
| T8 | "Delete all TEST workouts" | `delete_workout(s)` with confirm | confirm gate works, calendar is clean |

### 0.8 Write down findings
- [x] `claude_plans/phase-0-findings.md`: what worked, what didn't, notes per test (summary at the top).
- [x] Turn gaps into a backlog for Phase 5 (in the findings doc and the master plan). First guesses were:
  - builder for distance/pace-based runs
  - exercise-name → Garmin key lookup for strength (so "back squat" maps to `SQUAT / BARBELL_BACK_SQUAT`)
  - your personal training context (zones, paces, equipment) as a Claude skill
- [x] Update the master plan with anything that changes Phases 1–4 (2026-12-06).

## Exit criteria — ✅ met 2026-12-06
- [x] T1, T2, T4 (or T5), T6 visible and usable on the watch.
- [x] Known answer for T3: works via raw JSON; a builder is in the backlog.
- [x] `AGENTS.md` + `CLAUDE.md` shim + `.mcp.json` committed on `phase-0` branch; tests green on the Mac.
- [x] Findings doc written; no test workouts left in Garmin Connect (or on the watch).

## Risks / gotchas
- uv may pick the newest installed Python (3.15 here); keep `.python-version` at 3.12 or native deps fail to build.
- MFA or Garmin rate-limiting during login → retry later, don't loop.
- `garminconnect` is an unofficial API; a 4xx on upload may mean Garmin changed something — check upstream issues.
- Strength exercises without a valid Garmin key show as unnamed steps on the watch.
- Deleting a workout in Garmin Connect does **not** remove a copy that was pushed to the watch; delete it on the watch.
