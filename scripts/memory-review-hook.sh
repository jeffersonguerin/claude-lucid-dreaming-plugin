#!/usr/bin/env bash
set -euo pipefail

# Claude Code Stop hook helper. It records that lucid-dreaming is due; it does
# not launch an agent or edit memory files.

CLAUDE_HOME="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
STATE_DIR="$CLAUDE_HOME/memory/lucid-dreaming"
PENDING_FILE="$STATE_DIR/pending.json"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

input="$(cat || true)"

check_log="$(mktemp)"
trap 'rm -f "$check_log"' EXIT

if ! bash "$SCRIPT_DIR/memory-review-due.sh" >"$check_log" 2>&1; then
  exit 0
fi

mkdir -p "$STATE_DIR"
timestamp="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
reason="$(tr '\n' ' ' <"$check_log" | sed 's/"/\\"/g')"

python3 - "$PENDING_FILE" "$timestamp" "$reason" "$input" <<'PY'
import json
import sys

path, timestamp, reason, raw_input = sys.argv[1:5]
try:
    hook_input = json.loads(raw_input) if raw_input.strip() else {}
except json.JSONDecodeError:
    hook_input = {"raw_input": raw_input}

payload = {
    "skill": "lucid-dreaming",
    "created_at": timestamp,
    "reason": reason,
    "cwd": hook_input.get("cwd"),
    "session_id": hook_input.get("session_id"),
    "transcript_path": hook_input.get("transcript_path"),
}

with open(path, "w", encoding="utf-8") as f:
    json.dump(payload, f, indent=2)
    f.write("\n")
PY

printf '{"continue":true,"systemMessage":"lucid-dreaming memory review is due; pending marker written under ~/.claude/memory/lucid-dreaming."}\n'
