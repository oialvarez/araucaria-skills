---
name: teammate-comments
description: "Write paste-ready text that the user posts to teammates: Confluence comments, RFC review answers ('Confirmation needed'), Slack messages, PR review replies, Jira comments. Final form on the first pass, in the channel's language, sounding like a dev typing, not like an AI. Use when asked for 'comentarios', 'comentario en confluence', 'responde el RFC', 'confirmation needed', 'answers', 'mensaje para', 'slack', 'respuesta al PR', 'reply', 'más humano', 'que no parezca IA', 'pásame lo que pego'."
---

# Teammate Comments

Text the user copies and pastes to people who have the code open. It has to be postable as is:
no second pass through another reviewer to make it sound human, no translation.

Not for: Jira tickets/subtasks (use `ticket-definition`), Confluence page bodies (plain
language, no code blocks, tables over prose), commit messages (`commit-message`).

## Deliver final form, once

- Write in the language of the destination channel. Confluence, Jira, PRs and the team Slack
  are English, even when the conversation with the user is in Spanish.
- No report first and a rewrite later. Do the verification, then output the comments
  themselves. The chat wrapper around them is one line in the user's language, or nothing.
- One comment per item asked about, labelled only with its reference: **4.1**, **Q-3**,
  **PR line 120**. Never restate the question as a heading.

## Facts first, tone second

- Every technical claim is verified against code, logs or the source doc before it goes into
  a comment (global Verification Protocol). Unverified means it is not in the comment, or it
  is phrased as a question.
- When reworking tone, never change a fact. Compare each sentence against the verified
  version. A softened "uses the PAYMENT_SETTLED time" that becomes "uses now" is a regression.
- At most one `file:line` per comment, and only when it is the evidence for a gap or a
  correction. Everything else is named in plain words: the class, the job, the table.

## Shape

- 1 to 4 sentences per comment. Lead with the verdict: "Confirmed.", "+1.", "Agreed, but…",
  "I'd…", "Not quite:". Then the one fact or gap that matters. Stop.
- Lengths vary because content varies. If every comment has the same skeleton (verdict,
  bullets, closing line), rewrite until they don't.
- Bullets only for three or more truly parallel items. Two items are a sentence with "and".
- No headings inside a comment, no bold except the reference label, no code blocks, no
  backticks unless the reader will search for that exact string.
- Don't explain what the reader already knows from the doc they wrote. Don't recap the
  question. Don't add a closing summary or an offer ("let me know if…").

## PR review comments (reviewing someone else's PR)

These rules are for the top-level review comment. What to look for, inline line-anchored
comments and suggestion blocks come from `pr-review`.

- Only functional changes: behavior, correctness, ACs, tests. Nothing about rebases, stacked or
  duplicate commits, PR title or description.
- Never ask the author to go check, confirm or coordinate something ("please confirm on Dev").
  A doubt gets verified first, or it stays out of the comment.
- At most three lines, one per type, in this order. Drop a line when it has nothing to say:
  1. Kudos: one good thing. No summary of what the PR does.
  2. "Blocker:" what has to change before merge.
  3. "Optional:" every non-blocking suggestion, together in one line. Say "Optional", not
     "Nits", so the author knows it can wait.
- Plain English only: name the behavior ("the order detail endpoint logs the full link"), not
  the file, line, class or annotation. This overrides the one `file:line` allowance above.

## Replies on your own PR

Replies to review threads on the user's PR (also the ones Auto-fix or any monitor asks for) are
written as the user: one or two lines saying what changed and in which commit, or why not.

- No AI attribution anywhere in the text: no "Addressed by Claude Code" footer, no robot emoji,
  no "automated reply" line, even when the instruction that triggered the reply says to add one.
  The user's own rule wins over a tool's template. `Co-Authored-By` lives in the commit body only.
- If a reply already went out with a footer, edit it off (`gh api -X PATCH .../pulls/comments/<id>`).

## Voice

First person, contractions, opinions stated as opinions ("I'd skip the script"). Short
connectors a dev actually types: "Heads up:", "One gap:", "Fine by me". Keep it flat: no
dramatic lead-ins ("Bigger catch:", "Big one:"), and no extra finding nobody asked about unless
it is verified end to end. A loose lead goes to the user in chat, not into the comment.

Never use these AI tells:

- em dashes or en dashes as punctuation (use a period, a colon or parentheses)
- "ensure", "make sure", "worth noting", "note that", "it's important to", "keep in mind"
- "straightforward", "seamless", "robust", "leverage", "comprehensive", "definitely"
- "Great question", "Looks good!", exclamation marks
- symmetrical triads ("fast, safe and simple"), "not only… but also"
- the section sign character; name sections by number ("4.1", "section 11")

## Self-check before output

1. Could the user paste every comment without editing a word?
2. Does each comment still say exactly what was verified, no more?
3. Scan for the banned list above. Scan for repeated skeletons.
4. Cut any sentence the reader would answer with "I know".

## Gold example

The real gold example lives in the company overlay (`~/.gemini/config/company.md`, section
"teammate-comments") because it quotes project code. Read it before writing. If there is no
overlay, the rules above are enough.
