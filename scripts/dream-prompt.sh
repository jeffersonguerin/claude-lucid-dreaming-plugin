#!/usr/bin/env bash
set -euo pipefail

MODE="${LUCID_DREAM_MODE:-write}"
STORE="${LUCID_DREAM_STORE:-both}"
SCOPE="${LUCID_DREAM_SCOPE:-claude-home}"
MAX_TOPIC_FILES="${LUCID_DREAM_MAX_TOPIC_FILES:-2}"
MAX_SUBAGENTS="${LUCID_DREAM_MAX_SUBAGENTS:-3}"

usage() {
  cat >&2 <<'EOF'
Usage: bash dream-prompt.sh [--mode write|proposal-only|report-only] [--store auto-memory|memory-tool|both] [--scope TEXT] [--max-topic-files N] [--max-subagents N]
EOF
}

require_number() {
  local name="$1"
  local value="$2"
  if ! [[ "$value" =~ ^[0-9]+$ ]]; then
    echo "Invalid $name: $value" >&2
    exit 2
  fi
}

require_value() {
  local name="$1"
  local value="${2:-}"
  if [[ -z "$value" || "$value" == --* ]]; then
    echo "Missing value for $name" >&2
    usage
    exit 2
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode)
      require_value "$1" "${2:-}"
      MODE="${2:-}"
      shift 2
      ;;
    --store)
      require_value "$1" "${2:-}"
      STORE="${2:-}"
      shift 2
      ;;
    --scope)
      require_value "$1" "${2:-}"
      SCOPE="${2:-}"
      shift 2
      ;;
    --max-topic-files)
      require_value "$1" "${2:-}"
      MAX_TOPIC_FILES="${2:-}"
      shift 2
      ;;
    --max-subagents)
      require_value "$1" "${2:-}"
      MAX_SUBAGENTS="${2:-}"
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

case "$MODE" in
  write|proposal-only|report-only) ;;
  *)
    echo "Invalid --mode: $MODE" >&2
    exit 2
    ;;
esac

case "$STORE" in
  auto-memory|memory-tool|both) ;;
  *)
    echo "Invalid --store: $STORE" >&2
    exit 2
    ;;
esac

require_number "--max-topic-files" "$MAX_TOPIC_FILES"
require_number "--max-subagents" "$MAX_SUBAGENTS"

cat <<PROMPT
Use the lucid-dreaming skill in autonomous dream mode.

Purpose: scheduled memory optimization, like a sleep cycle that consolidates memory.
Mode: $MODE
Store: $STORE
Scope: $SCOPE
Limits:
- Inspect at most $MAX_TOPIC_FILES topic files unless the index points to fewer exact evidence files.
- Use at most $MAX_SUBAGENTS read-only subagents when available and useful.
- Subagents must not edit files. They only return structured reports.
- The main orchestrator is the only writer.

Workflow:
1. Detect substrate(s): whether the memory tool (/memories) is available this turn, and whether Claude Code auto memory exists under ~/.claude/projects/<project>/memory/ (or autoMemoryDirectory). Note if memory is disabled or merely absent.
2. Orient on each present store: read MEMORY.md first for auto memory; run view on /memories first for the memory tool. Read ad-hoc notes.
3. Dispatch read-only subagents only for bounded analysis: stale/contradictions, sensitive risks, and usefulness/concision.
4. Consolidate reports into a candidate memory change set, labeled by store.
5. Score current vs candidate with the Dream Improvement Gate:
   Accuracy, Usefulness, Safety, Freshness, Conciseness, Evidence, Fit; each score ranges from -2 to +2.
   Compute dream_delta = candidate_score - current_score.
6. Apply direct edits only if mode=write, dream_delta >= +2, and neither Accuracy nor Safety is -2.
7. Before direct edits: for auto memory, back up every target file under ~/.claude/memory/lucid-dreaming/backups/; for the memory tool, capture prior content before any destructive command.
8. If mode=proposal-only, or evidence is weak, write one concise ad-hoc proposal instead of editing generated memory.
9. If mode=report-only, do not edit memory.
10. Validate after changes: no new relative dates, no obvious duplication, no exact sensitive values echoed, no unsupported broad rewrite, MEMORY.md still lean.
11. Run scripts/mark-memory-review-complete.sh when the dream completes cleanly and the script is available.

Final report:
- decision: applied, skipped, proposal-only, or needs-user-review
- store(s) reviewed
- score table and dream_delta
- subagent reports summarized
- files / memory paths inspected
- backups or captures recorded
- files changed
- items skipped and why
- residual risks
PROMPT
