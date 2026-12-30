---
name: loop
description: Build loop for one change — implement, trim, review with two or three model families, triage, fix only what blocks, stop. Use when the user asks to implement something "with the loop", "review/sceptic until solid", or to take an approved plan or milestone to commit-ready.
argument-hint: <task, plan path, or milestone>
---

# Orc build loop

Take one change from scope to commit-ready with as few rounds as possible. You are the orchestrator:
agents implement and review; you hold the contract, triage findings, and decide when to stop.

**Task:** $ARGUMENTS

The loop exists to catch real defects, not to make every reviewer silent. Reviewers asked to find
problems always find some, and fixing all of them produces defensive code, extra layers, tests for
impossible cases and long comments. So reviewers report everything, **you** decide what is worth
fixing, and the loop stops when nothing blocking is left — not when nobody has anything to say.

## Rules that hold for the whole loop

- **One contract.** Every agent gets the same contract (below). Nothing outside it gets fixed in
  this loop.
- **Only BLOCKING findings start a fix round.** Cheap simplifications and MINORs can join a round
  that is already happening; they never start or extend one. Everything else is a follow-up or
  rejected, with a one-line reason.
- **At most two fix rounds.** After the second, a person decides.
- **Decisions live in the loop log and the plan, never in code.** Every triage decision goes into
  the loop log (see step 3); the ones that still matter afterwards go into the plan's Decisions.
  Workers are told not to write them as comments.
- **Re-review only the delta.** Fix rounds are reviewed against the fixes, not the whole diff again.
- **Report, don't fix, problems that already existed.** They become follow-ups. The exception is a
  security or data-loss bug: tell the user right away and propose its own branch or PR.
- **Repo rules win.** Follow the repo's plan, git and command rules. Use read-only git freely
  (status, diff, log, the snapshot script). Commit only if the user asked for it in this request.

Helper scripts (run with Bash):

- `${CLAUDE_PLUGIN_ROOT}/scripts/snapshot.sh` prints a tree id for the current working tree,
  untracked files included, without touching the index or files.
- `${CLAUDE_PLUGIN_ROOT}/scripts/diff-stats.sh [--from <tree>] [--to <tree>] [--base <ref>]` prints
  added production, test and comment lines and the longest added comment blocks. With no arguments
  it covers the branch plus uncommitted work.

## Step 0 — Contract

Write the contract into the plan. In Playbook that is `plans/<branch>/PLAN.md` under
`## Loop contract`, the Tier 1 template in `.agent/PLANS.md`. Create the plan first if the repo
requires one. Keep it short:

- **Goal:** one or two sentences.
- **Acceptance:** observable checks that prove it works (specs, a request and its response, a UI
  behaviour).
- **Out of scope:** what this loop will not touch.
- **Size estimate:** rough production and test lines.
- **Risk:** low (local change), or high (danger zone, migration, auth or permissions, shared
  interface, concurrency).

Take these from the plan or milestone when one exists. Ask the user only if the goal or acceptance
is genuinely unclear; one question, with options.

Then run `snapshot.sh` and note the tree id it prints as **BASE**, the state before this loop.
Shell variables don't survive between Bash calls, so keep every snapshot id in your own notes and
in the decision log. Check once whether Codex and agy are available (`command -v codex`,
`command -v agy`).

**High risk only:** before implementing, send the approach to `orc:sceptic` (and to
`orc:codex-reviewer` in Mode B and `orc:agy-reviewer` in challenge mode, in parallel, when
available). Triage their findings the same way as in step 3, and update the contract with what you
accept. Skip this for low-risk work.

## Step 1 — Implement

Spawn `orc:worker` with the contract, the milestone or task, and the relevant plan section. Tell it
that reasoning goes in its report, not in code comments. When it returns, record what its report says
under "Decisions and risks" in the decision log.

Snapshot again (**R1**) and run `diff-stats.sh --from <BASE> --to <R1>`.

## Step 2 — Trim, then review

**Trim.** If the change added comment blocks of three or more lines, or production comment lines
are above about 10%, spawn `orc:codex-trimmer` with the range `<BASE>` to the working tree, so it
only touches comments this loop added and reviewers see the code as it will ship. Skip it for tiny diffs. Take a fresh snapshot after trimming.

**Review.** Spawn in parallel:

- `orc:reviewer`, with the contract, the scope (`git diff <BASE> <latest snapshot>`), and the
  decision log.
- `orc:codex-reviewer` in Mode B with the same three inputs, when Codex is available. A different
  model family is the point. If Codex wrote the change, use `orc:reviewer` alone with the
  `orc:sceptic` in its place.
