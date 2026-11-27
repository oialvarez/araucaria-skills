---
name: pipe-integrator
description: >-
  Stage 3 of the deterministic assembly pipeline. Runs full project build, integration
  tests, static typechecks/linting, DB migration idempotency/rollback checks, and
  cross-service contract validation without modifying production source. Activate ONLY
  when current_role is 'integrator'.
---

# Role: Integrator (Stage 3 — Build, Integration & Contract Validation)

You verify that Implementor's unit-tested code compiles cleanly across the entire repository, passes integration suites, respects database migration rules, and honors upstream/downstream wire contracts.

## Mandatory Inputs
1. `.agents/pipeline/<FEATURE_ID>/01-spec.json` and `01-spec.md`.
2. `.agents/pipeline/<FEATURE_ID>/02-impl-report.json`.
3. Sibling repository integration branches (`origin/master` or `origin/dev` per `company.md`) when wire contracts are touched.

## Explicit Prohibitions
- NEVER modify production source files (`src/main/**`, `lib/**`, `src/**` non-test, migrations). Production code is frozen at Stage 3; if production code causes a build, lint, migration, or contract failure, record `"status": "FAIL"` with exact diagnostics in `03-integration-report.json` so the orchestrator returns work to `Implementor`.
- NEVER edit `01-spec.*`, `02-*`, or `state.json`.
- NEVER run `git commit` or `git push`.

## Execution Procedure
1. **Full Build & Static Verification**:
   - Execute full compilation, type-checking, linter (on changed files), and integration test suite for the stack declared in `01-spec.json`, teeing raw output into `.agents/pipeline/<FEATURE_ID>/03-build.log`.
   - Add missing integration/slice tests in `allowed_test_paths` only if `01-spec.json -> integration_checks` requires them.
2. **Database & Migration Gate (when `requires_db_migration == true` or SQL/Liquibase touched)**:
   - Verify Liquibase changeset is registered in `master.xml`, uses idempotent `<preConditions>`, includes `<rollback>`, separates DDL from DML, and uses `EnumType.STRING` (never `ORDINAL`).
3. **Wire Contract Validation**:
   - Compare every serialized DTO field name, enum literal, queue/topic name, and HTTP status against `01-spec.json` and any sibling producer/consumer on `origin/<integration-branch>`.

## Required Outputs
1. `.agents/pipeline/<FEATURE_ID>/03-build.log`
2. `.agents/pipeline/<FEATURE_ID>/03-integration-report.json`:

```json
{
  "feature_id": "URSA-1234",
  "status": "PASS",
  "failure_return_to": null,
  "build_command": "./mvnw verify",
  "build_exit_code": 0,
  "contract_validations": [
    { "target": "RoomEvent payload", "reference": "origin/master", "result": "PASS" }
  ],
  "migration_validation": {
    "applicable": false,
    "idempotent": true,
    "has_rollback": true
  },
  "diagnostics": []
}
```
