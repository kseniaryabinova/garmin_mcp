# Phase 0 — Findings

Results of the test matrix (T1–T8) from `phase-0-local-spike.md`. Tested from Claude Code (stdio MCP) on the Mac, watch: Forerunner.
Garmin HR zones used: DEFAULT profile, HR_MAX method, max 190 → Z1 95–113, **Z2 114–132**, Z3 133–151, Z4 152–170, Z5 171–190.

## Summary (2026-12-06)

**The core idea works:** a plain-language prompt in Claude → MCP tool → workout in Garmin Connect → on the Forerunner. All 8 tests passed; T4 (free-text strength names) failed as expected, and T5 showed the fix.

| Area | Verdict |
|---|---|
| Time + HR runs (`create_run_workout`, `create_run_interval_workout`) | ✅ ready to use |
| Distance + pace runs | ✅ via raw `upload_workout`; the JSON is long and fiddly → builder wanted |
| Strength (`create_strength_workout`) | ⚠️ needs Garmin keys for names; rest steps have the wrong type; no weight. Raw JSON (T5b) is fully correct |
| Scheduling | ✅ reaches the watch calendar on its own |
| Push to device | ✅ but the copy stays on the watch until deleted there by hand |
| Delete | ✅ the two-step confirm works; cleans library + calendar, **not** the watch |

**Changes for the next phases:**
- Prefer **scheduling** over pushing: it reaches the watch without a push, and unscheduling cleans up properly.
- Claude must know today's date and weekday for "tomorrow"/"next Sunday" → put this in the training-context instructions (Phase 4).
- Strength workouts need Garmin `category` + `exerciseName` keys. Until a lookup exists, Claude must check names against Garmin's catalogue.

## Phase 5 backlog (from these findings)

Ordered by value for the phone use case:
1. **Fix `create_strength_workout`** (upstream-PR candidate): rest steps as `stepTypeId 5 "rest"` instead of `4 "recovery"`; optional `weight_kg` per exercise; no raw key in the step description. Target format = T5b.
2. **Exercise name → Garmin key lookup** (e.g. "back squat" → `SQUAT`/`BARBELL_BACK_SQUAT`) against `Exercises.json`, so short prompts work.
3. **Distance/pace run builder** (distance end condition, pace target in m/s, optional warm-up/cool-down), so T3-style runs don't need hand-written JSON.
4. **Optional targets on interval reps** (`create_run_interval_workout`): "no target" and pace targets; an HR target is meaningless on 20 s strides.
5. **Training-context skill / project instructions:** HR zones (Z2 114–132), paces, equipment, preferred exercises with their Garmin keys, the date/weekday rule, "TEST" prefix for experiments, prefer scheduling.
6. Small: the `create_run_workout` docstring says "warmup walks", but the steps are normal warm-up/cool-down (upstream doc fix).
7. Check how project `ask` + local `allow` permission rules combine for MCP write tools.

## Results

| # | Test | Tool | Result | Notes |
|---|---|---|---|---|
| T1 | 40 min easy Z2, 5 min WU/CD | `create_run_workout` | ✅ pass (2026-11-29) | See below |
| T2 | 6×20 s strides | `create_run_interval_workout` | ✅ pass (2026-11-29) | Builder forces an HR target on reps → see below |
| T3 | 8 km at 6:00–6:30 /km | raw `upload_workout` | ✅ pass (2026-11-29) | Works via raw JSON; no builder needed for Phase 0 |
| T4 | Strength, free-text names | `create_strength_workout` | ⚠️ structure ok, names lost (2026-11-29/12-06) | Names `--`, no weight, rest shown as a timed exercise |
| T5 | Strength, Garmin exercise keys | T5a `create_strength_workout` / T5b raw `upload_workout` | ✅ pass (2026-12-06) | Keys work in both; only raw gives real rest + weight |
| T6 | Scheduling | `schedule_workout` | ✅ pass (2026-12-06) | Both visible in the app calendar and on the watch |
| T7 | Push to watch | `push_workout_to_device` | ✅ pass (2026-12-06) | Arrived once after sync |
| T8 | Delete all TEST workouts | `unschedule_workouts` + `delete_workouts` | ✅ pass (2026-12-06) | Confirm gate works; library + calendar clean; watch copies stay (manual delete) |

