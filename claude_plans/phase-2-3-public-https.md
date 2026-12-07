# Phase 2 + 3 — Access protection and public HTTPS (detailed plan)

Part of the master plan: `claude_plans/implementation-plan.md`.
**Goal:** the Phase 1 container is reachable from Anthropic's cloud at a public `https://…` URL on port 443, protected by the bearer token, so the claude.ai custom connector (Phase 4) can use it.
**Branch:** `phase-2` (from `main`).
**Effort:** 2a + 3a ~1 evening; 3b (Oracle VM) ~1 evening + signup time.

## Why combine the phases
Phase 2's main decision (auth) is already made and done: the built-in bearer token works and compose refuses to start without it (Phase 1). What is left of Phase 2 is small (a commit hook + an exposure check), and it only makes sense once something is public. So: 2 → 3a → 3b.

## Progress log
- **2026-12-07** — Plan written. Checked: the MCP SDK (mcp 1.28.1) turns on DNS-rebinding protection (a `Host` header allowlist of `127.0.0.1`/`localhost`) only when the server binds a loopback address. The container binds `0.0.0.0`, so requests with `Host: <name>.ts.net` pass. Don't run the server natively with `GARMIN_MCP_HOST=127.0.0.1` behind Funnel: it would answer 421 "Invalid Host header".
- **2026-12-07** — **2.1 done.** `.claude/hooks/block-secrets.sh` (PreToolUse on Bash + git pre-commit via `.githooks/`). Tested: 10 sample commands (secrets blocked, `.env.example` and normal adds allowed); a dummy `deploy/.env.test-hook` was blocked by the Claude hook on `git add -A` and by the git hook on `git commit`; dummy removed. Gotcha: the Claude hook reads the whole command text, so a heredoc containing `git add <secret>` lines is blocked too (harmless; write such test files with the Write tool). **2.2 done:** logs show the bearer-token line; `/.well-known/*`, `/register`, `/authorize`, `/token`, `POST /mcp` all 401 without the token; `/healthz`, `/readyz` 200; access logs = IP + path only → keep. Next: 3a (Ksenia installs Tailscale).
- **2026-12-07** — **3a: Funnel up** at `https://ksenia.taila84488.ts.net/` → `127.0.0.1:8000` (`tailscale funnel --bg 8000`; the first run printed an admin-console link to enable Funnel for the tailnet). Checked through the public URL: valid Let's Encrypt cert for `ksenia.taila84488.ts.net`, `/healthz` `ok`, `/readyz` 200, `POST /mcp` and `/.well-known/*` 401 without the token. The very first request timed out (000) while the cert was being issued; fine on retry. Phone on mobile data: `/healthz` → `ok`. Next: Phase 4 connector.
- **2026-12-07** — **Connector works (Phase 4 step 1 + 2).** claude.ai web → Settings → **Plugins** → Connectors → Browse plugins → Add custom connector (the UI moved from "Settings → Connectors"). The dialog auto-detected **API key**, Send as `Authorization: Bearer`; token entered alone. "List my workouts" worked on the web and in the phone app: a connector added on the web also shows up on the phone. Server log over that window: 200/202 for the real calls, 4× 401 (the dialog's auth probe) and 6× `POST /mcp` 400 (unclear; maybe client probes, e.g. GET-less session/SSE checks; nothing visible failed). Next: 3b Oracle VM; in parallel Phase 4 steps 1b + 3 (training-context instructions, check a scheduled workout on the watch).
- **2026-12-07** — **Phase 4 step 3 done:** a workout requested from the phone app (claude.ai connector → Funnel → Mac container) was scheduled and showed up on the watch. Full chat → watch flow works. Open: Phase 4 step 1b (training-context instructions), then 3b Oracle VM.
- **2026-12-07** — **Hosting switched from Oracle to Google Cloud.** Oracle signup was refused ("couldn't complete your registration"; no VPN/proxy active, IP = home DSL Berlin, cause unknown). Chose GCP **free tier e2-micro** (us-central1-c, 1 GB RAM, x86_64, Ubuntu 24.04, 30 GB `pd-standard`, ephemeral external IPv4, Standard provisioning, no Ops Agent, no snapshots). Gotchas in the create form: defaults are e2-medium + **balanced** disk (billed); "Spot" had to be switched to Standard; automatic restart was off. The estimate never shows the free tier. Open question: whether the in-use external IPv4 (~$3.65/mo) is covered → check **Billing → Reports** after 2–3 days (account is on the free trial, so no real charge until upgraded).
- **2026-12-07** — **3b on the GCP VM done up to the connector switch.** apt upgrade (unattended-upgrades already on); **2 GB swap** + `vm.swappiness=10`; Docker 29.10 from Docker's apt repo, user in `docker` group, json-file log rotation (10m×3). `git clone` of `main` over HTTPS (repo public), `core.hooksPath .githooks`. Image built **on the VM** (x86; 2m17s, fine with swap) instead of cross-building on the Mac: no registry needed, updates stay `git pull && compose up -d --build`. Tailscale 1.106.4, node `garmin-mcp`, key expiry disabled. Ksenia created a **new** token on the VM (generated there, never shown) and copied the Garmin tokens via tar-over-ssh into `~/gc-import` (umask 077) → `garmin-tokens` volume → folder deleted. Container healthy; Garmin token login works from the GCP IP. `tailscale funnel --bg 8000` → `https://garmin-mcp.taila84488.ts.net/`: valid cert, `/healthz` 200, `/readyz` ready, `POST /mcp` + `/.well-known/*` 401. Listening: only sshd on public interfaces, 8000 on loopback. SSH over the tailnet works. **Reboot test passed** (container + Funnel back, `/readyz` ready ~15 s after boot). Note: the first `sudo systemctl reboot` over SSH took a while to start; a second call said "already in progress". Next: GCP firewall cleanup, connector switch, Mac Funnel off.
- **2026-12-07** — **Phases 2 + 3 done.** Connector removed + re-added with `https://garmin-mcp.taila84488.ts.net/mcp` and the VM token; calls arrive on the VM (200/202; 401s and 400s again only around adding the connector). Mac Funnel off, Mac container down. GCP firewall: `default-allow-rdp` deleted, `default-allow-ssh` limited to `35.235.240.0/20` (browser-SSH fallback); checked from the Mac: public 22 and 3389 filtered, SSH over the tailnet works (`~/.ssh/config` `garmin-vm` → `garmin-mcp.taila84488.ts.net`). Ops notes in `AGENTS.md`. Open: GCP **Billing → Reports** after 2–3 days (external IPv4 covered or not?).

## Decisions
| Topic | Decision | Why |
|---|---|---|
| Order | **3a first: Funnel on the Mac**, then 3b: VM (Oracle planned; **GCP e2-micro** used, Oracle signup refused) | Gets a public URL in minutes, so Phase 4 (connector + phone) can be tested before the VM exists. Oracle signup/ARM capacity may take days |
| Public entry | Tailscale Funnel → `127.0.0.1:8000` on the host | Free HTTPS with a valid cert, no open router/VM ports; the compose port stays loopback-only |
| Auth | Built-in bearer token (done in Phase 1) | The connector sends `Authorization: Bearer` |
| Secret path (option B) | Not now | Only needed if the connector couldn't send headers; it can |
| Token per host | A **new** `GARMIN_MCP_HTTP_TOKEN` on the VM (not the Mac's) | One leaked token doesn't open both |

## Steps

### 2.1 Commit guard hook (Claude Code agentic practice)
- [x] `.claude/hooks/block-secrets.sh` + a `PreToolUse` hook on `Bash` in `.claude/settings.json`: when the command is a `git commit` or `git add`, check the staged/added paths and **block** (exit 2 + message) if any matches `.env`, `*.env`, `deploy/.env`, `.garminconnect*`, `garmin_tokens.json`, `oauth*_token.json`. Allow `.env.example`.
- [x] Test: stage a dummy `deploy/.env.test-hook` → the hook blocks; `deploy/.env.example` → allowed; delete the dummy file.
- [x] Same rule in `AGENTS.md` (already there as text); mention the hook.
- [x] Decided: also a git `pre-commit` hook (`.githooks/pre-commit`, same script with `--pre-commit`), enabled with `git config core.hooksPath .githooks`. It checks the real index, which the Claude hook can't see for `git add -A && git commit` in one command.

### 2.2 Exposure check (before going public)
- [x] Server logs show "HTTP requests must send 'Authorization: Bearer …'" (the token is set).
- [x] No `/.well-known/*` or `/register` endpoint answers without auth (seen in Phase 1: all 401).
- [x] Decide on log noise: uvicorn access logs show client IP + path only, no headers → OK to keep.

### 3a Funnel on the Mac (temporary public endpoint)
- [x] **Ksenia:** install Tailscale (Mac App Store or `brew install --cask tailscale`), log in, and in the admin console enable **MagicDNS**, **HTTPS certificates** and the **Funnel** node attribute (tailnet policy file).
- [x] **Ksenia:** `tailscale funnel --bg 8000` → serves `https://<mac>.<tailnet>.ts.net/` → `http://127.0.0.1:8000`. Check with `tailscale funnel status`.
- [x] Claude (from the Mac, through the public URL): `/healthz` 200, `/readyz` 200, `POST /mcp` without a token → 401.
- [x] **Ksenia:** from another network (phone on mobile data): open `https://…/healthz` → `ok`.
- [x] Hand over to **Phase 4**: add the claude.ai connector with this URL (`…/mcp`), API key → "Authorization: Bearer". Test from the phone.
- Limits: works only while the Mac is awake and Docker is running. Turn off with `tailscale funnel --bg 8000 off` (or `tailscale funnel reset`) when not testing.

### 3b Permanent VM (done on **Google Cloud free tier e2-micro** instead of Oracle, see progress log)
- [x] ~~Oracle~~ **GCP**: **Ksenia:** sign up (card check, no charge); region with ARM capacity. Create a VM: **Ampere A1 (arm64)**, Ubuntu 24.04, 1–2 OCPU / 6–12 GB (within Always Free). Fallback: AMD micro (then build the image with `--platform linux/amd64`, or build on the VM).
- [x] SSH key login only; `apt upgrade`; unattended-upgrades on.
- [x] Install Docker Engine + compose plugin; install Tailscale, join the tailnet, enable Funnel for this node.
- [x] Firewall: VCN security list + host firewall allow **only SSH** (or nothing, with SSH via Tailscale). Funnel needs no inbound port.
- [x] Repo: `git clone` the fork on the VM (public repo, no secrets in it).
- [x] **Ksenia:** new `deploy/.env` on the VM (`openssl rand -hex 32`).
- [x] **Ksenia:** copy Garmin tokens from the Mac to the VM (log in locally; Garmin may block datacenter logins): `scp -r ~/.garminconnect vm:` then the Phase 1.5 volume-copy command on the VM, then delete the copied folder on the VM.
- [x] `docker compose -f deploy/compose.yaml up -d --build`; check logs, `/readyz`.
- [x] `tailscale funnel --bg 8000` on the VM → new public URL.
- [x] Switch the claude.ai connector to the VM URL (remove + re-add: auth can't be edited) with the VM token. Turn off the Mac's Funnel.
- [x] Reboot test: `sudo reboot` → container and Funnel come back (`restart: unless-stopped`, `--bg` is persistent).

### 3.x Wrap up
- [x] Ops notes in `AGENTS.md` (how to update the VM: `git pull` + `compose up -d --build`; where tokens are).
- [x] Progress log, master plan status, `AGENTS.md` Status; commit.
- [ ] Push `phase-2`, PR, merge into `main`; then `git pull` on the VM (no rebuild needed: the VM image has no hook/docs changes, but keep the VM on `main`).
- [ ] ~2026-12-10: GCP **Billing → Reports**: is the external IPv4 charged? If yes: pay ~$3.65/mo or move to a home machine.

## Exit criteria
- From another network: `https://<host>.ts.net/healthz` → `ok`; `POST /mcp` without the token → 401; with the token (Inspector) → 27 tools.
- The hook blocks committing `.env`/token files.
- VM: survives a reboot; only SSH (or nothing) open inbound; tokens only in the volume.

## Risks / gotchas
- **Host header:** keep the container binding `0.0.0.0` (see the progress log). A native server on `127.0.0.1` behind Funnel → 421.
- **Login from a datacenter IP:** the VM only refreshes tokens, it never logs in with a password. If a refresh fails, re-run `garmin-mcp-auth` on the Mac and copy the tokens again. Never loop restarts on a login failure.
- **Oracle reclaims idle Always Free VMs** (low CPU/network over 7 days). Our load is tiny; upgrading the account to Pay-As-You-Go (still free within limits) avoids reclaiming. Decide at signup.
- **Funnel ports:** only 443, 8443, 10000 are public; the connector needs 443 → use the default.
- **Public URL = public attack surface:** the bearer token is the only lock. Keep it long (32 random bytes), never in chat, logs or git; rotate it by editing `deploy/.env` + `compose up -d` + re-adding the connector.
- **Mac Funnel (3a)** stops when the Mac sleeps; it is for testing, not for daily use.
