---
name: loop
description: Build loop for one change — implement, run it for real, review with two model families, triage, fix only what blocks, stop. Use when the user asks to implement something "with the loop", "review/sceptic until solid", or to take an approved plan or milestone to commit-ready.
argument-hint: <task, plan path or milestone>
---

# Orc build loop

Take one change from scope to commit-ready with as few rounds as possible. You are the orchestrator:
you hold the contract, run the result, triage findings, and decide when to stop.

**Task:** $ARGUMENTS

Reviewers asked to find problems always find some, and fixing all of them produces defensive code,
extra layers and tests for impossible cases. So reviewers report everything, **you** decide what is
worth fixing, and the loop stops when nothing blocking is left, not when nobody has anything to say.

## Rules that hold for the whole loop

- **One contract.** Every agent gets the same one. Nothing outside it gets fixed in this loop.
- **Only a FIX starts a fix round, and there are at most two.**
- **Keep going.** After step 0, stop for the user only when the goal, acceptance or scope would have to
  change, for an architecture, security or data-loss decision that is hard to undo, or when a FIX is
  left after round two. Decide everything else yourself, log it, and continue. If you can't ask (the
  user said not to stop, nobody is there, or another agent runs you), finish step 6 without committing
  and put the open decision first in the report.
- **No unreviewed code.** Any code edit after the last review gets a delta check (step 5).
- **Decisions live in the loop log and the plan, never in code.** Tell workers so.
- **Never make the user wait at a permission prompt.** One short, plain command per Bash call, yours
  included. Scripts, test data and long prompts go into files with the Write tool and are run by name:
  no heredocs or inline programs. Claude Code asks about a command it can't read, even in bypass mode.
- **Problems that already existed** become follow-ups, not fixes. Tell the user about a security or
  data-loss bug right away, and propose its own branch.
- **Repo rules win:** its plan, git and command rules. Read-only git and the scripts below are always
  fine. Commit only if the user asked for it.

Scripts (run with Bash):

- `${CLAUDE_PLUGIN_ROOT}/scripts/snapshot.sh` prints a tree id for the working tree, untracked files
  included, without touching the index or files. Shell variables don't survive between Bash calls, so
  write every id into the loop log.
- `${CLAUDE_PLUGIN_ROOT}/scripts/diff-stats.sh [--from <tree>] [--to <tree>] [--estimate <lines>]`
  prints added production, test and comment lines, and the ratio to the estimate.

## Step 0: Contract

Write it into the repo's plan file (in Playbook `plans/<branch>/PLAN.md` under `## Loop contract`,
the Tier 1 template in `.agent/PLANS.md`), and create that file if the repo requires one. The loop log
goes to the repo's scratch location (in Playbook `plans/<branch>/tmp/LOOP_LOG.md`). Without such
conventions, keep both in a scratch directory outside the repo. If a file already holds an earlier
loop, start a new heading; only that section counts.

Take the contract from the plan or milestone when one exists. Ask only if the goal or acceptance is
unclear: one question, with options.