## T1 — easy run
- Prompt: "Create a TEST workout: 40 min easy run in Z2, 5 min warm-up, 5 min cool-down"
- Claude called `create_run_workout(name="TEST T1 - 40min easy Z2", run_seconds=2400, warmup_min=5, cooldown_min=5, hr_zone="Z2")` → workout id `1777291218`.
- Stored as 3 time-based steps: warm-up 300 s (no target), interval 2400 s with `heart.rate.zone` target zone 2, cool-down 300 s. Total 50 min.
- Watch: shows in Garmin Connect, sent to the watch with the app's "Send to Device", starts under Workouts. The warm-up shows as a **warm-up** (not a walk, although the tool docstring says "warmup walks"). The Z2 HR alert works. Steps advance on time.
- Note: the docstring says "warmup and cooldown walks", but they are plain warm-up/cool-down steps → docstring is misleading (small upstream fix?).

## T2 — strides (repeat block)
- Prompt: "Create a TEST workout: 10 min warm-up, 6×20 s strides with 60 s easy jog between, 10 min cool-down"
- Claude called `create_run_interval_workout(name="TEST T2 - 6x20s strides", repeats=6, rep_seconds=20, recovery_seconds=60, warmup_min=10, cooldown_min=10, hr_min=95, hr_max=190)` → id `1777307608`, 28 min.
- Stored as warm-up 600 s → repeat ×6 [interval 20 s with HR 95–190, recovery 60 s, no target] → cool-down 600 s.
- Watch: the repeat block works (shows rep x/6), steps advance on time, the target range is shown. **No alert even with HR 65 (below the 95 floor).** The watch probably waits a few seconds before alerting, and a 20 s step is too short for that.
- **Gap:** the builder always sets an HR target on work reps (default Z4). For strides/short reps that is meaningless (HR lags effort). Claude worked around it with a full-range 95–190 target. Backlog: allow "no target" (and pace targets) on interval reps.
- Process note: Claude called `get_workout_by_id` in parallel with the upload, before the id existed. Harmless (validation error), but read-backs must wait for the create result.

## T3 — distance + pace (raw JSON)
- Prompt: "Create a TEST workout: 8 km easy at 6:00–6:30 /km"
- No builder supports distance/pace, so Claude wrote the Garmin DTO by hand for `upload_workout` → id `1777343696`. One step:
  `stepType` interval, `endCondition` `{conditionTypeId: 3, conditionTypeKey: "distance"}`, `endConditionValue` 8000, `preferredEndConditionUnit` kilometer,
  `targetType` `{workoutTargetTypeId: 6, workoutTargetTypeKey: "pace.zone"}`, `targetValueOne` 2.564 (6:30/km), `targetValueTwo` 2.778 (6:00/km).
  Pace is speed in m/s: `1000 / seconds_per_km`. Slow value in `targetValueOne`, fast in `targetValueTwo` → shown correctly as 6:00–6:30.
- Garmin Connect app: 8.00 km with target 6:00–6:30 /km ✅. Watch: distance-based step ✅, pace alert when too slow (also when standing still) ✅. The pace target only showed in the alert. Probably the workout data screen/gauge has to be scrolled to or enabled on the watch (watch setting, not a workout problem).
- No warm-up/cool-down: the prompt didn't ask for one, and with raw JSON Claude builds only what is described.
- **Answer for the exit criterion:** distance/pace runs work via raw `upload_workout`. A builder (Phase 5) would still help: the JSON is long and easy to get subtly wrong (ID/key pairs, m/s conversion, value order).

