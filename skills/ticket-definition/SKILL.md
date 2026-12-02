---
name: ticket-definition
description: "Break a shell ticket into implementable tasks using the user's required format (title prefix, description, business value, acceptance criteria, technical details, production implications, story points). Use when asked to 'definir las tareas', 'define the tasks', 'break down this ticket', 'desglosar el ticket', 'reescribir las tareas', or when handed a shell/spike ticket with unrefined scope."
---

# Ticket Definition

Turn a shell ticket into implementable tasks. Output to chat first; never write to Jira without
explicit confirmation for that specific write. This skill owns the content; writing it into the
tracker (field ids, format conversion) belongs to the skill the company overlay names for that.

## The ticket is high level. Full stop.

Just enough for someone else to pick it up and implement. Nobody should have to read a wall of
text, and nobody programs in Jira. Description and Business Value have length caps — treat them as
hard. Acceptance Criteria and Technical Details have none: complete beats short. A missing
criterion or path is what comes back from QA.

## The parent decides the scope

The parent bug or story always overrides its tasks, especially tasks we write. Tasks split the
parent's scope; they never narrow it.

Before writing any task, list what the parent asks for:

- Bug: every point of Actual Behavior, Steps to Reproduce and Expected Behavior.
- Story: every acceptance criterion.
- Both: every scope question or decision in the comments, and any question in the body.
- When the parent hands its mechanics to an RFC or design page ("the mechanics are in the RFC"),
  that page counts as parent text: every decision, every row of its delivery table and every
  follow-up it leaves to be ticketed is a parent point. Read the latest version before the code.

Then search the code for every path that touches what changes. For a bug, every place that writes
the affected fields. For a story, every screen, service or job that reads or writes what changes.
Split tasks by path or trigger of the behaviour, not by file.

Read the base branch, and also every open PR or branch already carrying the work (the Jira
Development panel, the RFC delivery table, `git branch -r | grep <KEY>`). Write "today" against
the base branch. In the coverage table, say what each open PR already does, so work in review is
not scoped as if it did not exist.

Before the tasks, show a coverage table in chat (never in the ticket): each parent point and each
path, with the task that covers it or "out of scope" and why. A parent point with no task is a
blocker to raise, not a follow-up.

This applies just the same when handed subtasks that already exist and only need implementing:
run the coverage before writing code, not after QA. When a decision overrides a parent point (for
example the parent expects the real duration and the decision is zero when unknown), list it as a
decision in the table and flag that it has to be recorded on the parent, or QA will test against
the original text.

If you find yourself explaining *why* an implementation choice is right, stop: that belongs in a
code comment or the PR, not the ticket.

## Tone: al hueso

Plain declarative sentences. State what changes and what it is for, nothing else. Cut any clause
that explains a consequence of a consequence, any "which means", "so that", "instead of", "today
the only way is", or scene-setting lead-in. A reader wants the fact, not the story. This applies
equally to Description and Business Value.

Bad: "Room events that reach the platform after their call has already ended are processed like
any other event today, so a late event can silently reopen or overwrite fields that were already
closed out when the call finished."

Good: "Room events for a call that already ended are processed today, and can overwrite its final
state."

If a sentence has more than one comma-joined clause, split it or cut the weaker clause.

## Paste safety

Pasted by hand into the Jira editor, which turns any indented line into its own code block.

- No fenced code blocks in a ticket body, no indented lines, no hard-wrapped sentences.
- One criterion or bullet is one unbroken line, however long.
- No tables or nested lists. No backticks in Acceptance Criteria or Description; inline code is
  for Technical Details.
- Separate tasks with a horizontal rule and a bold title line.

A wire contract goes in the Contract block as today/expected cases. A brand-new payload whose
shape the consumer cannot infer from those cases may add one code block under the Contract label,
and nothing else is a code block. It must be the real contract, copied from the DTOs, never
composed from what the field names ought to be; a field still to be agreed is marked "to agree
with <task key>".

Any other snippet goes in chat, for a comment.

## Shape

**Title** — `[PREFIX] Imperative summary`. Prefix by where the changed code lives (one prefix
per repo or surface). The project's prefix list lives in the company overlay
(`~/.gemini/config/company.md`, section "ticket-definition"); if there is none, ask for it.

**Story Points** — 1, 2, 3, 5, 8. Risk and unknowns, not line count. 8 means split it.

**Description** — two to four sentences, in this order: what happens today (one concrete
sentence: the observable result, with the message code or value when there is one), what this
task changes, then `Delivers parent AC n.m` with the parent's numbers, plus the sibling task key
for anything this task leaves to another one ("The client banner is SHOP-1234."). No file paths.
One sentence if prior work already covers part of the scope.

**Business Value** — stories and tasks only; a sub-task skips it, because its parent carries it.
One or two plain sentences on what the business gains. Phrase it as the
capability gained, never as the deficiency: "cannot tell", "has no way to", "today the only way
is" all read as a bug report, not as value. No regulatory framing, no cost or risk escalation,
no rhetorical contrasts.

