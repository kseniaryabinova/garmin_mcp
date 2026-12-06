# claude_plans

Plans, progress logs, findings and reviews for this fork, written together with Claude.
This folder is the source of truth for project state. Chats and claude.ai project docs are not.

| File | What |
|---|---|
| `implementation-plan.md` | Master plan: phases 0–6, open decisions, risks, Phase 5 backlog |
| `phase-N-*.md` | Detailed plan for one phase, with a dated **progress log** |
| `phase-N-findings.md` | What worked and what didn't when a phase was tested |
| `review-YYYY-MM-DD.md` | Practice reviews (good and bad practices, fixes) |

**Session routine** (every chat or Claude Code session):
- **Start:** read the master plan and the current phase doc, then check `git status` / `git log -3`.
- **End:** append to the phase doc's progress log, tick off steps, move new ideas to the backlog, update `AGENTS.md` → Status, commit.
