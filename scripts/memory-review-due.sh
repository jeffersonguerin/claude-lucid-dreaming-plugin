#!/usr/bin/env bash
set -euo pipefail

# Return 0 when a Claude Code memory review is due, 1 when it is not due.

INTERVAL_HOURS="${LUCID_DREAM_INTERVAL_HOURS:-24}"
CLAUDE_HOME="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
STATE_DIR="$CLAUDE_HOME/memory/lucid-dreaming"
LAST_RUN_FILE="$STATE_DIR/.last-run"

if ! [[ "$INTERVAL_HOURS" =~ ^[0-9]+$ ]]; then
  echo "Invalid LUCID_DREAM_INTERVAL_HOURS: $INTERVAL_HOURS" >&2
  exit 2
fi

if [[ ! -d "$CLAUDE_HOME" ]]; then
  echo "Claude config directory not found: $CLAUDE_HOME" >&2
  exit 1
fi

if [[ ! -f "$LAST_RUN_FILE" ]]; then
  echo "Lucid dreaming due: first run"
  exit 0
fi

last_run="$(cat "$LAST_RUN_FILE" 2>/dev/null || true)"
if ! [[ "$last_run" =~ ^[0-9]+$ ]]; then
  echo "Lucid dreaming due: invalid last-run timestamp"
  exit 0
fi

now="$(date +%s)"
elapsed=$((now - last_run))
required=$((INTERVAL_HOURS * 3600))

if (( elapsed < 0 )); then
  echo "Lucid dreaming due: last-run timestamp is in the future"
  exit 0
fi

if (( elapsed >= required )); then
  echo "Lucid dreaming due: $((elapsed / 3600))h since last run"
  exit 0
fi

exit 1