**Acceptance Criteria** — every task and sub-task has its own, in the tracker's acceptance
criteria field for that issue type, never folded into the Description. Numbered, as many as the
covered parent points need. Each one
observable by QA on a screen or in a payload, described in plain words: what the user or the
operator sees, not the identifiers behind it. No enum values, no field names, no class names — the
contract payload already carries the literals. No implementation steps. For a bug, one criterion
restates the parent's reproduction end state for the path this task covers; for a story, each
parent criterion the task covers appears as a criterion.

**Technical Details** — up to three blocks, each under a bold label on its own line, in this order:

- **Contract** — one bullet per case a consumer or QA can check, written as
  `<case>: today <what happens>. Expected: <what happens>.` Wire names and literal values in
  inline code. A case that does not change says "unchanged". Omit the block when the task changes
  no API, push, event or message.
- **Code** — the root path in the label (`**Code** (src/main/java/com/example/billing/)`), then one
  bullet per path the task touches: `relative/File.java:line-range`: what changes there, in a
  few words. A pointer, not an explanation. Name a call site that needs no change only when a
  reviewer would otherwise expect one ("no change; resolves through the catalogue").
- **Tests** — the existing test files to extend, with the line of the closest existing test, and
  the new tests by name of the case they prove.

Add **Not changed** or **Rolling deploy** only when a reviewer would otherwise ask. These are
where to start, not the scope: the parent is the scope. If an acceptance criterion requires
something to be observable (a count, a status, a signal), one bullet must state it as a checkable
requirement, not a style reference: level, the specific fields it must carry, and whether it fires
once per occurrence or as a batch/periodic count. "Matching file:line" alone is not enough — a
reviewer must be able to look at the diff and say yes/no, not "close enough." Verify the cited
precedent actually has the same shape (per-occurrence vs batch) before citing it — citing the
wrong one is worse than citing none. Include dependencies on other tasks and any decision that has
to be settled first: name the task or the decision, never a person. Drop a dependency bullet if it
does not block or change the work.

**Production Implications** — stories and tasks only; a sub-task skips it, because its parent
carries it. What could regress, what to watch after deploy. "None" when true; never omit it on a
story or task.

**Sub-task checklist** — title with prefix, Story Points, component (the area that owns the
code), Description, Acceptance Criteria, Technical Details. Nothing else.

## Bug tickets

When the ticket is the bug itself (found in production or QA), not a task under a parent. Same
tone and paste rules. Every section is a few lines; anything longer goes in chat or a comment.

**Title** — `[PREFIX] What fails, in the user's terms`.

**Description** — one or two sentences: what fails and under which condition. For a regression,
name the release that brought it to that environment and when it got there, not when it merged.

**Steps to Reproduce** — numbered. Include the data precondition that makes it fail.

**Actual Behavior** / **Expected Behavior** — numbered, one line each, in the same order so QA
can pair them.

**Evidence** — what someone needs to find it in the logs: every id the system logs for that
occurrence (for a call, both the session id and the call id; otherwise the request or correlation
id), the environment, the UTC timestamp and the exact error text to search. One line
per occurrence, at most three. Only occurrences tied to an id in the real logs; an error you
cannot tie to an id stays in chat.

**Production Impact** — what happens today without the fix and how often, with the count and
window taken from the logs (a real count, never the size of a capped result page). Two or three lines. Production Implications stays separate: that one
is about the fix.

Acceptance Criteria, Technical Details and Story Points as above.

## Rules

- Verify against the code before claiming anything. That is about your confidence, not the text.
- Never cite a `file:line` you have not opened.
- No VERIFIED / UNVERIFIED labels and no commit archaeology in a ticket. Those go in chat.
- Do not invent payloads or fields. A missing contract is stated as missing.
- Tests ship inside the task that changes the behaviour, listed in its Tests block. Never a
  test-only task. QA creates its own `[QA] Test design` and `[QA] Story validation` sub-tasks;
  never draft them.
- Number the parent's criteria as the parent shows them (1.2, 6.2) and cite them in each
  sub-task's `Delivers parent AC` line, so QA can trace every criterion to a sub-task.
- A criterion that points at a design nobody has made yet ("matches the design", new banner
  wording) is a dependency, not a criterion: give it a `[Design]` task and name it in the
  dependent tasks.
- Use the story's and the UI's words. Grep any term you coined before using it.
- Say in one sentence when prior work already satisfies part of the scope.
- Product or design intent unknowns become a criterion. Scope unknowns (which path, which trigger,
  which cleanup) are answered by searching the code, or asked in chat before output — never
  left implicit.
- Check whether a component, service or job is used by more than one screen or flow; if so, cover
  each one or say why it is out of scope.
- Re-estimate rather than inherit a stale story estimate.
- Before output, reread Description and Business Value against the Tone section above and cut
  anything that reads like narration.
- Never name a teammate anywhere in a ticket. Talk about the artifact, approach, or result — not
  who is building it or whose idea it was.
