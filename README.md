# Orc: multi-agent orchestration for Claude Code, Codex, Gemini and Pi

**Give your coding agent a task. Get back a change that was really run, reviewed, and is ready to commit.**

Orc is an open-source skill that orchestrates software development with AI coding agents. It turns one
session of Claude Code, OpenAI Codex, Google Gemini (Antigravity CLI) or Pi into a team: your session hands
out small jobs to nine specialist agents that research, plan, write code and review it. It checks what comes
back and makes the decisions.

## Install

    curl -fsSL https://raw.githubusercontent.com/gazay/orc/master/install.sh | bash

This sets up every tool you have: Claude Code, Codex, Gemini and Pi. **Run the same line again to update.**
It works on macOS, Linux and WSL. You don't need git to install it, only later, in the projects where Orc
builds something.

Your agent can do it for you: paste the line into its chat.

Then start a new session and type `/orc:run` with your task. In Codex, Gemini and Pi, say it in words:
"Use Orc to fix this bug."

<details>
<summary>Other ways to install, uninstall, optional reviewers</summary>

**As a Claude Code plugin only.** Needs git and Claude Code 2.1.292 or later. The second line updates it.

    claude plugin install orc --marketplace gazay/orc
    claude plugin marketplace update claude-skills && claude plugin update orc@claude-skills

**From a clone,** if you want to change Orc: run `./install.sh` in it.

The curl line and `./install.sh` replace any earlier install. Before you go back to the plugin only,
uninstall.

**Uninstall** what you have:

