---
name: skill-placement
description: Where a new or changed skill goes (generic harness repo, company business-skills folder, or company technical folder), how to check that nothing already covers it, and how to register and link it. Use whenever asked to create, save, move or update a skill ('crea una skill', 'guárdalo como skill', 'make this a skill', 'add it to the skills').
---

# Skill placement

Decide the place before writing anything. The paths for the company layers come from the company
overlay (`~/.gemini/config/company.md`); if it names none, ask once.

## 1. Look for an existing skill first

Search every layer by the concept's names and synonyms, in descriptions and bodies:

    grep -ril -E "<term>|<synonym>" ~/.gemini/config/skills/*/SKILL.md

That glob follows the symlinks, so it covers all three layers. If a skill already covers the
concept, extend it. If two skills define the same term differently, fix both in the same change and
point the weaker one at the new source.

## 2. Pick the layer

| The skill is about | Goes in |
|:---|:---|
| Something useful at any company: a workflow, a writing format, a language or framework convention | The harness repo, `~/workspace/araucaria-skills/skills/<name>/` |
| A company **business** concept: what a term means for the product and its users, its business rules, how each system names and records it | The company business-skills folder the overlay names |
| Company **technical or process** knowledge: service internals, event contracts, runbooks, tracker mechanics | A real folder in the merged skills folder, `~/.gemini/config/skills/<name>/` |

A business skill can point at the technical skills for the internals, and they point back at it for
the meaning. When in doubt between business and technical, ask what someone outside engineering
(product, QA, support) would need: that part is business.

## 3. Write it

- `SKILL.md` with `name` and a `description` that lists every name the concept goes by (UI label,
  ticket terms, code identifiers, DB columns), so it triggers on any of them.
- Every claim carries its source: ticket key, doc page, or `file` at a named commit. Follow the
  verification rules in `AGENTS.md`: label what you could not verify.

## 4. Register and link

- Harness repo: add a row to the skill table in `AGENTS.md`, link it with
  `ln -s ~/workspace/araucaria-skills/skills/<name> ~/.gemini/config/skills/<name>`, then commit and
  push the repo.
- Business folder: symlink it into `~/.gemini/config/skills/`, add a row to that folder's
  `README.md` and to the overlay's business-skills table.
- Technical folder: add it to the overlay's company-skills table or domain list.

Report in one line where it went and why.