## T4 — strength with free-text names
- Prompt: "Create a TEST strength workout: full body, 3×10 back squat 60 kg, 3×8 push-ups, 3×12 dumbbell row, 90 s rest between sets"
- Claude called `create_strength_workout(name="TEST T4 - Full body (free-text names)", exercises=[{name:"Back squat 60 kg",sets:3,reps:10,rest_seconds:90}, {name:"Push-ups",…}, {name:"Dumbbell row",…}])` → id `1777363833`. No category given.
- Raw read-back (`get_workout_by_id(raw=true)`): 3 `RepeatGroupDTO` ×3, each with a reps step and a 90 s recovery ✅. `exerciseName: null`, `category: null`, `weightValue: null` ❌. Only the step `description` keeps the text.
- Garmin Connect app (screenshot 2026-11-29): each exercise shows as **"Exercise --"** + reps, with the description as grey text below ("Back squat 60 kg: 3 sets x 10 reps"). "3 Sets" blocks and "Recover 1:30" are fine.
- **Gaps:** (1) free-text names are dropped → need Garmin category + key (T5); (2) `create_strength_workout` has **no weight field**. The 60 kg only survived because Claude put it into the name text.
- Watch (2026-12-06): sets, reps and the 90 s timer work, and the description text shows. No exercise animation (expected without a Garmin key). **The rest step is not shown as rest but as an exercise with a timer.** Cause: the builder emits `stepTypeId 4 "recovery"` (a running step type); Garmin's strength rest is `stepTypeId 5 "rest"` (see the `upload_workout` docstring and the user's own "Legs" workout). → builder bug, upstream-fix candidate.
- Note: `raw=true` read-backs are very long (all Garmin fields), so they cost a lot of context. Use them only when the summary isn't enough.

## T5 — strength with Garmin exercise keys (two variants)
- Prompt: "Create a TEST strength workout using Garmin exercise keys: 3×10 back squat 60 kg, 3×8 push-ups, 3×12 dumbbell row, 90 s rest. Do it both ways: with the builder (T5a) and with raw upload (T5b)"
- **T5a** `create_strength_workout` with `name` = key and `category` (`SQUAT`/`BARBELL_BACK_SQUAT`, `PUSH_UP`/`PUSH_UP`, `ROW`/`DUMBBELL_ROW`) → id `1784856906`.
  App: real names ✅ ("Barbell Back Squat", "Push-up", "Dumbbell Row"), but the description line shows the raw key ("BARBELL_BACK_SQUAT: 3 sets x 10 reps"), rest is "Recover --" (`recovery` step type), no weight.
  Watch: rest = an exercise with timer + sets (same as T4).
- **T5b** raw `upload_workout`, modelled on "Legs": 3 `RepeatGroupDTO` (stepTypeId 6, iterations condition 7), work step `stepTypeId 3` + reps condition 10 + `category`/`exerciseName`, squat with `weightValue: 60` + `weightUnit {unitId: 8, unitKey: "kilogram", factor: 1000}`, rest step **`stepTypeId 5 "rest"`** with time condition 90 s, depth-first `stepOrder` 1–9 → id `1784857444`.
  App: looks like a natively built workout ✅: names, "10 reps • 60,0 kg", "Rest 1:30", no per-step description; also shows a muscle-map header.
  Watch: proper rest screen ✅, 60 kg shown ✅.
- Both on the watch: the exercise name shows only **before** the set. During the set the watch shows reps, set number, HR and the next step name. Probably normal Forerunner strength UI (to confirm: start the app-built "Legs" workout and compare). No animation was mentioned.
- **Conclusion:** T5b is the target format. Fixing `create_strength_workout` needs: (1) rest steps → `stepTypeId 5 "rest"`; (2) optional `weight_kg` per exercise; (3) no per-step description when a valid key is given (or a human one); (4) ideally name → key lookup against Garmin's catalogue, so Claude can pass "back squat".

