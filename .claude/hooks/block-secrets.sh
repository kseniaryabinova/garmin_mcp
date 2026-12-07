#!/usr/bin/env bash
# Block committing secrets (.env files, Garmin tokens).
#
# Two modes:
#   block-secrets.sh             Claude Code PreToolUse hook on Bash (reads the tool call JSON on stdin).
#                                Checks `git add` / `git commit` commands before they run.
#   block-secrets.sh --pre-commit  git pre-commit hook (see .githooks/pre-commit). Checks the real index,
#                                so it also catches commits made outside Claude Code.
# Exit 2 = block (Claude Code shows stderr to the model); exit 1 from the git hook aborts the commit.

set -uo pipefail

# Is this path a secret? Matches on the file name, and on any folder named .garminconnect*.
is_secret() {
  local path="$1" base
  base="${path##*/}"
  case "$base" in
    .env.example | *.env.example) return 1 ;;
  esac
  case "$base" in
    .env | *.env | .env.* | garmin_tokens.json | oauth*_token.json | .garminconnect*) return 0 ;;
  esac
  case "/$path/" in
    */.garminconnect*/*) return 0 ;;
  esac
  return 1
}

# Print the secret paths among the arguments (one per line).
find_secrets() {
  local p
  for p in "$@"; do
    [ -n "$p" ] && is_secret "$p" && printf '%s\n' "$p"
  done
}

if [ "${1:-}" = "--pre-commit" ]; then
  hits=""
  while IFS= read -r -d '' p; do
    is_secret "$p" && hits+="  $p"$'\n'
  done < <(git diff --cached --name-only --diff-filter=ACMR -z)
  if [ -n "$hits" ]; then
    echo "pre-commit: refusing to commit secret files:" >&2
    printf '%s' "$hits" >&2
    echo "Unstage them with: git restore --staged <file>" >&2
    exit 1
  fi
  exit 0
fi

# --- Claude Code PreToolUse mode ---
cmd=$(jq -r '.tool_input.command // empty')
[ -z "$cmd" ] && exit 0
# Fast path: only git add / git commit matter.
printf '%s' "$cmd" | grep -Eq 'git[[:space:]]+(add|commit)' || exit 0

hits=""
all_changes=0

# Look at each simple command (split on ; && || | and newlines).
while IFS= read -r seg; do
  # shellcheck disable=SC2206
  words=($seg)
  [ "${#words[@]}" -ge 2 ] || continue
  [ "${words[0]}" = "git" ] || continue
  case "${words[1]}" in
    add)
      for w in "${words[@]:2}"; do
        w="${w//\"/}"; w="${w//\'/}"
        case "$w" in
          -A | --all | . | -u | --update | :/ | '*') all_changes=1 ;;
          -*) ;;
          *) hits+=$(find_secrets "$w")$'\n' ;;
        esac
      done
      ;;
    commit)
      for w in "${words[@]:2}"; do
        case "$w" in
          -a | --all | -a[a-zA-Z]* | -[a-zA-Z]*a) all_changes=1 ;;
        esac
      done
      ;;
  esac
done < <(printf '%s\n' "$cmd" | sed -E 's/(&&|\|\||;|\|)/\n/g')

# Paths that are (or will be) staged: the index, plus all changes when -A / . / commit -a is used.
staged=$(git diff --cached --name-only 2>/dev/null)
if [ "$all_changes" = 1 ]; then
  staged+=$'\n'$(git diff --name-only 2>/dev/null)
  staged+=$'\n'$(git ls-files --others --exclude-standard 2>/dev/null)
fi
while IFS= read -r p; do
  hits+=$(find_secrets "$p")$'\n'
done <<< "$staged"

hits=$(printf '%s' "$hits" | sed '/^$/d' | sort -u)
if [ -n "$hits" ]; then
  {
    echo "Blocked by .claude/hooks/block-secrets.sh: this would stage or commit secret files:"
    printf '  %s\n' $hits
    echo "Secrets (.env, Garmin tokens) must never be committed. Unstage them (git restore --staged <file>) and leave them out."
  } >&2
  exit 2
fi
exit 0
