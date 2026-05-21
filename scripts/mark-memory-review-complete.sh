#!/usr/bin/env bash
set -euo pipefail

# Mark a lucid-dreaming memory review as completed.

CLAUDE_HOME="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
STATE_DIR="$CLAUDE_HOME/memory/lucid-dreaming"
LAST_RUN_FILE="$STATE_DIR/.last-run"
PENDING_FILE="$STATE_DIR/pending.json"

mkdir -p "$STATE_DIR"
date +%s > "$LAST_RUN_FILE"
rm -f "$PENDING_FILE"

echo "Marked lucid-dreaming review completed: $LAST_RUN_FILE"
