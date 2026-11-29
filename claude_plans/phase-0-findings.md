# Phase 0 — Findings

Results of the test matrix (T1–T8) from `phase-0-local-spike.md`. Tested from Claude Code (stdio MCP) on the Mac, watch: Forerunner.
Garmin HR zones used: DEFAULT profile, HR_MAX method, max 190 → Z1 95–113, **Z2 114–132**, Z3 133–151, Z4 152–170, Z5 171–190.

## Results

| # | Test | Tool | Result | Notes |
|---|---|---|---|---|
| T1 | 40 min easy Z2, 5 min WU/CD | `create_run_workout` | ✅ pass (2026-11-29) | See below |
| T2 | 6×20 s strides | `create_run_interval_workout` | — | |
| T3 | 8 km at 6:00–6:30 /km | raw `upload_workout` | — | |
| T4 | Strength, free-text names | `create_strength_workout` | — | |
| T5 | Strength, Garmin exercise keys | `create_strength_workout` | — | |
| T6 | Scheduling | `schedule_workout` / `schedule_week` | — | |
| T7 | Push to watch | `push_workout_to_device` | — | |
| T8 | Delete all TEST workouts | `delete_workout(s)` | — | |

## T1 — easy run
- Prompt: "Create a TEST workout: 40 min easy run in Z2, 5 min warm-up, 5 min cool-down"
- Claude called `create_run_workout(name="TEST T1 - 40min easy Z2", run_seconds=2400, warmup_min=5, cooldown_min=5, hr_zone="Z2")` → workout id `1777291218`.
- Stored as 3 time-based steps: warm-up 300 s (no target), interval 2400 s with `heart.rate.zone` target zone 2, cool-down 300 s. Total 50 min.
- Watch: shows in Garmin Connect, sent to the watch with the app's "Send to Device", starts under Workouts. The warm-up shows as a **warm-up** (not a walk, although the tool docstring says "warmup walks"). The Z2 HR alert works. Steps advance on time.
- Note: the docstring says "warmup and cooldown walks", but they are plain warm-up/cool-down steps → docstring is misleading (small upstream fix?).
