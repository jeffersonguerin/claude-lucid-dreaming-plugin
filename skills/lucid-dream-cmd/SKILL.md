---
name: lucid-dream-cmd
description: Run the lucid-dreaming memory review on demand. Use when the user types /lucid-dreaming:lucid-dream-cmd, asks to start an explicit Claude-memory review, requests an autonomous dream run, or wants to forget or consolidate something in their auto memory / memory tool. Accepts mode, store, and scope arguments. Use this in preference to relying on the lucid-dreaming skill auto-triggering, because auto-trigger is unreliable for memory tasks.
argument-hint: "[mode=write|proposal-only|report-only] [store=auto-memory|memory-tool|both] [scope=<text>]"
allowed-tools:
  - Read
  - Write
  - Edit
  - Bash
  - Glob
  - Grep
  - AskUserQuestion
  - Skill
---

# /lucid-dream-cmd — deterministic entry point

The user invoked this skill explicitly. Do not wait for the companion `lucid-dreaming` skill to auto-trigger — apply its workflow now.

User input was: `$ARGUMENTS`

## What to do

1. **Parse arguments** from the input above. Recognized keys, with defaults:
   - `mode`: `write` | `proposal-only` | `report-only` (default `proposal-only`)
   - `store`: `auto-memory` | `memory-tool` | `both` (default `auto-memory`)
   - `scope`: free text describing what to review (default `current project memory`)
   - Bare text without `key=` should be treated as the user's natural-language goal and used to inform `scope`.

2. **Load the companion skill.** Invoke the `lucid-dreaming` skill via the Skill tool. If the Skill tool does not surface it in this environment, read it directly from `${CLAUDE_PLUGIN_ROOT}/skills/lucid-dreaming/SKILL.md` and follow it as authoritative guidance for the rest of this session.

3. **Apply the workflow** per the lucid-dreaming skill's instructions, with the parsed arguments controlling mode/store/scope. The phases are: Detect Substrate → Source Order → Workflow steps 1–5 (Orient, Gather Signal, Consolidate, Apply, Report). For `mode=write` runs, follow the Autonomous Dream Workflow section instead.

4. **Honor the Dream Improvement Gate before any edit.** If `mode=write` is requested, you MUST score current vs candidate per the lucid-dreaming skill's Gate rubric, back up the exact target files (auto memory) or capture prior content (memory tool), and only then edit. Report the Gate score table and the backup paths.

5. **Report** following the "5. Report" section in the lucid-dreaming skill: stores reviewed, files inspected, findings, contradictions, sensitive-content risks, changes written or proposals, residual uncertainty. In autonomous mode also include the final decision (`applied`, `skipped`, `proposal-only`, or `needs-user-review`).

## Notes for you (the assistant)

- This skill exists because the `lucid-dreaming` skill's auto-trigger has very low recall in measured evals (under 11% across 5 description rewrites). The user-invoked path makes invocation deterministic.
- For unattended or cron runs, prefer `${CLAUDE_PLUGIN_ROOT}/scripts/dream-prompt.sh | claude -p` over this command — that script generates a durable prompt the operator can review before scheduling.
- Do not skip the Gate when the user sounds impatient. If they really want to skip scoring, redirect them to a narrow `mode=proposal-only` review or a single `forget`-style edit they can confirm manually.
- Do not echo any literal secret values in your report, even ones the user might have stored in memory on purpose. Refer to secrets by location and variable name only.
