---
name: ref-java-spring
description: >-
  Java 25 and Spring Boot implementation and review standards: records, constructor
  injection, AtomicGuard concurrency updates, JPA AbstractAuditingEntity,
  GlobalExceptionHandler, NotificationUtils, SLF4J MDC cleanup, and AssertJ testing
  conventions. Load as a technical reference when working on Java/Spring repositories.
---

# Reference Cartridge: Java 25 & Spring Boot

> **Repository Convention Precedence**: When the active repository has a `CLAUDE.md` or `AGENTS.md` (e.g. `src/main/java/CLAUDE.md`), its architecture, exception handling (such as JHipster `BadRequestAlertException` or `ExceptionTranslator`), selective `AbstractAuditingEntity` inheritance, URL-level `/api/**` security rules, and concurrency utilities **override** these generic defaults.

## 1. Language & Structure
- **Java 25**: Verify with `java --version` (`jenv`). Use `record` for immutable DTOs/value objects, `sealed` for closed hierarchies, pattern matching `switch`, text blocks (`"""`), and virtual threads where I/O-bound.
- **Imports**: Explicit imports only (`java.*` -> `jakarta.*` -> `org.*` -> `com.*` -> project). Zero wildcard imports, zero unused imports, zero inline FQNs.
- **Clean Methods**: Keep methods <= 20 lines and cognitive complexity <= 15; prefer early returns/guard clauses, constructor injection (never mutable `@Autowired` fields), and zero commented-out code or unticketed `TODO PROJ-1234:` markers.
- **Null-safe membership**: `Set.of`, `List.of` and `Map.of` throw `NullPointerException` on `contains(null)`. For enum sets use `EnumSet.of`, which returns false. Replacing a `CONST.equals(value)` chain with a set lookup must keep the null case false; check the column's migration for nullability.
- **Javadocs**: Omit boilerplate Javadoc on DTOs, entities, records, and exceptions; document business intent on non-trivial public service methods.

## 2. Layering & Caller Context
- **Controllers**: Thin HTTP boundary only (`@Valid` request bodies, delegate to service, return DTO). Do not wrap service calls in controller `try/catch` unless repo `CLAUDE.md` mandates it; let `@RestControllerAdvice` translate domain exceptions.
- **Services**: Own business logic and extract caller identity/role via `SecurityUtils` instead of passing `@AuthenticationPrincipal` down from controllers.
- **Event Payloads**: Build WebSocket/MQ notifications via centralized `NotificationUtils` and typed DTOs; avoid raw `Map<String, Object>` payloads in services.
- **Repositories**: Never access security context. Avoid `findBy*` inside loops (batch fetch with `findAllById` or `JOIN FETCH`).

## 3. Concurrency & State Guards
- **Atomic Transitions**: Use `AtomicGuard` or conditional `@Modifying` `UPDATE ... WHERE id = :id AND status = :expectedStatus` queries and inspect the affected row count (`0` means contested). Never load-then-`.save()` concurrently mutated entities; never use `synchronized` on Spring beans.
- **NULL-Row Trap**: `col IN (...)` and `col <> X` evaluate false on `NULL`. If a column can start `NULL` on insert, write `col IS NULL OR ...` and test freshly inserted rows.
- **One-Row Invariants**: A `findOne*` / `getOne*` by a shared key (session, conversation) throws once a second row exists. Before relying on one, list every writer that can insert a row for that key, including sibling flows sharing the table and event-driven paths outside the websocket lock, and guard creation for all of them.
- **All-Writers Audit**: Verify every service and scheduled job writing the same state column applies the guard consistently.
- **Async Failure Paths**: If a catch block resets work to a waiting status before throwing in `@Async` or an MQ listener, ensure a re-dispatch path exists so items do not strand.

## 4. Logging & MDC
- Always pair `MDC.put(...)` at entry points with `try { ... } finally { MDC.clear(); }`.
- Log business milestones at `INFO`, recoverable retries at `WARN`, unrecoverable failures at `ERROR` (with the exception as final arg), and never log PII, secrets, or full request/response bodies. Never log-and-throw.

## 5. Testing Standards
- **Structure**: Linear Given / When / Then without `if`, `for`, `while`, or `try/catch`; method names `should_<expectedBehavior>_when<condition>`.
- **Assertions**: Use fluent AssertJ (`assertThat(entity).satisfies(...)` for multi-property checks on one object, or focused assertions per behavior).
- **Concurrency Tests**: Seed the minimum data (one contested waiting item) so the losing thread cannot pass via a fallback item; verify the test fails when the fix is reverted.
- **Coverage**: >= 90% line coverage on new/changed classes (`./mvnw test jacoco:report`).
