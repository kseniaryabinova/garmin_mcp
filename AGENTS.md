# Garmin MCP Server - Agent Guide

> This file is the tool-agnostic instructions file for coding agents (Claude Code, Codex, opencode, ...).
> `CLAUDE.md` only imports it (`@AGENTS.md`). Put general rules here; Claude-only notes go in `CLAUDE.md`.
> It is upstream's `CLAUDE.md`, moved. When syncing `upstream`, port changes to their `CLAUDE.md` into this file by hand.

## This fork

Personal fork of [Taxuspt/garmin_mcp](https://github.com/Taxuspt/garmin_mcp) (remote `upstream`).

**Purpose:** describe a workout in natural language in a Claude chat (including the phone app) -> Claude calls this MCP -> the workout is created in Garmin Connect -> it syncs to the watch (Forerunner). It is also a learning project for agentic coding.

**Status:** Phase 0 (local spike, stdio MCP on the laptop) done 2026-12-06: test matrix T1–T8 passed, see `claude_plans/phase-0-findings.md`. Phase 1 (Docker + HTTP, branch `phase-1`) done 2026-12-07: the server runs in Docker on `localhost:8000/mcp` with the bearer token; tested with MCP Inspector, see `claude_plans/phase-1-docker-http.md`. Phases 2 + 3 in progress (branch `phase-2`, plan `claude_plans/phase-2-3-public-https.md`): 2.1 commit-guard hook and 2.2 exposure check done 2026-12-07; 3a Funnel on the Mac up 2026-12-07 at `https://ksenia.taila84488.ts.net/` phone test passed; the claude.ai connector works on web + phone, and a workout requested from the phone reached the watch (Phase 4 exit criteria met). 3b: server runs on a **GCP free-tier e2-micro** (Oracle signup was refused) at `https://garmin-mcp.taila84488.ts.net/`, reboot-tested; connector switched to the VM, Mac Funnel + container off, firewall closed (only browser-SSH range), **Phases 2 + 3 done 2026-12-07**. Next: check GCP Billing → Reports (~2026-12-10) for IPv4 charges; Phase 4 step 1b (training-context instructions). Auth decided: built-in bearer token (claude.ai connectors support a static `Authorization` header). Later: auth, hosting, claude.ai custom connector.

**Plans & progress:** `claude_plans/` (master plan, per-phase plans with progress logs, findings, reviews). Start of a session: read the master plan + current phase doc. End of a session: update the phase progress log and this Status line, then commit. See `claude_plans/README.md`.

**How it is run here:** project-scoped `.mcp.json` starts `uv run garmin-mcp` with `GARMIN_TOOL_PROFILE=workouts` plus `GARMIN_ENABLED_TOOLS=push_workout_to_device` (27 workout/calendar tools instead of 155). Python is pinned to 3.12 (`.python-version`): uv would otherwise pick 3.15, where `pydantic-core` can't build. `.claude/settings.json` denies reading tokens/`.env` and asks before Garmin write tools.

### Docker (HTTP mode, `deploy/`)

Our image and compose file live in `deploy/`; upstream's root `Dockerfile` / `docker-compose.yml` are left untouched. Run from the repo root:

```bash
docker compose -f deploy/compose.yaml up -d --build   # build + start (needs deploy/.env)
docker compose -f deploy/compose.yaml logs -f         # logs (token login, tool count)
docker compose -f deploy/compose.yaml restart
docker compose -f deploy/compose.yaml down            # stop; the garmin-tokens volume stays
curl -s localhost:8000/healthz; curl -s localhost:8000/readyz   # open probes; /readyz 503 = Garmin login failed
```

- Serves `http://127.0.0.1:8000/mcp` (loopback only), 27 tools, stateless HTTP. Every request needs `Authorization: Bearer <GARMIN_MCP_HTTP_TOKEN>`; compose refuses to start without the token.
- `deploy/.env` (gitignored, human-created from `deploy/.env.example`) holds the token. Agents must not read it.
- Garmin tokens live in the named volume `garmin-tokens` (writable, owned by uid 10001). The human copies them in once (command in `claude_plans/phase-1-docker-http.md`, step 1.5); agents never do.
- MCP Inspector v2: add the server (Streamable HTTP, URL above), then set the header under the server card's **Settings → Custom Headers**, not in **Edit**. Without it the Inspector falls back to OAuth discovery and shows "Dynamic Client Registration rejected (HTTP 401)".

### Production VM (GCP, Phase 3b)

The live server runs on a Google Cloud free-tier **e2-micro** (`us-central1-c`, Ubuntu 24.04 x86_64, 1 GB RAM + 2 GB swap), reachable only through Tailscale: public URL `https://garmin-mcp.taila84488.ts.net/mcp` (Funnel → `127.0.0.1:8000`). The claude.ai connector points there with the **VM's own** `GARMIN_MCP_HTTP_TOKEN`. The Mac's container and Funnel are off.

```bash
ssh garmin-vm                                    # ~/.ssh/config alias, goes over the tailnet (public port 22 is closed)
cd ~/garmin_mcp && git pull && docker compose -f deploy/compose.yaml up -d --build   # update (builds on the VM, ~2-3 min)
docker compose -f deploy/compose.yaml logs -f
sudo tailscale funnel status                     # Funnel is persistent (--bg), survives reboots
curl -s https://garmin-mcp.taila84488.ts.net/readyz   # from anywhere; 503 = Garmin login failed
```

- The VM tracks `main`: merge first, then `git pull` there.
- Secrets on the VM: `~/garmin_mcp/deploy/.env` (mode 600) and the `garmin-tokens` volume. Agents never read them. Copy the token to the clipboard (human): `ssh garmin-vm "grep '^GARMIN_MCP_HTTP_TOKEN=' ~/garmin_mcp/deploy/.env | cut -d= -f2-" | tr -d '\n' | pbcopy`.
- Garmin tokens expired or refresh failed: re-run `garmin-mcp-auth` on the Mac (the VM never logs in with a password), then the human repeats the tar-over-ssh copy from `claude_plans/phase-2-3-public-https.md` (3b log) and restarts the container.
- GCP firewall: only `default-allow-ssh` from `35.235.240.0/20` (Google's browser-SSH range, fallback if Tailscale breaks), ICMP, internal. RDP rule deleted. Tailscale node key expiry is disabled.
- Free tier rules: one e2-micro in us-central1/us-east1/us-west1, `pd-standard` ≤ 30 GB, no snapshots, no Ops Agent.

### Safety rules (all agents)

- Never read, print, copy or commit Garmin tokens (`~/.garminconnect`, `GARMINTOKENS`), `.env`, passwords or MFA codes. Authentication (`garmin-mcp-auth`) is always done by the human.
- Commit guard: `.claude/hooks/block-secrets.sh` blocks `git add`/`git commit` of `.env`/`*.env`/`.env.*` (except `.env.example`), `.garminconnect*`, `garmin_tokens.json`, `oauth*_token.json`. It runs as a Claude Code `PreToolUse` hook (`.claude/settings.json`) and as a git `pre-commit` hook for any tool. Enable the git hook once per clone: `git config core.hooksPath .githooks`. Don't bypass it (`--no-verify`); fix the staging instead.
- Write tools (`upload_workout`, `create_*_workout`, `schedule_*`, `delete_*`, `push_workout_to_device`) act on the real Garmin account: use them only when the user asks.
- Prefix test workouts with `TEST ` and delete them when the test is done.
- Run `uv run pytest tests/unit tests/integration` (mocked API, no credentials) before committing code changes. Don't run `tests/e2e` unless asked: it uses the real account.

### Known limits (confirmed in the Phase 0 tests)

- Workout builders are time + heart-rate based only: no distance steps, no pace targets. Distance/pace runs need raw `upload_workout` JSON (pace = speed in m/s, slow value in `targetValueOne`).
- `create_run_interval_workout` always puts an HR target on work reps; there is no "no target" option.
- `create_strength_workout` keeps an exercise name only if it is a Garmin key with its category (e.g. `SQUAT`/`BARBELL_BACK_SQUAT`; catalogue: https://connect.garmin.com/web-data/exercises/Exercises.json); other names are stored empty. It writes rest as `recovery` (the watch shows a timed exercise) and has no weight field. For a correct strength workout use raw `upload_workout` with `rest` steps (stepTypeId 5) and `weightValue`; see T5b in the findings.
- Deleting a workout removes it from the library and calendar, not from the watch if it was pushed there. Prefer `schedule_workout` over `push_workout_to_device`.

---

## Overview

This is a Model Context Protocol (MCP) server that connects to Garmin Connect and exposes fitness and health data to Claude and other MCP-compatible clients. The server provides 122 tools organized into 15 functional modules.

## Critical: Garmin API Integration

**The integration with Garmin's API is done via the [python-garminconnect](https://github.com/cyberjunky/python-garminconnect) library.**

### When Debugging or Implementing New Tools

**ALWAYS reference the python-garminconnect repository and these two files:**

1. **[example.py](https://github.com/cyberjunky/python-garminconnect/blob/master/example.py)** - Contains examples for many available API endpoints
2. **[demo.py](https://github.com/cyberjunky/python-garminconnect/blob/master/demo.py)** - Comprehensive demo with 100+ API methods organized by category

These files are your source of truth for:
- **Available API endpoints** - Check if a method actually exists in the library
- **Correct method signatures** - Verify parameter names and types
- **Expected output formats** - See what data structure each endpoint returns
- **Method names** - Confirm the exact name of Garmin client methods

### Library Version

Currently using: `garminconnect==0.3.2` (see [pyproject.toml](pyproject.toml))

### Important Note

Not all Garmin Connect API endpoints have corresponding methods in python-garminconnect. Before implementing a new tool:
1. Check [example.py](https://github.com/cyberjunky/python-garminconnect/blob/master/example.py)
2. Check [demo.py](https://github.com/cyberjunky/python-garminconnect/blob/master/demo.py)
3. Search the [library source code](https://github.com/cyberjunky/python-garminconnect/blob/master/garminconnect/__init__.py)

If a method doesn't exist in python-garminconnect, you'll need to either:
- Use an alternative method that provides similar data
- Request the feature in the python-garminconnect repository
- Implement a custom API call if absolutely necessary

## Project Structure

```
src/garmin_mcp/
├── __init__.py                 # Main MCP server entry point
├── __main__.py                 # Module entry point
├── activity_analysis.py        # Activity analysis and FIT file parsing
├── activity_management.py      # Activity CRUD operations
├── auth_cli.py                 # Pre-authentication CLI (garmin-mcp-auth)
├── challenges.py               # Challenges and badges
├── courses.py                  # Course management
├── data_management.py          # Data upload/download operations
├── devices.py                  # Device information
├── gear_management.py          # Gear tracking
├── health_wellness.py          # Health metrics (steps, HR, sleep, etc.)
├── nutrition.py                # Nutrition and food logging
├── token_utils.py              # OAuth token management utilities
├── training.py                 # Training and performance metrics
├── user_profile.py             # User account information
├── weight_management.py        # Weight and body composition
├── womens_health.py            # Women's health tracking
├── workout_builders.py         # Programmatic workout creation
├── workout_templates.py        # Workout template helpers
└── workouts.py                 # Workout management

tests/
├── integration/                # 224 tests with mocked Garmin API
│   ├── test_activity_analysis_tools.py
│   ├── test_activity_management_tools.py
│   ├── test_challenges_tools.py
│   ├── test_health_wellness_tools.py
│   ├── test_nutrition_tools.py
│   ├── test_other_modules_tools.py
│   ├── test_training_tools.py
│   ├── test_workout_builders_tools.py
│   └── test_workouts_tools.py
└── e2e/                        # 9 end-to-end tests (require real credentials)
    └── test_server_e2e.py
```

## Architecture

### Module Pattern

Each functional module follows this pattern:

```python
# Global client reference (set by main)
garmin_client = None

def configure(client):
    """Configure the module with the Garmin client instance"""
    global garmin_client
    garmin_client = client

def register_tools(app):
    """Register all tools with the MCP server app"""

    @app.tool()
    async def tool_name(param: str) -> str:
        """Tool description"""
        try:
            result = garmin_client.method_name(param)
            if not result:
                return f"No data found."
            return result
        except Exception as e:
            return f"Error: {str(e)}"

    return app
```

### Main Server ([__init__.py](src/garmin_mcp/__init__.py))

The main server:
1. Initializes the Garmin Connect client
2. Configures all modules with the client instance
3. Registers all tools from each module
4. Handles authentication (including MFA)

## Authentication

Garmin credentials are read from environment variables:
- `GARMIN_EMAIL` or `GARMIN_EMAIL_FILE`
- `GARMIN_PASSWORD` or `GARMIN_PASSWORD_FILE`

For accounts with MFA enabled, use the pre-authentication CLI before starting the MCP server:

```bash
garmin-mcp-auth
```

This saves OAuth tokens to `~/.garminconnect` so the MCP server can start without an interactive terminal. Token utilities are in [token_utils.py](src/garmin_mcp/token_utils.py).

## Development Guidelines

### Adding a New Tool

1. **Check python-garminconnect first**: Verify the method exists in [example.py](https://github.com/cyberjunky/python-garminconnect/blob/master/example.py) or [demo.py](https://github.com/cyberjunky/python-garminconnect/blob/master/demo.py)

2. **Choose the correct module**: Add the tool to the appropriate module based on functionality

3. **Follow the pattern**:
   ```python
   @app.tool()
   async def get_something(param: str) -> str:
       """Clear description of what the tool does

       Args:
           param: Description of parameter
       """
       try:
           result = garmin_client.garminconnect_method(param)
           if not result:
               return f"No data found."
           return result
       except Exception as e:
           return f"Error: {str(e)}"
   ```

4. **Add tests**: Create integration tests in `tests/integration/test_[module]_tools.py`

### Error Handling

All tools should:
- Wrap API calls in try/except blocks
- Return user-friendly error messages
- Handle empty/null responses gracefully

## Testing

The project has comprehensive test coverage:

**224 integration tests** - Test all MCP tools with mocked Garmin API

```bash
# Run all integration tests
uv run pytest tests/integration/ -v

# Run specific module tests
uv run pytest tests/integration/test_health_wellness_tools.py -v
```

**9 end-to-end tests** - Test with real MCP server and Garmin API (requires credentials)

```bash
uv run pytest tests/e2e/ -m e2e -v
```

### Test Structure

Each tool should have at least two tests:
1. **Success case**: Verify the tool works with expected data
2. **Exception case**: Verify error handling when the API fails

Example:
```python
async def test_tool_success(app_with_module, mock_garmin_client):
    """Test tool with valid response"""
    mock_garmin_client.method.return_value = {"data": "value"}
    result = await call_tool(app_with_module, "tool_name", {"param": "value"})
    assert "value" in result

async def test_tool_exception(app_with_module, mock_garmin_client):
    """Test tool when API raises exception"""
    mock_garmin_client.method.side_effect = Exception("API Error")
    result = await call_tool(app_with_module, "tool_name", {"param": "value"})
    assert "Error" in result
```

## Running the Server

### With MCP Inspector (for testing)

```bash
npx @modelcontextprotocol/inspector uv run garmin-mcp
```

### With Claude Desktop

Add to `~/Library/Application Support/Claude/claude_desktop_config.json`:

```json
{
  "mcpServers": {
    "garmin": {
      "command": "uvx",
      "args": [
        "--python", "3.12",
        "--from", "git+https://github.com/Taxuspt/garmin_mcp",
        "garmin-mcp"
      ],
      "env": {
        "GARMIN_EMAIL": "YOUR_GARMIN_EMAIL",
        "GARMIN_PASSWORD": "YOUR_GARMIN_PASSWORD"
      }
    }
  }
}
```

## Common Patterns

### Date Parameters

Many tools accept dates in `YYYY-MM-DD` format:
```python
async def get_data(date: str) -> str:
    """Get data for a specific date

    Args:
        date: Date in YYYY-MM-DD format
    """
```

### Activity IDs

Activity IDs are typically large integers (e.g., `12345678901`):
```python
async def get_activity_detail(activity_id: int) -> str:
```

### Return Types

All tools return `str` (MCP requirement). Complex objects are returned as JSON strings.

## Troubleshooting

### Method doesn't exist in garminconnect

**Always check [example.py](https://github.com/cyberjunky/python-garminconnect/blob/master/example.py) and [demo.py](https://github.com/cyberjunky/python-garminconnect/blob/master/demo.py) first!**

If the method you're trying to use isn't documented there, it likely doesn't exist in the library.

### Unexpected output format

Check the example files to see what the actual API returns. The Garmin API can return different structures than expected.

### Authentication issues

For MFA accounts, run `garmin-mcp-auth` first to pre-authenticate and save tokens.

Check logs at:
- macOS: `~/Library/Logs/Claude/mcp-server-garmin.log`
- Windows: `%APPDATA%\Claude\logs\mcp-server-garmin.log`

## Key Dependencies

- `garminconnect==0.3.2` - Garmin Connect API wrapper
- `mcp>=1.23.0` - Model Context Protocol SDK
- `fitparse>=1.2.0` - FIT file parsing for activity analysis
- `python-dotenv==1.2.2` - Environment variable management
- `requests==2.33.0` - HTTP client

## Resources

- [python-garminconnect GitHub](https://github.com/cyberjunky/python-garminconnect)
- [example.py - API examples](https://github.com/cyberjunky/python-garminconnect/blob/master/example.py)
- [demo.py - Comprehensive API demo](https://github.com/cyberjunky/python-garminconnect/blob/master/demo.py)
- [MCP Documentation](https://modelcontextprotocol.io/)
