---
name: ref-dba-sql
description: >-
  Relational database, SQL, JPA, and Liquibase standards: schema naming, FK cascades,
  precision types, idempotent migrations with rollback, N+1 prevention, composite/partial
  indexing, EXPLAIN ANALYZE, STRING enums, and optimistic locking. Load when touching
  entities, queries, or migrations.
---

# Reference Cartridge: Database, SQL & Liquibase

> **Repository Convention Precedence**: When the active repository has a `CLAUDE.md` or `AGENTS.md` (e.g. `src/main/java/CLAUDE.md`), its Liquibase changelog naming/registration rules, timestamp conventions, and selective `AbstractAuditingEntity` inheritance **override** these generic defaults.

## 1. Schema & Data Types
- **Naming**: `snake_case` singular tables (`operator_session`), `<referenced_table>_id` FKs, `idx_<table>_<cols>`, `uq_<table>_<cols>`, `chk_<table>_<col>`.
- **Audit Columns**: Include `created_date`, `last_modified_date`, `created_by`, `last_modified_by` when required by the table's domain pattern.
- **Constraints**: Enforce `NOT NULL`, `UNIQUE`, `CHECK`, and FK constraints at the DB level (`ON DELETE RESTRICT` by default; `CASCADE` only for true ownership).
- **Types**: `DECIMAL(19,4)` for money, `TIMESTAMP WITH TIME ZONE` (UTC) for timestamps, bounded `VARCHAR(n)` instead of blanket `VARCHAR(255)`/`TEXT`.

## 2. Liquibase Migration Hygiene
- **Never edit deployed changesets** (checksums break); always add a new changeset (`<description>-<TICKET-ID>`), and register new changelogs in `master.xml`.
- **Idempotency + Rollback**: Every changeset MUST guard with `<preConditions onFail="MARK_RAN">` and provide a `<rollback>` block (or explicit comment when irreversible).
- **Separation**: Keep DDL schema changes and DML data backfills in separate changesets.

## 3. JPA & Query Performance
- **Enum Mapping**: Always `@Enumerated(EnumType.STRING)` — NEVER `EnumType.ORDINAL`.
- **Optimistic Locking**: Add `@Version` on entities subject to concurrent updates when atomic `@Modifying` updates are impractical.
- **N+1 Prevention**: Never query inside loops or iterate lazy collections without `JOIN FETCH`, `@EntityGraph`, or batch `findAllById`.
- **Indexing & Analysis**: Order composite index columns equality-first, range-last; use partial indexes for hot subsets; verify heavy/frequent queries with `EXPLAIN ANALYZE` (flag sequential scans on >1k-row tables). Avoid `SELECT *`; paginate list queries.