- Claude Code: `claude plugin marketplace remove claude-skills` (Orc's marketplace, and Orc with it)
- Codex: `rm ~/.codex/agents/orc_*.toml`
- Gemini: `agy plugin uninstall orc`
- Pi: `rm ~/.pi/agent/agents/orc-*.md`
- Last, the shared skill and Orc itself: `rm ~/.agents/skills/orc` and `rm -rf ~/.local/share/orc`

If you set `CODEX_HOME` or `PI_CODING_AGENT_DIR`, the agents are there instead.

**What Orc needs:** git in your project, to build and review changes. `/orc:list` and the Gemini reviewer
need [jq](https://jqlang.org): `brew install jq` on macOS, `sudo apt install jq` on Ubuntu.

**Codex and Gemini as reviewers** are optional:

- Codex: install the [Codex CLI](https://github.com/openai/codex) and run `codex login`.
- Gemini: install the Antigravity CLI (`agy`) and sign in. It uses Gemini 4 Neon; to use another model, set
  `ORC_AGY_MODEL`.

If Claude Code asks for permission every time they run, add this to `permissions.allow` in
`~/.claude/settings.json`, with the path from its question: `Bash(<path>/scripts/ext-review.sh:*)`. With the
plugin only, that path changes with every version. The comment trimmer needs `Bash(codex:*)`.

</details>

## Which command, and when

| You want to | Use |
|-------------|-----|
| Build a feature, fix a bug, choose between options, review a branch | `/orc:run <task>` |
| Build one change you can already describe, or one step of a plan | `/orc:loop <change>` |
| See what was done and what is left for you | `/orc:list` |
| Ask a quick question or change one line | No Orc. It would only be slower |

**Not sure? Use `/orc:run`.** It starts the other two when they are needed:

```
/orc:run Add discount codes to the checkout
 │
 ├─ research, then a plan             it checks with you after each
 ├─ /orc:loop for each step of it     build → run it → review → fix
 └─ /orc:list                         what was done, and your steps
```

| | `/orc:run` | `/orc:loop` | `/orc:list` |
|---|---|---|---|
| **Job** | Manage a whole task | Build one change | Hand over finished work |
| **Give it** | A goal, a bug or a question. It may be vague | One change with a clear result | Nothing |
| **It asks you** | Between research, plan and building | Only when it can't decide alone | Nothing |
| **You get** | A finished feature or fix, a recommendation, or a review | A change ready to commit, and a short report | A page with your steps: commands, what you should see, what to do if it fails |

Claude Code has its own `/loop` and `/run`, so always type the `orc:` part.

## Why use it

We want Orc to be the best skill for orchestrating development with AI agents. This is what it does
differently:

- **"Done" means it was run.** Orc tries the result the way you would. What it couldn't try, it says.
- **Two reviews of every change.** If you have a second tool (Claude Code, Codex or Gemini), Orc gets one
  review from a different model family whenever it can, because that finds different bugs.
- **No endless review.** Reviewers always find something. Orc fixes only what would really break, in at
  most two rounds. It dismisses a serious finding only after checking it in the code.
- **Few interruptions.** The loop decides small things itself and logs them. It asks only if the goal is
  unclear or has to change, a decision is hard to undo, or a serious problem is left after two rounds.
- **Small changes.** No extra layers, no "just in case" code, no needless comments.
- **Clear next steps.** When only your part is left, such as merging a PR, you get one page to work
  through: a private page on claude.ai, or a local file where that isn't possible.
- **Your rules.** It follows your repo's `AGENTS.md` or `CLAUDE.md`, and commits only if you ask.

**The price:** several agents work on one task, so it takes longer and uses more tokens than a plain prompt.

## Everything it can do

| Task | Example | What happens |
|------|---------|--------------|
| Build a feature | `/orc:run Add discount codes to the checkout` | Research, a plan you approve, then a loop for each step |
| Fix a bug | `/orc:run Exports time out for large accounts` | Finds the cause, reproduces it, then a loop |
| Make a decision | `/orc:run Keep Elasticsearch or move search to Postgres?` | A recommendation that other agents tried to break |
| Review a branch | `/orc:run Review this branch before I merge` | Two reviews, one verdict: what to fix and what can wait |
| Trim comments | `/orc:run Trim the comments on this branch` | Cuts needless comments and proves that no code changed |
| Learn from a session | `/orc:run What should we learn from this session?` | At most ten lessons from a Claude Code session. You choose which to keep |
| Check Orc itself | `/orc:run harness review` | Shows which reviews pay off. Needs about 20 loops, and plans committed in `plans/` |
| Build one change | `/orc:loop Show the discount in the order email` | Build, run, two reviews, fix, report |
| Finish up | `/orc:list` | One page: what was done, then your steps |

### The specialist agents

The commands start them for you. Codex and Gemini leave out their own reviewer, so they have eight.

| Agent | What it does | Model in Claude Code |
|-------|--------------|----------------------|
| `orc:researcher` | Answers a question about the code, with evidence | Opus |
| `orc:planner` | Writes the smallest plan that meets the goal | Opus |
| `orc:worker` | Builds one step of a plan or a list of fixes | Opus |
| `orc:reviewer` | Looks for bugs in a change, and for what to delete | Opus |
| `orc:sceptic` | Tries to break a proposal, a plan or a risky change | Opus |
| `orc:codex-reviewer` | Gets a review from Codex and checks its claims | Sonnet and Codex |
| `orc:agy-reviewer` | The same with Gemini. Also answers research questions | Sonnet and Gemini |
| `orc:codex-trimmer` | Cuts needless comments, and nothing else. Works without Codex too | Sonnet and Codex |
| `orc:session-analyzer` | Finds the lessons worth keeping in a session | Opus |

## Questions

**Claude Code can already start subagents. Why Orc?** Subagents are the workers. Orc is the way of working:
which agent gets which job, that the result has to be run, who reviews it, which findings count, and when to
stop.

**Can Claude Code and Codex review each other's code?** Yes. When you run Orc in Claude Code, Codex gives the
second review. In Codex, Claude does. Gemini can step in for either.

**Does it work with only one of these tools?** Yes. A second agent of the same model does the other review,
and the report says so.

**Does it commit or push?** Only if you ask.

## More details

<details>
<summary>What happens inside the loop, and why</summary>

1. **Agree:** the goal, what you would do to see it work, and what stays out of scope.
2. **Build** the smallest change that meets it.
3. **Run** all of it, before anyone reviews. Most of the bugs that escaped earlier loops could not be seen
   in the diff.
4. **Review** by two agents, in parallel. In Claude Code these are Claude and Codex. If there is no Codex,
   or Codex built the change itself, Gemini steps in, then a second Claude agent. Inside Codex the second
   reviewer is Claude, inside Gemini it is Codex, then Claude. The report says who reviewed. For a risky
   change, the sceptic, Codex and Gemini first try to break the plan, and the sceptic reviews the result too.
5. **Decide.** Your session checks each finding in the code. Only a realistic failure caused by the change
   has to be fixed. Fixing everything produces defensive code and tests for impossible cases.
6. **Fix,** then review just the fix. A fresh look at the whole change always finds something new, so there
   are at most two rounds. If a serious problem is still left, you decide.
7. **Report:** what works, your steps, and what was left out and why. If something couldn't be run, it says
   "built, not accepted".

The agreement and one summary line per loop go into the repo's plan file, the log into its scratch folder.
If the repo has neither, both go into a folder outside it. Decisions never go into code comments. All rules
are in [skills/loop/SKILL.md](skills/loop/SKILL.md).

</details>

<details>
<summary>What the installer puts where</summary>

- **Orc itself:** `~/.local/share/orc`, or your clone. Keep this folder: the tools read from it. An update
  replaces `~/.local/share/orc`, so make your own changes in a clone.
- **Claude Code:** the plugin `orc@claude-skills`, read live from that folder.
- **Codex, Gemini and Pi:** one shared skill, linked at `~/.agents/skills/orc`.
- **Codex:** the `orc_*` agents, linked in `~/.codex/agents`. They run with your session's sandbox;
  the reviewers are only told not to edit.
- **Gemini:** a plugin with the `orc-*` agents, copied by `agy plugin install`.
- **Pi:** the `orc:*` agents, linked in `~/.pi/agent/agents`. They need a `subagent` tool, which is linked
  from gazay-pi if you have it in `~/code/gazay-pi`. Without it, Pi does each agent's job itself.

The installer never replaces a file that isn't Orc's; it tells you if one is in the way.

</details>

<details>
<summary>Working on Orc</summary>

Clone the repo and run `./install.sh` in it. After an edit, type `/reload-plugins` in Claude Code. It runs
whatever branch is checked out. The other tools use the copies in `generated/`, which are made from `agents/`
and `skills/`: never edit them, run `./install.sh` again. To try a change first, use a git worktree and
`claude --plugin-dir <worktree>`.

| Script | What it does |
|--------|--------------|
| `snapshot.sh` | Prints a git tree id for the working tree, untracked files included, without touching the index |
| `diff-stats.sh` | Counts added production, test and comment lines, and compares them with `--estimate` |
| `ext-review.sh` | Runs Codex or agy read-only on one packet (brief plus diff or document) and checks that the answer is about that packet. Files of each run stay in `<repo>/.orc/`, which git ignores |
| `list-page.sh` | Checks the data of an `/orc:list` page with jq, names every step with a gap, and writes the page next to the data |
| `sync-mirrors.sh` | Generates the copies for Codex, agy and Pi. `install.sh` runs it |
| `test.sh` | Tests all of the above and `install.sh` with stub CLIs in a few seconds. Run it after every edit |

</details>

See the [changelog](CHANGELOG.md) for what changed and why.

## License

[MIT](LICENSE)
