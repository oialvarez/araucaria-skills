# araucaria-skills

My portable agent harness for Claude Code and Gemini / Antigravity: global instructions,
deterministic assembly pipeline skills, hard-gate hooks/verifiers, and reference cartridges. Nothing company-specific lives here.

## Layout

| Path | What it is |
|---|---|
| `AGENTS.md` | Global instructions. `~/.claude/CLAUDE.md` and `~/.gemini/GEMINI.md` are symlinks to it. |
| `skills/<name>/SKILL.md` | Portable pipeline roles (`pipe-*`), reference cartridges (`ref-*`), and workflow skills. |
| `bin/hook-guard.sh` | Dual-protocol `PreToolUse` sandbox (`~/.local/bin/agy-hook-guard`) for Antigravity & Claude Code. |
| `bin/verify-gate.sh` | Independent binary gate verifier (`~/.local/bin/verify-gate`) returning `PASS`/`FAIL`. |
| `bin/pipeline.sh` | Pipeline orchestrator & state cleaner (`~/.local/bin/agy-pipe`). |
| `hooks/hooks.json` | Antigravity lifecycle hooks config, symlinked to `~/.gemini/config/hooks.json`. |
| `claude/settings.json` | Claude Code settings, push-protection `deny` rules, and `PreToolUse` hooks merged on install. |
| `docs/retired-pipeline.md` | Why the old SDLC phase pipeline was retired, so it is not rebuilt. |
| `install.sh` | Links instructions, skills, hooks, binaries, and merges Claude settings. Safe to re-run. |

## Assembly Pipeline Usage

### Mode 1: Claude Code CLI (headless autonomous, zero shared context)

```bash
git checkout -b feat/URSA-1234-short-desc
AGENT_CLI=claude agy-pipe run URSA-1234 "Short feature or bug brief" story
```

### Mode 2: Antigravity UI (interactive / subagent, zero CLI dependency)

```bash
git checkout -b feat/URSA-1234-short-desc
agy-pipe init URSA-1234 "Short feature or bug brief" story
```

Repeat for each stage (`planner` -> `implementor` -> `integrator` -> `securator`):
1. Get the exact stage prompt: `agy-pipe next`
2. Run that prompt in a clean Antigravity conversation or subagent.
3. Verify and advance the gate: `agy-pipe advance` (use `agy-pipe advance --retry` if `integrator` or `securator` fails and needs to return to `implementor`).
4. Once `ready_to_commit`, follow `commit-message`, then clean state & unlock: `agy-pipe clean URSA-1234`.

## Two layers

```
~/workspace/araucaria-skills/      portable, versioned here
  AGENTS.md  ───────────────────── imports ──┐
  skills/pipe-*, ref-*, commit-message, ...  │
  bin/, hooks/                               │
                                             ▼
~/.gemini/config/                  company layer, not versioned here
  company.md                       systems, URLs, prefixes, company skill list
  hooks.json                       ──▶ ~/workspace/araucaria-skills/hooks/hooks.json
  skills/                          merged folder: symlinks to portable skills
                                   + real folders for company skills
  skills-retired/

~/.claude/skills, ~/.gemini/antigravity/skills  ──▶  ~/.gemini/config/skills
~/.local/bin/{agy-pipe,verify-gate,agy-hook-guard} ──▶ ~/workspace/araucaria-skills/bin/*
```

Portable skills read company details (Jira base URL, ticket prefixes, gold examples) from
`company.md` instead of hard-coding them.

## New machine or new company

```bash
git clone git@github.com:oialvarez/araucaria-skills.git ~/workspace/araucaria-skills
~/workspace/araucaria-skills/install.sh
```

Then write the new company's `~/.gemini/config/company.md` and add its domain skills as real
folders in `~/.gemini/config/skills/`. When leaving a company, delete that overlay and its
skill folders; this repo stays.

## Third-party skills (not copied here)

Installed with the `skills` CLI into `~/.agents/skills` (tracked in `~/.agents/.skill-lock.json`):

| Skill | Source |
|---|---|
| `find-skills` | vercel-labs/skills |
| `vercel-react-best-practices` | vercel-labs/agent-skills |
| `supabase-postgres-best-practices` | supabase/agent-skills |
