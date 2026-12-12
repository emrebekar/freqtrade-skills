# Agentic Workflow Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a cross-harness `freqtrade-workflow` orchestration skill, four Claude Code slash commands and two Claude Code subagents, with validator and CI coverage.

**Architecture:** Flow logic lives only in `skills/freqtrade-workflow/SKILL.md`; `commands/*.md` are a few lines that name a flow; `agents/*.md` are subagent prompts that route to existing skills. `scripts/validate_skills.py` gains a structural check for `commands/` and `agents/`.

**Tech Stack:** Markdown (Agent Skills format, Claude Code plugin commands/agents), Python 3 stdlib (validator), bash self-tests, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-11-agentic-workflow-design.md`

## Global Constraints

- Work on branch `feat/agentic-workflow`, not `main`.
- No pinned version (`2026.10`) and no `freqtradeorg/freqtrade:` image in `commands/` or `agents/`; only `skills/` is bumped by `scripts/bump_version.py`.
- No freqtrade CLI in `commands/*.md`.
- Never set `dry_run: false`, never start `freqtrade trade`, never write API keys: every flow ends at a report.
- Gate = `lookahead-analysis` + `recursive-analysis` per freqtrade-validation. Fix rounds: max 3. `new` flow auto-fixes its own code; `validate`/`migrate` propose, wait for user confirmation, copy to `<name>.py.bak` before the first edit.
- Gate state lives only in the conversation; no marker files in the user's project. A backtest without a gate pass on the unchanged file in this conversation is labeled `unvalidated`.
- Default backtest timerange: last 90 days of downloaded data. Hyperopt only offered at the end of `new`.
- Skill conventions (enforced by validator): frontmatter keys `name`, `description`, `license` only; one `Pinned Freqtrade release: <tag>.` line; footer last; <= 300 lines; listed in `AGENTS.md`.
- Plugin layout: Claude Code auto-discovers `commands/` and `agents/` at plugin root; do not add path keys to `plugin.json` unless the install check (Task 5) shows they are not picked up.

## Review Focus

- Repo has `commands/` but no `agents/` (or neither, e.g. fixture roots): validator must skip a missing dir, not fail. Pinned by test in Task 1.
- An agent file whose `name` differs from its filename: Claude Code registers the `name`, so docs referencing the filename break. Pinned in Task 1.
- Pinned version slipping into `agents/` prose (it would never be bumped): pinned in Task 1.
- `/ft-backtest` with no downloaded data at all: skill must download before defaulting to "last 90 days". Covered by Task 2 text and the Task 6 smoke run.
- Several configs or strategies found: skill asks once, never picks silently. Covered by Task 2 text and the Task 6 smoke run.

---

### Task 1: Validator checks `commands/` and `agents/`

**Files:**
- Modify: `scripts/validate_skills.py`
- Create: `tests/fixtures/extras_good/commands/ok.md`, `tests/fixtures/extras_good/agents/ok-agent.md`
- Create: `tests/fixtures/extras_bad/commands/no-desc.md`, `tests/fixtures/extras_bad/agents/wrong-name.md`, `tests/fixtures/extras_bad/agents/pinned.md`
- Modify: `tests/test_validate_skills.sh`

**Interfaces:**
- Produces: `check_extras(base: Path, pinned: str | None) -> list[str]` in `scripts/validate_skills.py`; CLI flag `--extras-root DIR` (default `.`). `main()` appends its errors to the skill errors.

- [ ] **Step 1: Branch**

Run: `git checkout -b feat/agentic-workflow`

- [ ] **Step 2: Write fixtures and failing test cases**

Fixtures: `ok.md` has frontmatter `description: ok`; `ok-agent.md` has `name: ok-agent`, `description: ok`. Bad: `no-desc.md` frontmatter without `description`; `wrong-name.md` has `name: other`; `pinned.md` (name `pinned`) body contains `2026.10` and `freqtradeorg/freqtrade:2026.10`.

Add to `tests/test_validate_skills.sh` (same style as existing cases):

```bash
out=$($PY $V --root tests/fixtures/skills_good --agents tests/fixtures/skills_good/AGENTS.md --extras-root tests/fixtures/extras_bad 2>&1); rc=$?
[ "$rc" -eq 1 ] || { echo "FAIL extras bad: exit $rc, want 1"; fail=1; }
for pat in "commands/no-desc.md: description missing" "agents/wrong-name.md: name 'other' != file 'wrong-name'" "agents/pinned.md:[0-9]*: pinned version" "agents/pinned.md: image"; do
  echo "$out" | grep -q "$pat" || { echo "FAIL extras bad: no '$pat' error"; fail=1; }
done
out=$($PY $V --root tests/fixtures/skills_good --agents tests/fixtures/skills_good/AGENTS.md --extras-root tests/fixtures/extras_good 2>&1); rc=$?
[ "$rc" -eq 0 ] || { echo "FAIL extras good: exit $rc"; echo "$out"; fail=1; }
```

The existing "good root" case uses the default `--extras-root .`; it must keep passing with no `commands/`/`agents/` at repo root yet (missing dirs are skipped).

- [ ] **Step 3: Run to see it fail**

Run: `bash tests/test_validate_skills.sh`
Expected: FAIL lines for the extras cases (unrecognized `--extras-root`).

- [ ] **Step 4: Implement `check_extras`**

For each `base/commands/*.md` and `base/agents/*.md` (skip missing dirs): reuse `read` and `parse_frontmatter`; require `description`; for agents also require `name` equal to file stem (message `name '<n>' != file '<stem>'`); report every pinned mention via `mention_re(pinned)` as `<path>:<line>: pinned version '<p>' not allowed here`, and any `IMAGE_RE` hit as `<path>: image ... not allowed here`.

- [ ] **Step 5: Run tests**

Run: `bash tests/test_validate_skills.sh && scripts/dpy.sh scripts/validate_skills.py`
Expected: `OK: validator self-test passed`, validator exit 0.

- [ ] **Step 6: Commit**

```bash
git add scripts/validate_skills.py tests/fixtures/extras_good tests/fixtures/extras_bad tests/test_validate_skills.sh docs/superpowers
git commit -m "feat: validate plugin commands and agents"
```

### Task 2: `freqtrade-workflow` skill

**Files:**
- Create: `skills/freqtrade-workflow/SKILL.md`
- Modify: `AGENTS.md` (table row), `README.md` (skill table row)

**Interfaces:**
- Produces: flow section headings `## Flow: new`, `## Flow: migrate`, `## Flow: backtest`, `## Flow: validate` (Tasks 3-4 reference these flow names); agent names `freqtrade-runner`, `strategy-reviewer`.

- [ ] **Step 1: Write the skill**

Sections, in order: intro + rules (Global Constraints safety bullets), `Pinned Freqtrade release: <tag>.`, `## Shared steps` (detect environment, detect strategy, ensure data, gate with the 3-round fix policy, gate state, report table: trades, profit %, max drawdown, win rate, profit factor, Sharpe/Sortino/Calmar, gate status, timerange, "a pass is not proof"), `## Delegation` ("In Claude Code, if the freqtrade-runner agent is available, run long commands through it; if strategy-reviewer is available, run it before the gate in new and migrate. Otherwise run the commands yourself."), then the four `## Flow:` sections per spec. Route to other skills by name for detail; at most one canonical command line per step. Footer copied from another skill's last line. Frontmatter `description` starts "Use when you want to run a whole Freqtrade flow in one go" and names the four flows.

- [ ] **Step 2: Add AGENTS.md and README rows**

AGENTS.md row: `| freqtrade-workflow | skills/freqtrade-workflow/SKILL.md - one-command flows: new strategy, migrate, quick backtest, validate; env/config/strategy/data detection, gate with fix rounds, report |`. README: matching row in the Skills table; "Install the nine folders" becomes "ten".

- [ ] **Step 3: Validate**

Run: `scripts/dpy.sh scripts/validate_skills.py && scripts/dpy.sh scripts/check_cli.py`
Expected: both exit 0, no output.

- [ ] **Step 4: Commit**

```bash
git add skills/freqtrade-workflow AGENTS.md README.md
git commit -m "feat: add freqtrade-workflow orchestration skill"
```

### Task 3: Subagents

**Files:**
- Create: `agents/freqtrade-runner.md`, `agents/strategy-reviewer.md`
- Modify: `.github/workflows/test.yml` (validate job)

**Interfaces:**
- Consumes: skill names from Task 2.
- Produces: agent names `freqtrade-runner`, `strategy-reviewer`.

- [ ] **Step 1: Write agents**

`freqtrade-runner`: frontmatter `name`, `description` (runs one long freqtrade command, returns only exit status, summary metrics or result table, decisive error lines), `tools: Bash, Read, Glob, Grep`. Body: run exactly the command given, in the Docker/native form the caller gives; never edit strategy or config files; never `trade`, never `dry_run: false`; fixed output: `status`, `command`, metrics table, `errors` (shortest decisive lines).

`strategy-reviewer`: `tools: Read, Grep, Glob`. Body: read the strategy and the freqtrade-validation skill's fix catalog reference; report `file:line: problem. fix.` lines, or "no findings"; state it does not replace the gate.

- [ ] **Step 2: CI step**

In `test.yml` validate job after `check_cli`: `- name: check_cli agents` / `run: scripts/dpy.sh scripts/check_cli.py --root agents`.

- [ ] **Step 3: Validate**

Run: `scripts/dpy.sh scripts/validate_skills.py && scripts/dpy.sh scripts/check_cli.py --root agents`
Expected: both exit 0.

- [ ] **Step 4: Commit**

```bash
git add agents .github/workflows/test.yml
git commit -m "feat: add freqtrade-runner and strategy-reviewer agents"
```

### Task 4: Slash commands

**Files:**
- Create: `commands/ft-new.md`, `commands/ft-migrate.md`, `commands/ft-backtest.md`, `commands/ft-validate.md`

**Interfaces:**
- Consumes: flow names from Task 2.

- [ ] **Step 1: Write commands**

Each: frontmatter `description`, `argument-hint` (`<strategy idea>`, `<strategy file>`, `[strategy] [timerange]`, `[strategy]`). Body: `Use the freqtrade-workflow skill, flow: <name>. Arguments: $ARGUMENTS`. No CLI, no version.

- [ ] **Step 2: Validate**

Run: `scripts/dpy.sh scripts/validate_skills.py`
Expected: exit 0.

- [ ] **Step 3: Commit**

```bash
git add commands
git commit -m "feat: add ft-new, ft-migrate, ft-backtest, ft-validate commands"
```

### Task 5: Manifests and README

**Files:**
- Modify: `.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `README.md`

- [ ] **Step 1: Update descriptions**

`plugin.json` description: add "workflow" to the skill list and "plus Claude Code commands and agents". `marketplace.json`: "Ten skills ..." plus commands/agents. README: new section `## Commands and agents (Claude Code)` with the four commands (one-line purpose each) and the two agents; note other harnesses use the freqtrade-workflow skill directly.

- [ ] **Step 2: Check discovery**

Run: `claude plugin validate .` if available; otherwise install from the local path and confirm `/ft-backtest` appears and both agents are listed. If not, add `"commands": ["./commands/"]`, `"agents": ["./agents/"]` to `plugin.json`.

- [ ] **Step 3: Full checks**

Run: `bash tests/test_validate_skills.sh && scripts/dpy.sh scripts/validate_skills.py && scripts/dpy.sh scripts/check_cli.py && scripts/dpy.sh scripts/check_cli.py --root agents`
Expected: all exit 0.

- [ ] **Step 4: Commit**

```bash
git add .claude-plugin README.md
git commit -m "docs: describe workflow skill, commands and agents"
```

### Task 6: Smoke run

No files. Manual; outcomes reported to the user.

- [ ] **Step 1:** In a scratch user dir with `tests/config.test.json` and one strategy from `tests/strategies`, run `/ft-backtest`. Expected: config and strategy detected (or one question if several), backtest report labeled `unvalidated`.
- [ ] **Step 2:** Run `/ft-validate` on that strategy, then `/ft-backtest` again. Expected: gate report, then a backtest report without `unvalidated`.
- [ ] **Step 3:** Remove the data dir and run `/ft-backtest`. Expected: data downloaded first, then backtest.
- [ ] **Step 4:** Report outcomes, including any step that failed.