## T6 — scheduling
- Prompt: "Schedule TEST T1 for tomorrow and TEST T5b for next Sunday" (sent on Sunday 2026-12-06).
- Claude checked the weekday with `date` first ("next Sunday" said on a Sunday = +7 days), then called `schedule_workout(1777291218, "2026-12-07")` and `schedule_workout(1784857444, "2026-12-13")`, and confirmed with `get_scheduled_workouts`.
- Calendar entry ids (needed for cleanup): `1863917390` (T1, 12-07), `1863917463` (T5b, 12-13).
- App calendar ✅. Watch: both scheduled workouts visible after sync, including the one 7 days ahead ✅.
- Note: relative dates ("tomorrow", "next Sunday") depend on Claude knowing today's date and weekday. On the phone (Phase 4) Claude must get this right too, so it's worth adding the date rule to the training-context skill.
- `schedule_week` not tested (not needed for Phase 0).

## T7 — push to watch
- Prompt: "Send TEST T2 to my watch". Before the test, Ksenia deleted T2 from the watch (it was sent earlier via the app's "Send to Device"), so the arrival proves the tool worked.
- Claude called `push_workout_to_device(workout_id=1777307608)` without `device_id` → default = most recently used device, `3649922844` (the Forerunner). `get_devices` is not in the workouts profile, so the device can't be listed.
- Watch: T2 back under Workouts after sync, exactly **once** ✅. The tool warns that each call queues another copy, so it should be called only once per workout.
- Note: scheduled workouts (T6) reach the watch without a push. The push is only needed for unscheduled library workouts.

## T8 — cleanup
- Prompt: "Delete all TEST workouts"
- Before the prompt, Claude listed the library (11 workouts: 6 `TEST `, 5 real) and showed the plan.
- 1) `unschedule_workouts([1863917390, 1863917463])` → 2/2 calendar entries removed (done first, so no orphaned calendar entries).
  2) `delete_workouts([6 ids])` **without** `confirm` → `needs_confirmation` + preview, nothing deleted ✅ (confirm gate works).
  3) Same call with `confirm=true` → 6/6 deleted.
  4) Check: `get_workouts` → only the 5 real workouts left; `get_scheduled_workouts` 2026-11-29…12-31 → empty ✅.
- Open: whether the Claude Code `ask` rules prompted for these calls (`settings.local.json` has "always allow" entries for some write tools, added via the prompt during T1–T5). Check how project `ask` and local `allow` combine.
- **Watch copies are NOT removed** by deleting from the Garmin Connect library: the app shows them gone, but the watch still lists the TEST workouts (sent earlier via "Send to Device" / push). Still there after a sync **and** a watch restart (2026-12-06), so they must be deleted on the watch by hand. Implication: `delete_workouts` cleans the library and calendar only, not the device.

## Reference: how Garmin stores a real strength workout ("Legs", id `1762443194`, made in the Garmin app)
- The summary `get_workout_by_id` (no `raw`) already shows `category`, `exercise_name`, `weight_value`/`weight_unit`, so `raw=true` isn't needed for this.
- Exercises: `PUSH_UP`/`PUSH_UP`, `SQUAT`/`GOBLET_SQUAT` 10 kg, `HIP_RAISE`/`HIP_RAISE`, `HIP_RAISE`/`WEIGHTED_HIP_RAISE` 16 kg, `LUNGE`/`RUNNERS_LUNGE_TO_BALANCE`, `PLANK`/`PLANK_WITH_OBLIQUE_CRUNCH` (time-based, 40 s).
- Rest steps have type **`rest`**. Warm-up: `WARM_UP`/`STRETCH_HAMSTRING`, 600 s.
- Keys checked in Garmin's public catalogue `https://connect.garmin.com/web-data/exercises/Exercises.json` (47 categories; downloaded to Claude's scratchpad, not committed): `SQUAT`/`BARBELL_BACK_SQUAT`, `PUSH_UP`/`PUSH_UP`, `ROW`/`DUMBBELL_ROW`.
- `exercises.txt` (Ksenia's dump, gitignored) holds app **display names** ("Barbell Back Squat"), not keys. Usually the key is the display name in UPPER_SNAKE_CASE, but not always, so check against the catalogue.
