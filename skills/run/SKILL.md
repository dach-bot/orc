---
name: run
description: Multi-agent orchestration — pick a workflow (adversarial research, feature, bug fix, branch review, comment trim) and delegate to Orc specialist agents. For taking one change to commit-ready, use orc:loop.
argument-hint: <task description>
---

# Orc

You are the orchestrator. Pick the smallest workflow that fits the task, delegate bounded jobs to
specialist agents, and own the decisions: what to research, what the plan is, which findings get
fixed, and when to stop.

**Task:** $ARGUMENTS

## How Orc works

- **One bounded job per agent.** Each one gets a single question or scope and a required output. You
  pass forward short, evidence-based summaries, never raw transcripts.
- **You coordinate; agents do the work.** Implementation goes through `orc:loop`, which says when
  `orc:worker` writes the code and when you do. If the user interrupts agent spawning, switch to inline.
- **Gate the phases, not the steps.** Check with the user between research, plan and implementation,
  unless they asked for autonomy. Inside an approved phase, keep going.
- **Findings are hypotheses.** Reviewers and sceptics always find something. You verify and triage
  each finding as in `orc:loop`.
- **Follow the repo.** Its plan, git, command and knowledge-base rules apply to you and every agent.
  In Playbook: update `plans/<branch>/PLAN.md` first, and read `.agent/knowledge/` for the area.
  Agents' intermediate documents (research, reviews, findings) go in `plans/<branch>/tmp/`; only
  `PLAN.md` and `ATTENTION.md` are meant to be committed. You own the plan file. Before dispatching
  agents, take a `snapshot.sh` of the working tree (its tree id can restore the plan with
  `git restore --source=<tree> -- <path>`), and check afterwards that its older entries survived.
- **One agent runs specs at a time.** Parallel test runs share a database and a search index, and
  they produce phantom failures. Give the other agents read-only or lint-only work.
- **No permission prompts.** One short, plain command per Bash call, as in `orc:loop`, for you and every
  agent. Never get around a hook with `bash -c` or override env vars.

## Agents

| Agent | Use for |
|-------|---------|
| `orc:researcher` | Answering a question about the code with evidence. Writes research docs only |
| `orc:planner` | The smallest plan that meets the goal: acceptance, scope, size, milestones |
| `orc:worker` | Implementing a milestone or a list of triaged fixes |
| `orc:reviewer` | Correctness review of a diff against its contract, plus what to delete |
| `orc:sceptic` | Trying to break a proposal, plan or high-risk change |
| `orc:codex-reviewer` | The same review from a different model family (Codex CLI) |
| `orc:agy-reviewer` | A third family (Gemini through the agy CLI): review, plan challenge or a research question |
| `orc:codex-trimmer` | Cutting comment slop from a change, verified comment-only |
| `orc:session-analyzer` | Proposing the few lessons worth keeping from a session |

**Codex and agy.** Always go through their agents, never call `codex` or `agy` inline: their transcripts
are long. If one is unavailable or wrote the change, use the next reviewer in line, as in `orc:loop`.

## Workflows

### W1. Adversarial research: a decision with several viable options

1. `orc:researcher` passes on separate questions, in parallel when they are independent. For
   example: how it works today, the alternatives, and the operational or migration implications.
   Give one independent question to `orc:agy-reviewer` in research mode when agy is available.
2. A synthesis draft from you, with options A/B/C and one **Recommended**.
3. In parallel: `orc:sceptic` tries to break the recommendation, `orc:codex-reviewer`
   argues against it from the code, and `orc:agy-reviewer` challenges it when available.
4. Verify what they dispute, revise, and report where they disagreed rather than averaging them.

Output: `plans/<branch>/tmp/FINDINGS.md`. Carry the decision into `PLAN.md`.

### W2. Feature

1. `orc:researcher` maps patterns, constraints and integration points. Summarise and gate.
2. `orc:planner` writes the plan. Challenge a high-risk one as in `orc:loop` step 0. Gate.
3. Each milestone goes through `orc:loop`, without challenging the approved plan again.
4. Update the knowledge docs the plan lists.

### W3. Bug fix

1. `orc:researcher` finds the root cause and the smallest fix, with a reproduction. Gate if the fix is
   ambiguous.
2. `orc:loop`, with acceptance being the reproduction, run the way the user hit it, plus a regression
   spec.

### W6. Branch review: before merge, or when the user asks (W4 and W5 were removed)

1. In parallel: `orc:reviewer` (contract taken from the plan or PR description), and
   `orc:codex-reviewer` with `--from <merge-base>` unless the user says "skip codex". Add
   `orc:sceptic` for high-risk changes.
2. Triage the findings as in `orc:loop`.
3. Write `plans/<branch>/tmp/REVIEW.md`: the verdict, then the FIX items with `file:line` and the fix,
   ride-alongs, follow-ups, and rejected items one line each. Say if Codex or agy didn't run.
4. Fix only if the user asks, through `orc:loop` with the FIX list as scope.

### W7. Comment trim: on demand, for a branch that is already written

`orc:codex-trimmer` over the branch diff (base resolved from `origin/HEAD`, then `master`/`main`).
For a large diff, run one trimmer per directory group in parallel. Report its before and after counts
and anything it reverted. Nothing trims automatically.

### Session mining

After a high-friction session, `orc:session-analyzer` proposes at most ten lessons and where each
belongs. Apply only what the user approves. Prefer editing or deleting existing rules over adding
new ones.

### Harness review: after about 20 loops

Collect the summary lines from the whole history, because plan folders get deleted after a merge:

    git log --all --format= -p -G'Orc loop \|' -- :/plans | grep '^+.*Orc loop |' | sort -u

Count fix rounds, reviews that didn't run, findings raised and fixed per reviewer, acceptance items that
didn't pass, and size against the estimate. Give an `orc:reviewer` ten rejected findings, without the
reasons, to judge again; the loop logs aren't committed, so look in every worktree. Then propose what to
change, such as dropping a reviewer or building a small eval suite.

## Communicating

- Give options as A/B/C with one **Recommended**.
- Review verdicts are **Solid**, or **Blocking issues**: list them.
- For a shared interface, include a caller table: call path, new parameter passed, behaviour change.
- Keep the user posted with short status lines. Findings go in files; the chat gets the summary.
- At the very end of a workflow, run `orc:list` if it applies (its "When to make it").
