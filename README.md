# Orc — multi-agent workflows for Claude Code (and Pi, and Codex)

Orc turns one Claude Code session into an orchestrator that delegates bounded jobs to specialist
agents and keeps the decisions for itself.

| Skill | What it does |
|-------|--------------|
| `/orc:loop <task or milestone>` | **Build loop.** Takes one change to commit-ready: contract → implement → run it → review by two model families → triage → fix only what blocks → check the delta → stop. At most two fix rounds. |
| `/orc:run <task>` | **Workflow router.** Adversarial research (W1), feature (W2), bug fix (W3), branch review (W6), comment trim (W7), session mining, harness review. Implementation steps run through the build loop. |

Claude Code has its own `/loop` and `/run`, so always type the `orc:` prefix.

## Why the build loop looks like this

The rules are in `skills/loop/SKILL.md`. These are the reasons:

- **The result is run before anyone reviews it.** Most of the bugs that escaped earlier loops could not
  be seen in the diff. What the agent can't run is handed to you once, at the end, and the change is
  reported as "built, not accepted".
- **Reviewers report everything, the orchestrator triages.** Reviewers asked to find problems always
  find some, and fixing every one produces defensive code, extra layers and tests for impossible cases.
  Only a realistic failure caused by the change starts a fix round. Dismissing a serious finding takes
  proof.
- **Two model families review every change,** because they find different bugs: Claude, plus Codex.
  Gemini steps in when Codex is unavailable or wrote the change, and challenges high-risk plans. With
  neither installed, a second Claude agent steps in and the report says so.
- **Fix rounds are reviewed as a delta, and there are at most two.** A fresh reviewer re-reading the
  whole diff always finds something new. Then a person decides.
- **It doesn't stop to ask** unless the goal would change, a decision is hard to undo, or a blocker is
  left after round two.
- **Decisions live in the plan and the loop log, not in code.** Reviewers get the log, so settled points
  stay settled, and workers don't write rebuttals into comments.

## Agents

| Agent | Role | Model, effort |
|-------|------|-------|
| `orc:researcher` | Answers a question about the code with evidence; writes research docs only | Opus, medium |
| `orc:planner` | Smallest plan that meets the goal: acceptance, scope, size, milestones | Opus, high |
| `orc:worker` | Implements a milestone or triaged fixes; smallest diff, no comment slop | Opus, medium |
| `orc:reviewer` | Correctness review against the contract, plus what to delete. Read-only | Opus, high |
| `orc:sceptic` | Tries to break a proposal, plan or high-risk change. Read-only | Opus, high |
| `orc:codex-reviewer` | A review or plan challenge from the Codex CLI, verified against the code | Sonnet driving Codex |
| `orc:agy-reviewer` | The same from Gemini through the agy CLI, or a research question | Sonnet driving agy |
| `orc:codex-trimmer` | On demand: cuts comment slop, verified comment-only against a snapshot | Sonnet driving Codex |
| `orc:session-analyzer` | Proposes at most ten lessons from a session, and where each belongs | Opus, medium |

## Install

Claude Code:

    ./install.sh          # adds the local marketplace and installs the plugin; restart Claude Code

Claude Code reads this folder live: whatever branch is checked out here is what runs. After an edit,
start a new session or type `/reload-plugins`. Use a git worktree for changes you want to try first, and
load it with `claude --plugin-dir <worktree>`.

Pi and Codex get generated copies. `agents/` and `skills/` are the only sources; `pi/` and `codex/` are
generated and gitignored. Rerun the script after every edit:

    ./install-pi.sh       # regenerates pi/, links agents into ~/.pi/agent/agents, installs /skill:orc
    ./install-codex.sh    # regenerates codex/, links the orc skill into ~/.agents/skills and the orc_* agents into ~/.codex/agents

In Codex, Orc's agents run with your session's sandbox; the read-only ones are only told not to edit.
Pi reads `~/.agents/skills` too: if you use both, turn that copy off in Pi with `pi config`.

Optional, for the second model family:

- the [Codex CLI](https://github.com/openai/codex) (`codex login`);
- the Antigravity CLI (`agy`, signed in) and `jq`. It uses Gemini 4 Neon; `ORC_AGY_MODEL` changes that.

To avoid a permission prompt per run, allowlist `Bash(<orc path>/scripts/ext-review.sh:*)`, and
`Bash(codex:*)` for the trimmer.

## Scripts

| Script | What it does |
|--------|--------------|
| `snapshot.sh` | Prints a git tree id for the working tree, untracked files included, without touching the index |
| `diff-stats.sh` | Counts added production, test and comment lines, and compares them with `--estimate` |
| `ext-review.sh` | Runs Codex or agy read-only on one packet (brief plus diff or document) and checks that the answer is about that packet. Files of each run stay in `<repo>/.orc/`, which git ignores |
| `sync-mirrors.sh` | Generates the Pi and Codex copies |
| `test.sh` | Tests all of the above with stub CLIs in a few seconds. Run it after every edit |

## Repository integration

Agents read the repo's `AGENTS.md` / `CLAUDE.md` and knowledge docs (`.agent/knowledge/` when
present) and follow its plan and git rules. The contract and a one-line summary per loop go into the
repo's plan file, the loop log into its scratch folder. Follow-ups are filed the repo's way.

See `CHANGELOG.md` for what changed and why.
