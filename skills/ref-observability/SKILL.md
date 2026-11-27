---
name: ref-observability
description: >-
  Observability standards: SLF4J parameterized logging, MDC correlation and cleanup,
  PII exclusion, distributed trace propagation, Micrometer business metrics, and
  actionable alerting with runbooks. Load when adding log points, cross-service calls,
  metrics, or alerts.
---

# Reference Cartridge: Observability & Tracing

> **Repository Convention Precedence**: When the active repository has a `CLAUDE.md` or `AGENTS.md`, its logging, MDC keys, and metrics conventions **override** these generic defaults.

## 1. Structured Logging & MDC
- **MDC Lifecycle**: Populate `correlationId` / `requestId`, `sessionId`, `callId`, or actor ID at entry points (filters, MQ/WebSocket handlers) and ALWAYS clear in `finally { MDC.clear(); }`.
- **Levels**:
  - `ERROR`: Unrecoverable failures requiring action (pass `ex` as final argument to preserve stack trace).
  - `WARN`: Recoverable degradation or contested atomic transition.
  - `INFO`: Business state transitions (plain domain terms, never `"method completed"`).
  - `DEBUG`: Diagnostics without tight-loop noise (summarize counts outside loops >100 items).
- **Parameterized Only**: Use SLF4J `{}` placeholders; never concatenate strings.
- **No PII / Secrets**: Never log emails, names, phone numbers, tokens, or raw request/response bodies — log internal UUIDs/IDs only.

## 2. Distributed Tracing & Metrics
- **Context Propagation**: Propagate `traceparent` / `X-Correlation-ID` across HTTP, MQ message headers, and WebSocket event payloads; tag spans with `callId`, `sessionId`, and `callType`.
- **Micrometer Metrics**: Record business KPIs (`Counter`, `Timer`, `Gauge`) with low-cardinality tags (never unbounded IDs as metric tags).

## 3. Actionable Alerting
- Every alert must represent an actionable failure mode, define severity + escalation path, and link directly to a remediation runbook.