- **Goal:** one or two sentences.
- **Acceptance:** what a user would do to see it work. Each item names the command or steps, realistic
  inputs, and the expected result. Add a second start or a restart when the change touches startup or
  stored state. If an item needs something you can't reach or shouldn't touch (sudo, production, someone
  else's account), say so here, and add an automated check for it if one is possible.
- **Limits:** for every new cap, timeout, gate or refusal: the largest normal use, which must pass, and
  what the user sees when the limit is hit.
- **Out of scope:** what this loop will not touch.
- **Size estimate:** production plus test lines, one number.
- **Risk:** high for a danger zone, hot path, migration, auth or permissions, shared interface or
  concurrency; otherwise low.

Run `snapshot.sh` and log the id as **BASE**. If the change already exists, BASE is the state before it:
the id of `HEAD` for uncommitted work, the merge-base with the main branch for a whole branch.

**High risk only:** before implementing, send the approach to `orc:sceptic`, `orc:codex-reviewer` and
`orc:agy-reviewer` in parallel. Triage their findings as in step 4 and update the contract.

## Step 1: Implement

Spawn `orc:worker` with the contract and the relevant plan section, and log its "Decisions and risks".
The exception is a small, local change (up to about 50 production lines, one area, low risk): write it
yourself, by the rules in `${CLAUDE_PLUGIN_ROOT}/agents/worker.md`.

## Step 2: Run it

Run every acceptance item yourself before anyone reviews, the way the user would, in the closest real
environment: a scratch instance, a browser, the CLI. Log the command and a line of its real output.
Passing tests don't replace this, and a run through a fake or a stub counts as not run.

- A failing item is a FIX. Fix it now and rerun it; this isn't a round. If it won't pass after two
  tries, rethink the approach.
- A failure already existed only if the change wasn't meant to alter that behaviour and BASE fails the
  same way. `git archive <BASE> | tar -x -C <scratch dir>` gives you a copy to check. Rerun a flaky test
  on both before you blame the change.
- If you can't or shouldn't run an item, log why, add it to the user's steps, and continue.

An item that wasn't run or didn't pass makes the change "built, not accepted", never "done".

## Step 3: Review

Snapshot, then spawn in parallel, each with the repo path, the contract, the two tree ids (BASE and the
latest snapshot), the decision log and the acceptance results:

- `orc:reviewer`;
- `orc:codex-reviewer`, because a different model family finds different bugs. If Codex wrote the change,
  or its status is anything but `OK`, spawn the next in line right away: `orc:agy-reviewer`, then
  `orc:sceptic`;
- `orc:sceptic` as well, when the risk is high.

A reviewer that says it is still waiting for its CLI hasn't reported yet: triage after its next notice.
Log a `QUOTA` status, and leave that CLI alone until the quota resets, or for the rest of the day if the
message doesn't say.

## Step 4: Triage

Do this yourself, from the code, not from the reviewers' labels. Merge duplicates and tag sources. For
every finding decide exactly one:

- **FIX (blocking):** this change causes a correctness, security, data or acceptance failure in a
  realistic case, and you can state the scenario. Weakening, skipping or deleting a test, CI check or
  acceptance item that existed on BASE is a FIX, unless the contract asks for it or changes the
  behaviour it checks.
- **RIDE-ALONG:** something that makes the change smaller without changing behaviour, or a cheap MINOR.
  It joins a fix round that is happening anyway, or step 6 when trivial. Otherwise drop it.
- **FOLLOW-UP:** real, but it already existed, is outside the contract, or costs much more than its
  risk. File it the repo's way, or list it in the plan under `## Follow-ups`.
- **REJECT:** no concrete failure, an unreachable state, a style preference, or already decided.

How to decide:

- Grade severity yourself. MINOR is never a FIX. When reviewers disagree on something you can check,
  check it.
- Rejecting a finding that a reviewer graded CRITICAL or MODERATE, or lowering it to MINOR, takes proof:
  the `file:line` that disproves it, or a check you ran that shows it doesn't happen. "Unlikely" and
  "that's normal" aren't proof. If you can neither confirm nor disprove it, fix it when the fix is
  small; otherwise make it a FOLLOW-UP and list it as disputed.
- A FIX that adds a limit needs a line under **Limits**. If normal use can hit it, raise it or fix the
  problem another way.
- If a finding holds until the user does something (a login, a setting, a migration), add that to the
  user's steps. Don't reject it.
- Fix every instance of the defect in this change, not only the reported line.
- A fix that grows the change by more than about a third, or adds an abstraction, for an unlikely
  failure is a FOLLOW-UP.

Log it as a table: round | finding | source | reviewer's grade | decision | reason. Together with the
decisions above it is the decision log reviewers get.

## Step 5: Fix and verify

If nothing is FIX, go to step 6. Otherwise:

1. Send the FIX items (each with its scenario and the smallest fix) and the RIDE-ALONG items to
   `orc:worker`, or fix a small change yourself.
2. Snapshot, then rerun the acceptance items the fix touches. Triage a failure in item 4.
3. **Delta check:** one `orc:reviewer` with the same inputs, but the previous and the new snapshot as
   scope. Did each fix resolve its finding, and did the delta break anything? It leaves untouched code
   alone, except for a security or data-loss bug.
4. Triage. A new FIX starts the second round. If a defect comes back after its fix, rethink the approach
   instead of patching it again.

If a FIX is left after round two, ask the user, showing what still blocks: **A** one more round on the
listed items, **B** ship with them filed as follow-ups, **C** rethink the approach.

## Step 6: Finish

1. Apply the trivial RIDE-ALONG items that are left, once, and run the delta check on them. Undo one
   that causes a FIX.
2. Run every acceptance item once more, plus the full test suite and linters, in a checkout that holds
   the change. A failure goes back to step 4.
3. Run `diff-stats.sh --from <BASE> --estimate <lines>`. Above 1.5 times the estimate, log one line
   saying why.
4. Update the plan, replacing stale text: progress, the decisions that still matter, and follow-ups. Add
   one line per loop in exactly this form: per reviewer, its rows in the triage table over all rounds/those
   decided FIX (a shared row counts for each); items passed/all items; lines/estimate.
   `Orc loop | 2026-12-29 add-discount | fix rounds 1 | reviewer OK 7/1, codex QUOTA, agy OK 3/1 | accepted 5/6 local CLI | size 71/90`
5. Draft the commit message or PR description, with the *why*: decisions, accepted risks, follow-ups.

Report to the user:

- **Result:** what now works, with what you ran and saw, or "built, not accepted" and why.
- **Your steps:** everything only the user can do, once, in one block they can paste.
  If this was the last piece of the work and `orc:list` applies (its "When to make it"), run it first and
  give the link here instead.
- **Size and rounds:** lines against the estimate, how many rounds, and what each fixed.
- **Not fixed:** follow-ups, disputed and rejected findings, one line each, and which reviews didn't run.
- **Next:** commit or PR. Once the user's answer is carried out, check again whether `orc:list` applies.
