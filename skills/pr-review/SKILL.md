---
name: pr-review
description: "Review a PR or a branch diff the way the team's best reviewer does: check what the deployed branch actually did, shrink the diff, check what consumes its logs, metrics and docs, and leave line-anchored suggestions that were applied and tested first. Use for 'revisa el PR', 'haz un review', 'review this PR', 'code review', 'review before the PR', a self-review of your own branch before push, or reviewing a teammate's PR. Runs /code-review for the correctness sweep and adds the passes it misses."
---

# PR Review

`/code-review` finds bugs in the lines it reads. A good review also asks what the branch did once
deployed, whether the diff needs to be this long, and whether whatever reads its output can read
it. This skill adds those passes and decides how findings are delivered.

## Spec and scope

- The story or bug is the spec (global rule "Reviews judge the diff against the story"). Read
  the parent (ACs, Actual/Expected Behavior, Steps to Reproduce, Out of Scope, comment decisions)
  and each sub-task's ACs and Technical details before the diff.
- **Never invent a requirement.** A finding must trace to a written requirement, a real defect
  (bug, race, security hole) or the repo's own rules. Something the story does not ask for is
  not a finding, and behavior the story asks for is never reported as a defect.
- **Never omit one.** Before anything else, build a coverage table in chat: every requirement of
  the parent and the sub-tasks, numbered as the ticket shows them, mapped to the code and the test
  in the diff that deliver it. A requirement with no code or no test is a **blocker**, even when
  the rest of the diff is clean. A requirement delivered elsewhere (another sub-task, another
  repo) says where. Post-release checks (e.g. "no errors in production logs after release") are
  listed as pending, not as covered.
- Review the diff only. A pattern that already exists on the integration branch is not a finding.
- Two modes:
  - **Own branch** (before push or PR): fix confirmed findings in the story's single commit, then
    list in chat what you left and why, one line each.
  - **Teammate's PR**: produce comments for the user to post. Never post, approve or request
    changes yourself; posting is an external write that needs the user's OK on the exact text.

## Passes

1. **Correctness.** Run `/code-review` on the diff. Keep only findings that survive the story check.
   Then check what the sweep tends to miss:
   - A single-item call turned into a loop (`findOne(...).ifPresent(x)` to `findAll(...).forEach(x)`):
     does handling one item change state the next items still read? A cancel that frees a worker
     and offers it the next queued item can pick a sibling still in the list, and the stale list
     entry then undoes it. Remove or lock the whole set first, then act on each.
   - An `equals` chain replaced by a collection lookup: `Set.of`, `List.of` and `Map.of` throw on
     `contains(null)`, where `X.equals(null)` was false. Check whether the field is nullable (the
     column's migration, not the entity).
2. **Sibling paths.** For each guard the diff adds, find the parallel flows that write the same
   table or state (team and transfer requests in one queue, the websocket request and the
   event-driven one) and check they get the same guard, or that the diff says why not. Then ask
   what happens when two siblings are active at once: every lookup that expects one row by the
   shared key (`findOne*`, `getOne*` by conversation, session) breaks when both are present. A
   rule for the mix (allow both, decline one) is a product decision: ask, do not pick.
3. **Runtime.** If the branch is deployed (a PR deploys to the lower environments), pull that
   environment's logs since the branch's first build: new errors and warnings from the classes,
   jobs and queues the diff adds. Lower environments often share state between every image
   deployed there (scheduler tables, queues, caches), so an image without the new code can trip
   over state the new code wrote. Count the occurrences and give the dates.
4. **Shrink the diff.** For each new piece, ask whether something already does it:
   - Dead code: a new method whose only caller is a test. Remove the method, its implementation
     and the test line.
   - Duplicated blocks that differ only in a few calls: one private method that takes those calls
     as parameters, same behavior and log texts.
   - A mapping or field that repeats a value already emitted, or a derived value (buckets,
     counters) the log or metrics platform can compute from a raw field: drop it.
   - A heavier mechanism than the job needs, e.g. a persisted, clustered schedule for an
     idempotent sweep. Check the repo's own rules before proposing the lighter one; the repo may
     forbid it, and then the suggestion is reshaped or dropped.
   - Boilerplate the framework already provides (a hand-written constructor only to wrap a bean),
     interfaces with one implementation for internal helpers when the repo allows impl-only.
     These are style: mark them Optional, and accept "kept consistent with the existing code".
5. **Consumers of what the diff emits.** For new log fields, metrics, monitors and config, open
   whatever reads them (log parser rules, metric filters, dashboards, the client) and check each
   emitted value parses there as written.
6. **Docs and config in the diff.**
   - Every factual claim in an ADR or README holds today (instance count, defaults, who calls what).
   - A doc table that repeats config files will drift: keep one source. Every file the doc or
     config references is in the diff; run `git check-ignore -v` on any that is missing, an ignore
     rule may have swallowed it.
   - A value that differs per environment (off in staging and prod, on in dev): ask why unless the
     PR description says.
   - Alert thresholds compared against the real baseline rate from logs. A critical level at the
     daily baseline pages every day.
7. **Questions.** Only what you could not verify yourself (why this exception type, why this
   threshold). A doubt you can settle with a search is settled, not asked.

## Verify suggestions before anyone sees them

- Apply every code suggestion together on a copy of the PR head (`git worktree add <scratch> <sha>`),
  compile, and run the unit tests of the touched classes plus the related integration tests.
- Check each suggestion against the repo's rules (`CLAUDE.md`) and the static-analysis gate it
  runs. One that would fail the gate or contradict the repo's rules is rewritten or dropped.
- Never post a suggestion block that was not compiled and tested.

## Output

**Inline comments**, one per point, anchored to the lines they are about:

- The point in one or two sentences, with its evidence inline: caller count, log occurrences and
  dates, the parser rule that rejects a value.
- A code change is a GitHub suggestion block covering exactly the anchored lines. Suggestions that
  only work together say so: "Apply together with the two import suggestions above."
- Too big for a block: say what to change, or attach a patch.
- "Optional." first for anything that can wait. A question ends with a question mark and stays
  short.

**One top-level comment**: what was applied and on which commit, the test counts, which suggestion
changes behavior (all others must not), which ones are optional. Tone and banned phrases follow
`teammate-comments`.

In chat, before the comments: every finding with its `file:line` or log reference, and anything
dropped at the story check, one line each.

## Self-check

1. Does every finding trace to a written requirement, a real defect or a repo rule? Drop the rest.
   Does every requirement of the parent and sub-tasks appear in the coverage table, with code and
   test, or as a blocker?
2. Was every suggestion block applied, compiled and tested on the PR head?
3. Does exactly one place say which suggestion changes behavior?
4. Is every Optional really optional, and every blocker really blocking merge?
