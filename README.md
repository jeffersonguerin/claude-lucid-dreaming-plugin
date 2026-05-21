# lucid-dreaming

A Claude Code plugin for deliberate review and autonomous maintenance of Claude's local memory state — both Claude Code's auto memory (`~/.claude/projects/<project>/memory/`) and the memory tool's `/memories` directory.

## What it does

- **Audits** memory files for stale facts, sensitive content, bloated indexes, and broken references — without editing.
- **Removes** narrow targets on request (`forget X about Y`), with a backup before any change.
- **Runs autonomous dreams** that score current vs candidate memory under a 7-criterion Dream Improvement Gate and only edit when the delta justifies it.
- **Wires an optional Stop hook** that writes a "review due" marker so the next session can act on it.

## Components

| Path | What |
|---|---|
| `.claude-plugin/plugin.json` | Plugin manifest. |
| `skills/lucid-dreaming/SKILL.md` | The workflow. Auto-triggers when the user mentions Claude memory, MEMORY.md, /memories, remember, forget, or dream. |
| `skills/lucid-dream-cmd/SKILL.md` | User-invoked entry point. Run as `/lucid-dreaming:lucid-dream-cmd [mode=…] [store=…] [scope=…]`. Prefer this over auto-trigger when you actually need a review to happen. |
| `agents/dream-shard-analyst.md` | Read-only subagent used by the autonomous dream workflow to analyze a bounded memory slice (stale-and-contradictions, sensitive-content, duplication-and-conciseness, or usefulness). Returns structured evidence; never edits. Spawned by the orchestrator, one shard per instruction. |
| `hooks/hooks.json` | Stop hook → `scripts/memory-review-hook.sh`. Opt in by enabling plugin hooks. |
| `scripts/*.sh` | Helpers used by the hook and the autonomous dream path. |
| `evals/lucid-dreaming-trigger-evals.json` | Trigger-rate eval set used during description optimization. Shipped intentionally so users can benchmark trigger rate themselves with `anthropic-skills:skill-creator`. Not loaded at runtime. |

## Install

```bash
claude plugin install <path-to-this-directory>
```

Once published to a marketplace, install by name instead.

## Invocation paths

Auto-trigger from the description is best-effort. Measured trigger rate on substantive memory queries stayed under 11% across 5 description rewrites, while precision held at 100%. Prefer one of these deterministic paths:

1. **`/lucid-dreaming:lucid-dream-cmd`** — explicit and on-demand. Defaults to `mode=proposal-only` so nothing gets edited without a Gate score.
2. **Stop hook** — passive. Once enabled, every session-end check writes a marker if a review is due; the next session sees the marker and acts.
3. **`bash scripts/dream-prompt.sh [flags] | claude -p`** — unattended cron / batch. The prompt names the skill explicitly and supplies `mode/store/scope` as flags.

## Dream Improvement Gate (autonomous mode)

Autonomous edits are gated. The orchestrator scores the current file (as-is) and the candidate (with the proposed change applied) on 7 criteria — Accuracy, Usefulness, Safety, Freshness, Conciseness, Evidence, Fit — on a `-2..+2` scale, sums each side, and computes `dream_delta = candidate_total - current_total`. Edits apply only when `dream_delta >= +2` *and* neither Accuracy nor Safety scores `-2`. Backups are written before any direct edit. Full rubric in `skills/lucid-dreaming/SKILL.md`.

## Legacy install path

`scripts/install.sh` predates the Claude Code plugin system. It copies SKILL.md under `~/.claude/skills/lucid-dreaming/` and wires the Stop hook directly into `~/.claude/settings.json`. Use only if you're not running the plugin loader; otherwise `claude plugin install` is the right path. `scripts/test-memory-review.sh` exercises that legacy install — not the plugin.

## Development artifacts (excluded from plugin install)

These live in the repo for development continuity but are excluded from version control via `.gitignore`:

- `lucid-dreaming-workspace/` — fixtures + outputs from the 3 functional test runs (audit / forget / autonomous dream).
- `.skill-creator-patched/` — local patched copy of the `anthropic-skills:skill-creator` plugin (Windows `select.select` and cp1252 fixes).
- `run_loop.log` — log of description optimization runs.

## Build evidence

The skill body was validated by 3 Sonnet 4.6 subagents running it against a mock auto-memory fixture (see `lucid-dreaming-workspace/iteration-1/`):

- **Audit**: 8 findings, including secret and PII exposure flagged as critical, with no values echoed in the report.
- **Forget**: scope-narrow removal with backup created before edit.
- **Autonomous dream**: Gate scored `dream_delta=+7`, orchestrator-only writes, pre-edit backups, post-edit validation checklist all clean.

The trigger-rate eval (`evals/lucid-dreaming-trigger-evals.json`, 12 train / 8 test, run 3× per query under Sonnet 4.6) showed that auto-trigger fires rarely on substantive memory queries. Claude treats most of them as one-shot file ops it can handle without consulting a skill. The deterministic invocation paths above exist for this reason.
