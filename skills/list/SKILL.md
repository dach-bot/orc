---
name: list
description: Closing page for finished work — an artifact with what was done (short, the full version behind a click) and a checklist of the steps only the user can do, each with commands, the expected result and what to do if it fails. Use when work is finished, nothing is left to decide and the user still has steps to do (merge a PR, run a smoke test, run console code), or when the user asks for their list.
argument-hint: <what to cover; empty means the work just finished here>
---

# Orc list

Close finished work with one page: what was done, and what the user does next. They work through it
alone, tick off steps, and bring the output of anything that goes wrong back to this conversation.

**Cover:** $ARGUMENTS (if empty, the work just finished in this conversation)

## When to make it

Without being asked, right before your final report, when all three hold:

1. **The work is finished.** Every milestone is through, and no acceptance item failed. Items that only
   the user can run don't count against this: they are steps, and `result` says what they haven't
   confirmed yet.
2. **Nothing is left to decide or approve.** No open question, no FIX left, and nothing you would do
   yourself if the user said yes. If you would end with "shall I commit?", ask that instead. The list
   comes after the answer.
3. **At least one step is left that only the user can do:** merge a PR, a smoke test on their device or
   in production, console code, a login, a setting.

Otherwise a normal report is enough. If another agent runs you, return the steps to it: only the agent
that talks to the user makes the page. If the user asks for the list, make it anyway and say in `result`
what is still open; with no step left, just tell them so.

**One page per piece of work.** If this work already has one, never make a second: update it as described
under "When the user comes back", or give its link again if nothing changed.

## 1. Collect the steps

Start from the contract, the loop log, the plan, the commits and this conversation. Then look at how
things are now (`git status`, `gh pr view`, the running service). Drop steps that are already done, and
do yourself whatever you can and may.

- **One step per result the user can check,** in the order they have to happen.
- **Commands** are complete and ready to paste, starting with the `cd` or the machine, account or
  console they belong in. Check that every path, branch, PR number and flag exists, and run what is
  harmless. Explain a value you can't know (`<order id>`) in `do`.
- **Expected** is what they will literally see: an output line, a page, a status. Not "it works".
- **Failure branches** are the likely ones for this step: how it looks, then what to do, with a command
  if there is one. Use the errors you met in this work, conflicts, missing access, a red check, a
  rollback. The page adds the last branch itself: copy a report and bring it back here.
- **Careful** is for anything that changes production data or can't be undone: what it changes, how to
  look first, how to undo it.
- **No secrets.** No passwords, tokens or customer data. Say where the user finds them.

## 2. Write the data

Write `list.json` to a folder that survives a restart: the repo's scratch location (in Playbook
`plans/<branch>/tmp/`) if it has one, otherwise `~/.orc/<id>/`. Text may use `code`, **bold**,
[links](https://example.com) and lines starting with "- ", but no code fences: give each output line its
own `code`. Titles are plain text.

```json
{
  "id": "checkout-discounts-2026-12-30",
  "title": "Checkout discounts",
  "result": "Discount codes work in the checkout. Everything is in PR #12, waiting for you to merge it.",
  "summary": [
    {"title": "What was done", "short": ["One or two lines."], "long": ["Each change, how it was tested, what isn't covered."]},
    {"title": "Architecture", "flow": ["Checkout form", "`DiscountCode`", "Order total"], "short": ["..."], "long": ["The parts, the files they live in, how they talk to each other."]},
    {"title": "Decisions", "short": ["The two or three that matter."], "long": ["Each decision, why, and what it rules out."]}
  ],
  "conversation": "cd /path/to/repo && claude --resume ${CLAUDE_SESSION_ID}",
  "steps": [
    {
      "id": "merge-pr",
      "title": "Merge PR #12",
      "where": "GitHub, with your own account",
      "do": "Open [PR #12](https://github.com/acme/shop/pull/12) and merge it.",
      "run": "gh pr merge 12 --merge",
      "expect": "The PR shows **Merged**, and the deploy to staging starts within a minute.",
      "fail": [
        {"if": "GitHub says the branch has conflicts", "then": "Don't resolve them there. Bring it back here."},
        {"if": "The `tests` check is red", "then": "Rerun it once. If it's red again, copy the first error.", "run": "gh run rerun --failed"}
      ]
    }
  ]
}
```

- Leave out **Architecture** only when the work didn't change how the parts fit together.
- `short` is for someone who reads nothing else: plain words, no file names. `long` is for someone who
  has to change this in half a year.
- A step needs `do`, `run` or both. `careful` and `flow` are optional.
- `conversation` is the command that reopens this conversation. Outside Claude Code, use that tool's own
  command, or the conversation's name.

## 3. Make and publish the page

    ${CLAUDE_PLUGIN_ROOT}/scripts/list-page.sh <list.json>

It checks the data and writes `list.html` next to it. Fix what it reports; don't edit or restyle the
page. Publish `list.html` as it is, as a new private artifact, with this session's artifact tool (search
for "artifact" if you see none), the title from the data and the icon "checklist". If there is no such
tool, give the user the path of `list.html` and say why.

Log the link and the path of `list.json`. In your report the link, the number of steps and the first step
take the place of the user's steps: don't repeat the checklist. The rest of the report stays as it is.

## When the user comes back

They paste what a step printed. Solve it first. Then update the same page: change `list.json`, run the
script, and publish it as a new version of the same artifact. If `list.json` is gone, take it from the
page itself, from `<script id="data">`.

Keep `id` and the step ids, or their ticks are lost. Only a step that has to be done again gets a new id,
so that its tick goes away. Set `"done": true` on steps you have confirmed yourself. Tell them what
changed and which step is next.
