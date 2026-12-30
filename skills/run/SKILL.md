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
- **You coordinate; agents do the work.** Implementation goes to `orc:worker`, unless the user asks
  you to do it inline. If the user interrupts agent spawning, switch to inline.
- **Gate the phases, not the steps.** Check with the user between research, plan and implementation,
  unless they asked for autonomy. Inside an approved phase, keep going.
- **Findings are hypotheses.** Reviewers and sceptics always find something. You verify and triage
  each finding (FIX / FOLLOW-UP / REJECT, as in `orc:loop`), and only FIX items go back to a worker.
- **Decisions go in the plan, not the code.** Rationale, accepted risks and rejected alternatives
  belong in the plan's decision log and the PR description. Workers are told not to write them as
  comments.
- **Follow the repo.** Its plan, git, command and knowledge-base rules apply to you and every agent.
  In Playbook: update `plans/<branch>/PLAN.md` first, and read `.agent/knowledge/` for the area.
  Agents' intermediate documents (research, reviews, findings) go in `plans/<branch>/tmp/`; only
  `PLAN.md` and `ATTENTION.md` are meant to be committed. You own the plan file. Before dispatching agents, take a `snapshot.sh` of the working tree (its
  tree id can restore the plan with `git restore --source=<tree> -- <path>`), and check afterwards
  that the plan's older entries survived.
- **One agent runs specs at a time.** Parallel test runs share a database and a search index, and
  they produce phantom failures. Give the other agents read-only or lint-only work.
- **No permission prompts.** Tell agents to use Read/Grep/Glob and one simple command per Bash
  call, and never to get around a hook with `bash -c` or override env vars: that triggers
  approval prompts even in bypass mode.
- **Let agents answer in free text.** Don't force sceptic or reviewer output through a JSON schema:
  it degrades their reasoning. Curate the prose yourself.
- **Settle checkable disputes by checking.** When agents contradict each other on a fact you can
  test (a spec result, generated output), run it yourself before choosing a path.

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

**Codex and agy.** Check once with `command -v codex` and `command -v agy`. Always go through the
`codex-*` and `agy-*` agents, never call `codex` or `agy` inline: their transcripts are long. If one
is unavailable, run without it and say so; never claim an independent review that didn't happen. A
finding several model families reached independently deserves more weight. When they contradict each
other on something checkable, check it yourself.

## Workflows

### Build loop: one change to commit-ready

Use the `orc:loop` skill. It runs: contract → worker → trim → reviewer + Codex → triage → fix only
blocking → verify the delta → stop, with at most two fix rounds. Every implementation step in the
workflows below runs through it.

### W1. Adversarial research: a decision with several viable options

1. `orc:researcher` passes on separate questions, in parallel when they are independent. For
   example: how it works today, the alternatives, and the operational or migration implications.
   Give one independent question to `orc:agy-reviewer` in research mode when agy is available.
2. A synthesis draft from you, with options A/B/C and one **Recommended**.
3. In parallel: `orc:sceptic` tries to break the recommendation, `orc:codex-reviewer` (Mode B)
   argues against it from the code, and `orc:agy-reviewer` challenges it when available.
4. Verify what they dispute, revise, and report where they disagreed rather than averaging them.

Output: `plans/<branch>/tmp/FINDINGS.md`. Carry the decision into `PLAN.md`.

### W2. Feature

1. `orc:researcher` maps patterns, constraints and integration points. Summarise and gate.
2. `orc:planner` writes the plan. For high-risk work, `orc:sceptic` critiques it once; triage its
   findings and update the plan. Gate.
3. Each milestone goes through `orc:loop`.
4. Update the knowledge docs the plan lists.

### W3. Bug fix

1. `orc:researcher` finds the root cause and the smallest fix, with a reproduction.
2. For a hot path, a shared interface or a danger zone, `orc:sceptic` checks the fix for regressions.
   Gate if the fix is ambiguous.
3. `orc:loop`, with acceptance being "the reproduction now passes as a regression spec".

### W6. Branch review: before merge, or when the user asks for a review

1. In parallel: `orc:reviewer` (contract taken from the plan or PR description), and
   `orc:codex-reviewer` in Mode A (`--base <base>`) unless the user says "skip codex". Add
   `orc:sceptic` and `orc:agy-reviewer` (review mode) for high-risk changes.
2. Merge the findings, tag their sources, verify the disputed ones, and triage each as FIX /
   FOLLOW-UP / REJECT with reasons.
3. Write `plans/<branch>/tmp/REVIEW.md`: the verdict, then the FIX items with `file:line` and the fix,
   then follow-ups, then rejected items one line each. Say if Codex or agy was skipped or unavailable.
4. Fix only if the user asks, through `orc:loop` with the FIX list as scope.

### W7. Comment trim: on demand, for a branch that is already written

`orc:codex-trimmer` over the branch diff (base resolved from `origin/HEAD`, then `master`/`main`).
For a large diff, run one trimmer per directory group in parallel. Report its before and after counts
and anything it reverted. `orc:loop` already trims automatically.

### Session mining

After a high-friction session, `orc:session-analyzer` proposes at most ten lessons and where each
belongs. Apply only what the user approves. Prefer editing or deleting existing rules over adding
new ones.

## Communicating

- Give options as A/B/C with one **Recommended**.
- Review verdicts are **Solid**, or **Blocking issues**: list them.
- Severities are CRITICAL / MODERATE / MINOR.
- For a shared interface, include a caller table: call path, new parameter passed, behaviour change.
- Keep the user posted with short status lines. Findings go in files; the chat gets the summary.