- `orc:agy-reviewer` in review mode with the same three inputs, when agy is available: a third
  family (Gemini). Use it for high-risk changes, and whenever Codex is unavailable or wrote the
  change. For low-risk work it is optional.

Add `orc:sceptic` on the code only when the contract says high risk.

## Step 3 — Triage

Do this yourself, from the code, not from the reviewers' labels. Merge duplicates and tag sources
(`[reviewer]`, `[codex]`, `[agy]`, or several). For every finding decide exactly one:

- **FIX (blocking):** this change causes a correctness, security, data-integrity or acceptance
  failure in a realistic case, and you can state the failure scenario. Re-grade the severity
  yourself; reviewers sometimes label a real regression MINOR and a hypothetical one CRITICAL.
  When reviewers disagree on something you can check, read the code or run the spec and decide.
- **RIDE-ALONG:** a "Simplify" item that makes the change smaller without changing behaviour, or a
  cheap MINOR. It goes into the next fix round if one is happening anyway. If not, apply it in step 5
  when it is trivial; otherwise drop it.
- **FOLLOW-UP:** real, but it already existed, sits outside the contract, or costs much more than
  its risk. File it with the repo's follow-up procedure (in Playbook, the `followup` skill: a Linear
  issue or a separate branch). If none exists, list it in the plan under `## Follow-ups`.
- **REJECT:** no concrete failure, an unreachable state, a style preference, a defensive guard or test
  for a case that can't happen, or a duplicate of a decided item.

Rules of thumb:

- A fix that would grow the change by more than about a third, or add a new abstraction, for an
  unlikely failure is a FOLLOW-UP, or a question for the user.
- MINOR findings are RIDE-ALONG, FOLLOW-UP or REJECT, never FIX.
- A pre-existing security or data-loss problem: stop and tell the user now, with a proposed
  follow-up branch. Don't fix it inside this loop.

Record the triage as a table (round | finding | source | decision | reason) in the loop log: the
repo's scratch location for intermediate documents, in Playbook `plans/<branch>/tmp/LOOP_LOG.md`.
This is the decision log you pass to reviewers. Copy into the plan's Decisions only what still
matters after the loop: accepted risks, consequential rejections, and follow-ups with their links.
Ask the user only when a finding would change the contract, or when you can't verify a disputed
BLOCKING finding.

## Step 4 — Fix, verify, stop

If nothing is FIX, go to step 5.

Otherwise spawn `orc:worker` with the FIX items (each with its failure scenario and the smallest
fix) plus any RIDE-ALONG items, the contract, and these instructions: no new abstractions, no extra guards beyond the finding,
a regression test only for real bugs, and no comments that explain the fix. Snapshot again (**Rn**)
and run `diff-stats.sh --from <previous snapshot> --to <Rn>`.

Verify with one `orc:reviewer` pass scoped to that delta: did each FIX resolve its finding, and did
the delta break anything? Give it the decision log and tell it not to review untouched code. Triage
its findings as in step 3. A new BLOCKING finding in the delta allows the next fix round, up to two
in total.

**Stop** when triage leaves no FIX items. After the second fix round, stop even if a FIX remains and
ask the user, showing what is still blocking and the size growth since round 1:

- A: one more fix round on the listed items.
- B: ship as is, with the remaining items filed as follow-ups.
- C: rethink the approach, because two rounds didn't converge.

Also pause and ask if the change has grown past about 1.5 times the size estimate.

## Step 5 — Finish

1. Apply trivial RIDE-ALONG items left over, if any, through one short `orc:worker` call. If fix
   rounds added comment lines, run `orc:codex-trimmer` once more with the range from the last
   pre-fix snapshot to the working tree.
2. Make sure the acceptance checks, specs and linters have run, in the main checkout when the worker
   was in a worktree.
3. Run `diff-stats.sh` for the whole change.
4. Update the plan, replacing stale text rather than appending: progress, the decisions that still
   matter, follow-ups filed, and the final size against the
   estimate.
5. Draft the commit message or PR description. The *why* — the decisions, accepted risks and
   follow-ups — goes there and in the plan, not in code comments. Commit only if the user asked.

Report to the user:

- **Result:** what now works, and the acceptance evidence.
- **Size:** production, test and comment lines, against the estimate.
- **Rounds:** how many, and what each fixed.
- **Not fixed:** follow-ups filed and findings rejected, one line each.
- **Next:** commit, PR, or the open decision.
