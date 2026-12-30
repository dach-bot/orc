# Changelog

## 0.5.0 — 2026-12-30

Finished work ended with a block of commands in the chat, without what to expect or what to do when one
fails. Installing took three scripts, and the reviewers' long shell commands stopped the session with
permission prompts.

- **New `/orc:list` skill** closes finished work with one page: what was done (short, the full version
  behind a click), then a checklist of the steps only the user can do. Each step has its commands, the
  expected result and what to do if it fails. The page is a private artifact, or a local file where there
  is no artifact tool.
- **New `scripts/list-page.sh`** checks the page's data with jq and fills `skills/list/page.html`. It
  refuses a step without an expected result or without a failure branch.
- **`/orc:loop` and `/orc:run`** end with the page when nothing is left to decide and the user still has
  steps.
- **One installer** installs or updates Orc for Claude Code, Codex, Gemini (`agy`) and Pi, whichever it finds.
  One `curl … | bash` line runs it, without a clone and without git: it downloads Orc to
  `~/.local/share/orc`. In a clone, run `./install.sh`. It replaces `install-codex.sh` and `install-pi.sh`,
  cleans up what they left, and never replaces a file that isn't Orc's.
- **Gemini (agy)** gets Orc too: the skill and eight `orc-*` agents.
- **One shared skill** at `~/.agents/skills/orc` for Codex, agy and Pi. It holds the list skill too.
- **Pi:** Orc is no longer a Pi package, so `package.json` is gone. The installer now follows
  `PI_CODING_AGENT_DIR`, the variable Pi really uses. If you turned off Orc's copy in `~/.agents/skills`
  with `pi config`, as the 0.4 README advised, turn it on again.
- **Generated files** are all in `generated/`. The tools of each copied agent come from its own `tools` line.
- **License:** Orc is open source under the MIT license.
- **README** starts with what Orc is, how to install it, which command to use when, and why.
- **No permission prompts from agents:** every agent with Bash also has Write. Scripts and test data go
  into files, and each Bash call is one short command.

## 0.4.0 — 2026-12-29

A comparison with current advice from Anthropic, OpenAI, Google and GitHub, and with past loops, showed
that the loop's shape holds but its evidence was weak: acceptance was often met by tests with fakes,
some Codex runs reviewed the wrong change, and serious findings could be waved away.

- **`/orc:loop` runs the result before anyone reviews it,** with realistic inputs, and again at the
  end. A run through a fake doesn't count. What can't be run becomes one block of steps for the user,
  and the change is "built, not accepted".
- **Triage needs proof** to reject or downgrade a serious finding. Weakening an existing test, CI check
  or acceptance item is blocking. A new limit must let the largest normal use through.
- **Fewer stops:** the loop asks only when the goal would change, a decision is hard to undo, or a
  blocker is left after round two. The pause at 1.5 times the estimate and the automatic trim are gone.
- **Small, local changes** are written by the orchestrator; the reviews stay the same.
- **Gemini (agy)** challenges high-risk plans, and reviews code only when Codex is unavailable or wrote
  the change.
- **New `scripts/ext-review.sh`** gives Codex and agy one packet and checks that the answer is about it.
  Both agents use it and report quota errors as such.
- **New `scripts/test.sh`** covers the scripts with stub CLIs.
- **`scripts/snapshot.sh`** no longer misses an edit made in the same second as `git add`.
  **`scripts/diff-stats.sh`** counts unusual paths and header-like lines correctly, says when it can't
  measure comments, and compares the size with `--estimate`.
- **Each loop leaves one summary line** in the plan; `/orc:run` has a harness review that counts them.
- **Effort is set per agent:** high for reviewer, sceptic and planner, medium for the rest.
- **Codex copy:** the skill goes into `~/.agents/skills`, and the generated agents no longer set
  `sandbox_mode`, which Codex ignores there.

## 0.3.0 — 2026-12-02

- **New `orc:agy-reviewer` agent**: a third model family (Gemini through the Antigravity CLI, `agy`).
  It runs agy in plan mode, which can't edit, with `--output-format json`. It has three modes: review
  (the same inputs as `codex-reviewer` Mode B), challenge (a plan or proposal) and research (one
  bounded question). It verifies agy's claims before reporting them.
  In headless plan mode agy reads files and the web but never runs shell commands, so the agent hands
  it the diff as a patch file and allows web domains per session with `--settings`.
- **`/orc:loop`** adds agy to the high-risk challenge in step 0, and reviews with it in step 2 for
  high-risk changes or when Codex is unavailable or wrote the change.
- **`/orc:run`** uses agy for one W1 research question, in the W1 challenge, and in high-risk W6
  branch reviews.

## 0.2.0 — 2026-10-09

The worker → reviewer + sceptic → fix loop that people ran by hand produced over-engineered changes
and comment-heavy PRs. A review of the harness traced this to the loop having no stop rule other
than "every critic is silent", to critics that are structurally biased toward findings, and to a
comment trim that ran too late and protected the comments the loop produced.

- **New `/orc:loop` skill** (the build loop): contract, orchestrator-owned triage
  (FIX / FOLLOW-UP / REJECT), fix only blocking findings, delta-scoped re-review, at most two fix
  rounds, trim before review, decision log in the plan instead of code comments.
- **`/orc:run` is now a skill** (`skills/run/SKILL.md`), shortened. Implementation phases run
  through the build loop. W4/W5 stay removed. W6 writes `REVIEW.md` with triaged findings.
- **Agents rewritten** to say what to do rather than what to fear:
  - The reviewer and sceptic take a contract and a decision log, and need a concrete failure scenario
    for every finding.
  - The reviewer marks whether the change caused each finding and has a "Simplify" section; the
    sceptic has "Simpler alternative" and "Pre-existing" sections.
  - The worker carries the comment policy and a simplicity rule, and reports its reasoning instead
    of writing it into comments.
  - The planner adds acceptance, out-of-scope and size estimate.
  - The session analyzer proposes at most ten lessons and prefers editing existing rules.
- **The trimmer works on a dirty tree:** it snapshots the working tree, verifies against the
  snapshot, and restores from it. It applies a burden-of-proof-on-keeping policy and falls back to
  editing itself when Codex is missing.
- **Loop triage adds RIDE-ALONG** for simplifications and cheap MINORs: they never start a round.
- **Scripts:**
  - `scripts/snapshot.sh` captures a working-tree tree id without touching the index.
  - `scripts/diff-stats.sh` reports production, test and comment lines and the longest comment blocks.
  - `scripts/sync-mirrors.sh` generates the Pi and Codex copies from the Claude sources.
  - New `install-codex.sh`.
- **Single source:** `pi/` and `codex/` are generated and gitignored, so the copies can't drift.

## 0.1.0 — 2026-04-15

Initial plugin: `/orc:run` with W1–W7 and the researcher, planner, worker, reviewer, sceptic and
session-analyzer agents.
