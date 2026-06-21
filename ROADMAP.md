# 🧰 Servio — C# / .NET Learning Roadmap

> One phase at a time. Each phase is 100% done (built, tested, committed) before the next.
> We build a **real, multi-tenant SaaS with an event-sourced billing core** while learning the modern .NET ecosystem end to end — calibrated for an experienced backend dev (Java/Laravel) crossing into C#.

---

## 🎯 The Idea — Servio

**Servio is a multi-tenant SaaS Service Desk with a built-in, usage-metered wallet & billing ledger.**

Organizations (tenants) sign up, their agents work **tickets** through a configurable **workflow** with **SLA** timers, and everything they do (active seats, tickets beyond quota, SLA tier, API calls) is **metered** into billable usage. Each tenant has a **wallet**; a **double-entry, event-sourced ledger** records every debit/credit immutably; invoices, top-ups, refunds and adjustments all flow through it.

**Why this combination (SaaS product + fintech ledger) is the right project:**

- It is the single best vehicle for the architect-level lesson: **the product side tolerates eventual consistency** (a dashboard can lag a few seconds), but **the money side cannot** (a wallet must never double-charge or lose a posting). Building both in one system forces you to draw that boundary deliberately — and to defend it.
- It reuses the **configurable-workflow / approval-engine** thinking you already have (the ticket lifecycle *is* a configurable workflow; PO-style approvals are the same state-machine pattern).
- It naturally motivates **every** modern .NET pattern — multi-tenancy, DDD, CQRS, outbox, sagas, event sourcing, idempotency, observability — without any of them feeling bolted on.
- It is **distinctive**. "Multi-tenant SaaS with an auditable billing ledger" reads as senior/architect work; "another e-commerce API" does not.

> Codename "Servio" is a placeholder — rename freely.

---

## 🧭 Architecture at a Glance

We start as a **Modular Monolith** (one deployable, hard module boundaries), and extract services **only when a seam earns it** (the Ledger and Notifications first). Starting with microservices is the mistake; starting with *clean module boundaries you can extract later* is the senior move.

```
                       ┌───────────────────────────┐
                       │      ASP.NET Core API      │  Minimal APIs + OpenAPI
                       │   (auth, tenancy, rate-lim)│
                       └─────────────┬──────────────┘
                                     │  commands / queries (Wolverine)
        ┌────────────────┬───────────┼────────────────┬─────────────────┐
        ▼                ▼           ▼                 ▼                 ▼
 ┌────────────┐  ┌──────────────┐ ┌──────────┐ ┌──────────────┐ ┌──────────────┐
 │ Identity & │  │ Service Desk │ │ Metering │ │  Billing &   │ │ Notifications│
 │  Tenancy   │  │ (tickets,    │ │ (usage   │ │   Ledger     │ │ (email/in-app)│
 │ (RBAC,JWT) │  │  workflow,   │ │  events) │ │ EVENT-SOURCED│ │              │
 │   EF Core  │  │  SLA) EF Core│ │  EF Core │ │   (Marten)   │ │   consumer   │
 └────────────┘  └──────┬───────┘ └────┬─────┘ └──────┬───────┘ └──────┬───────┘
                        │  integration events (RabbitMQ via Wolverine, Outbox)  │
                        └──────────────┴───────────────┴────────────────────────┘
        STRONG consistency inside each context  │  EVENTUAL across contexts
        ─────────────────────────────────────────────────────────────────────
   Postgres (state + Marten event store) · RabbitMQ · Redis · OpenTelemetry · .NET Aspire
```

### Bounded contexts

| Context | Owns | Persistence | Consistency |
|---|---|---|---|
| **Identity & Tenancy** | tenants, users, roles, auth | EF Core (state) | strong |
| **Service Desk** | tickets, configurable workflow, SLA, assignment | EF Core (state) + domain events | strong within context |
| **Metering** | turns desk events → idempotent billable usage | EF Core (state) | eventual (may lag) |
| **Billing & Ledger** | wallets, **double-entry ledger**, invoices, top-ups, refunds | **Marten event sourcing** on Postgres | strong + exactly-once |
| **Notifications** | email / in-app, templates, delivery | none (consumer) | eventual, at-least-once + idempotent |

---

## 🧱 Technology Stack (What / Why / How)

| Tech | What | Why | How |
|---|---|---|---|
| **.NET 10 (LTS)** + **C# 14** | Runtime + language (current LTS, Nov 2025) | Long support window; modern language features. | All projects target `net10.0`. |
| **ASP.NET Core Minimal APIs** | HTTP layer | Less ceremony than MVC controllers; fast. | Endpoints grouped per module; controllers only where they pull their weight. |
| **EF Core 10** | ORM for state-based contexts | The .NET default; migrations, LINQ, concurrency tokens. | `DbContext` per module; migrations; global query filters for tenancy. |
| **Marten** | Event store **+** document DB on Postgres | Event-source the **ledger** without standing up a separate event-store DB. | Streams + projections for wallet balance & invoices. |
| **Wolverine** | Mediator + message bus + **transactional outbox** + sagas | One coherent tool for CQRS *and* reliable messaging; pairs natively with Marten ("critter stack"). | Command/query handlers; RabbitMQ transport; outbox; saga for top-up flow. |
| **RabbitMQ** | Message broker | Idiomatic in .NET shops; a deliberate contrast to your Java Kafka work. | Integration events between contexts; real DLQ **with a consumer**. |
| **PostgreSQL 17** | Relational DB + event store | One engine for both state (EF) and events (Marten). | DB-per-context logically; schema isolation. |
| **Redis** + **HybridCache** | Cache | Read-model/dashboard caching with a *fallback policy*. | `HybridCache` (.NET 9+) with graceful degradation to source. |
| **OpenIddict** | OAuth2 / OIDC server (OSS) | Proper token service; multi-tenant claims. | Issues JWTs with `tenant` claim; ASP.NET Core Identity as the user store. |
| **FluentValidation** + **Mapperly** | Validation + (source-generated) mapping | Declarative validation; compile-time mapping, no reflection. | Pipeline behavior validates commands; Mapperly maps DTO↔domain. |
| **Polly** / `Microsoft.Extensions.Resilience` | Retries, circuit breakers, **timeouts** | Bound every outbound call; classify retryable vs business errors. | Resilience pipelines on HTTP + message handlers. |
| **OpenTelemetry** + **Serilog** | Traces, metrics, structured logs | Vendor-neutral; correlate a request across contexts. | OTel SDK → Jaeger/Tempo + Prometheus; Serilog structured sinks. |
| **.NET Aspire** | Local orchestration + dashboard | The modern "docker-compose for .NET dev" + built-in telemetry UI. | `AppHost` wires services + Postgres + RabbitMQ + Redis for one-command dev. |
| **xUnit · Testcontainers · WebApplicationFactory · NetArchTest · Bogus · Verify · NBomber** | Testing | Real containers (no in-memory shortcuts), architecture + contract + load tests. | Integration suite on real Postgres/RabbitMQ; arch rules enforced in CI. |
| **GitHub Actions** | CI/CD | Build, test, **scan**, deploy. | Matrix tests + CodeQL + Trivy + coverage gate; CD that actually deploys. |

### ⚠️ Ecosystem awareness (a real architect concern in 2025–26)

Several beloved .NET OSS libraries moved to **commercial licenses** (MediatR, AutoMapper, MassTransit, FluentAssertions) or had **supply-chain controversies** (Moq). We deliberately default to OSS-friendly choices — **Wolverine** (vs MediatR/MassTransit), **Mapperly** (vs AutoMapper), **NSubstitute** (vs Moq), **Shouldly / AwesomeAssertions** (vs FluentAssertions) — but you should be able to *name and use the mainstream-commercial alternatives too*, because real jobs use both. Knowing the licensing/cost/supply-chain landscape is part of the architect job.

---

## 🐳 Infrastructure Stack

| Component | Image / Tool | Role | Introduced |
|---|---|---|---|
| PostgreSQL 17 | `postgres:17-alpine` | State (EF) + event store (Marten) | Phase 1 (compose) · used P3 |
| RabbitMQ | `rabbitmq:4-management-alpine` | Integration events | Phase 1 (compose) · used P6 |
| Redis | `redis:7-alpine` | Cache / read models | Phase 1 (compose) · used P9 |
| Mailpit | `axllent/mailpit` | Catch dev emails (notifications) | Phase 1 (compose) · used P6 |

> All infra runs via `docker compose up` from **Phase 1** (the portable baseline you keep in every repo); the "used" phase is when the app first wires it in. `.NET Aspire` sits on top as the dev dashboard and runs the same images as containers.
| .NET Aspire dashboard | (SDK) | Local orchestration + live telemetry | Phase 1 (dev), formalized Phase 13 |
| Jaeger / Tempo | tracing backend | Distributed traces | Phase 12 |
| Prometheus + Grafana | metrics + dashboards | Monitoring | Phase 12 |
| Seq (optional) | `datalust/seq` | Structured log search in dev | Phase 12 |

---

## 🗺️ Phases Overview

| Phase | Topic | Status |
|---|---|---|
| 0 | Environment + C# idioms for a Java/PHP dev | ⬜ |
| 1 | Solution architecture: Modular Monolith + Clean Architecture | ⬜ |
| 2 | Identity, Multi-Tenancy, AuthN/AuthZ | ⬜ |
| 3 | Service Desk domain: EF Core + DDD-lite | ⬜ |
| 4 | CQRS + application layer (Wolverine) | ⬜ |
| 5 | Configurable Workflow + SLA engine | ⬜ |
| 6 | Event-driven backbone: Outbox, RabbitMQ, real DLQ | ⬜ |
| 7 | Metering: product events → idempotent usage | ⬜ |
| 8 | Billing & Ledger: Event Sourcing with Marten (money core) | ⬜ |
| 9 | Read models, reporting, caching (CQRS read side) | ⬜ |
| 10 | Resilience + API maturity (Polly, rate limiting, idempotency) | ⬜ |
| 11 | Testing strategy done right (Testcontainers, arch/contract tests) | ⬜ |
| 12 | Observability (OpenTelemetry + Aspire) | ⬜ |
| 13 | Containerization + local orchestration (.NET Aspire) | ⬜ |
| 14 | Kubernetes + CI/CD with security gates | ⬜ |
| 15 | (Stretch) Extract the Ledger microservice + cloud deploy | ⬜ |

---

## ✅ Phase 0 — Environment + C# Idioms

**What you'll learn**
- .NET 10 SDK, the `dotnet` CLI, solution/project (`.sln` / `.csproj`) structure, NuGet.
- C# idioms that differ from Java/PHP: `record` types, properties, **nullable reference types**, `async`/`await` + `Task`, **LINQ**, pattern matching & switch expressions, primary constructors, collection expressions, `required`/`init`, file-scoped namespaces, `IDisposable`/`using`.
- How DI is built into the framework (no Spring needed) and the generic `Host`.

**Steps**
1. Install the .NET 10 SDK; pick an IDE (Rider, or VS Code + C# Dev Kit).
2. `dotnet new sln`; create a console app; write LINQ, records, pattern matching, async — get a feel for the language.
3. Scaffold a Minimal API (`dotnet new web`); hit an endpoint; read the DI/`builder.Services` model.
4. Write a one-page "Java/Laravel → C#" cheat sheet in your own words (interfaces, generics, exceptions, equality, `decimal` vs `double`).
5. Set up `dotnet format` + an `.editorconfig`; enable nullable + warnings-as-errors.
6. `git init`, `main` + `phase-0` branch; commit.

**Definition of Done**
- You can scaffold a solution and read/write idiomatic C# without fighting the syntax.
- Nullable reference types and warnings-as-errors are on.

---

## ✅ Phase 1 — Modular Monolith + Clean Architecture skeleton

**What you'll learn**
- Why **modular monolith first**, microservices later (the senior default).
- Clean Architecture layers (Domain / Application / Infrastructure / Api) and **vertical slices** per bounded context.
- Enforcing dependency rules with **NetArchTest** from day one.
- `Result<T>` / domain-error modeling vs throwing; the `ProblemDetails` standard.

**Steps**
1. Create the solution layout: a `src/` with `Api`, `BuildingBlocks` (shared kernel), and a folder per module (`Identity`, `ServiceDesk`, `Metering`, `Billing`, `Notifications`), each split into Domain/Application/Infrastructure.
2. Define the dependency rules (Domain depends on nothing; Api depends on modules; modules don't depend on each other except via contracts).
3. Add a `Result`/`Error` type and a global exception → `ProblemDetails` mapper.
4. Add **NetArchTest** tests that fail the build if a layer/module reference rule is violated.
5. Wire one trivial endpoint (`GET /health` + a sample query) that flows Api → Application → Domain.
6. **Docker baseline from commit one** *(already scaffolded — see repo root)*: a multi-stage, non-root/chiseled, pinned `Dockerfile` for the Api + `docker-compose.yml` (Postgres + RabbitMQ + Redis + Mailpit) + `.dockerignore` + `.gitignore` + `.env`/`.env.example`. Secrets are gitignored with **no committed fallbacks** (the fix for the Java platform's leaked defaults).
7. Add a `.NET Aspire` AppHost on top (dev dashboard + service wiring); it runs the same dependencies as containers. Compose stays the portable "one `up`" path; Aspire is the rich dev layer.
8. Write **ADR-0001** (modular monolith), **ADR-0002** (Clean Architecture), **ADR-0003** (Docker-compose baseline + Aspire on top). Commit; merge `phase-1`.

**Definition of Done**
- Solution compiles; architecture tests are green and *actually* fail when you deliberately break a rule.
- One request flows through all layers.
- `docker compose up` brings up Postgres/RabbitMQ/Redis/Mailpit (all healthy); `dotnet run` via Aspire shows the dashboard.
- Grep of tracked files finds **zero secrets**.

---

## ✅ Phase 2 — Identity, Multi-Tenancy & Auth

**What you'll learn**
- ASP.NET Core Identity (user store, password hashing), JWT issuance, OAuth2/OIDC via **OpenIddict**.
- **Multi-tenancy**: tenant resolution (subdomain / header / claim), and the three isolation strategies — shared-DB+`TenantId`, schema-per-tenant, DB-per-tenant — with trade-offs.
- **EF Core global query filters** for automatic tenant scoping; policy-based authorization.
- **Secrets done right**: `dotnet user-secrets` in dev, env/Key Vault in prod — *never in git*.

**Steps**
1. Build the Tenant + User model; registration creates a tenant + first admin.
2. Stand up OpenIddict; issue JWTs containing a `tenant` claim + roles.
3. Implement tenant resolution middleware → ambient `ITenantContext`.
4. Add EF Core global query filters keyed on the current tenant; pick shared-DB+`TenantId` to start (document why in an ADR).
5. Add policy-based authorization (e.g. `Agent`, `TenantAdmin`); protect endpoints.
6. Move all secrets to user-secrets; add a secret-scanning pre-commit hook.
7. **Write a test proving tenant A cannot read tenant B's data.** Commit; merge.

**Definition of Done**
- Register tenant → login → JWT with tenant claim → access protected endpoints by policy.
- Cross-tenant isolation is proven by a failing-if-broken test.
- Grep of the repo finds zero secrets.

---

## ✅ Phase 3 — Service Desk domain (EF Core + DDD-lite)

**What you'll learn**
- Domain modeling: the **Ticket aggregate**, value objects, invariants, in-process domain events.
- EF Core: `DbContext`, migrations, value-object mapping (owned types), **concurrency tokens** (optimistic locking — done right).
- Money/`decimal` discipline (the .NET money type; never `double`) for plan prices.

**Steps**
1. Model `Ticket` (status, priority, assignee, comments) with invariants enforced in the domain, not the controller.
2. Map it with EF Core; add migrations; add a `rowversion`/`xmin` concurrency token.
3. Add tenant-scoped repositories (or use the `DbContext` as UoW — document the choice).
4. Implement create/assign/comment/close as domain operations raising domain events.
5. Add validation + `ProblemDetails` for the write endpoints.
6. Test invariants + optimistic concurrency (two updates → one wins, one 409). Commit; merge.

**Definition of Done**
- CRUD tickets per tenant; migrations apply cleanly; concurrency conflicts return 409; invariants can't be bypassed via the API.

---

## ✅ Phase 4 — CQRS + Application layer (Wolverine)

**What you'll learn**
- CQRS: commands vs queries, and **when not to use it** (don't CQRS the simple CRUD).
- Mediator via **Wolverine**; pipeline behaviors (validation, logging, transaction-per-command).
- **Mapperly** mapping; thin endpoints that just dispatch.

**Steps**
1. Introduce Wolverine; convert ticket operations to commands/queries with handlers.
2. Add middleware/behaviors: FluentValidation, structured logging, a unit-of-work/transaction wrapper.
3. Map DTO↔domain with Mapperly (source-generated).
4. Keep one context (e.g. Identity) deliberately *non*-CQRS to feel the difference; note it in an ADR.
5. Test handlers in isolation + the validation behavior. Commit; merge.

**Definition of Done**
- Endpoints are thin; all desk writes/reads go through validated, logged, transactional handlers.
- You can articulate where CQRS earned its keep and where it didn't.

---

## ✅ Phase 5 — Configurable Workflow + SLA engine

**What you'll learn**
- A ticket lifecycle as an explicit, **configurable state machine** (states, transitions, guards) — the reusable workflow/approval engine, applied to tickets.
- **SLA policies**: response/resolution timers by priority; background processing to detect breaches and escalate.
- Background jobs in .NET: `BackgroundService`/`IHostedService` and a scheduler (Quartz.NET or Wolverine scheduled messages).

**Steps**
1. Model workflow as data (states + allowed transitions + guard rules) so tenants can configure it; reject illegal transitions in the domain.
2. Add assignment/escalation rules (round-robin, by-skill, by-load).
3. Define SLA policies per priority; persist deadlines on the ticket.
4. Build a background worker that scans for due/breached SLAs → raises `SlaBreached` + escalates.
5. Emit domain events on transitions (`TicketResolved`, `SlaBreached`) — these become integration events in Phase 6.
6. Test: a configured workflow enforces guards; an SLA timer fires and escalates. Commit; merge.

**Definition of Done**
- Tickets move only through configured transitions; SLA breaches are detected and escalated by a background job; illegal transitions are rejected with a clear error.

---

## ✅ Phase 6 — Event-driven backbone: Outbox, RabbitMQ, real DLQ

**What you'll learn**
- Domain events (in-process) vs **integration events** (cross-context).
- The **Transactional Outbox** — so a DB commit and a publish are atomic (the exact thing to get right).
- RabbitMQ via Wolverine: pub/sub, **idempotent consumers**, retries with backoff, and a **Dead Letter Queue that has a real consumer and an alert** (not a write-only black hole).

**Steps**
1. Add RabbitMQ + Mailpit to the Aspire AppHost.
2. Turn `TicketResolved`/`SlaBreached` into integration events published **through the outbox** (Wolverine + Marten/EF outbox).
3. Wire Notifications as a consumer (send via Mailpit); make the handler **idempotent** (dedupe by message id).
4. Configure retry/backoff and a DLQ; add a DLQ consumer that logs/alerts and supports replay.
5. Kill RabbitMQ mid-flow and prove the event is not lost (outbox replays on recovery).
6. Test: duplicate delivery → one notification; poison message → DLQ + alert. Commit; merge.

**Definition of Done**
- Events survive broker downtime (outbox), are processed effectively-once (idempotent), and poison messages land in a DLQ that someone/something actually watches.

---

## ✅ Phase 7 — Metering: product events → idempotent usage

**What you'll learn**
- Translating product events into **billable usage** without double counting.
- Idempotency by event id; aggregation windows; per-plan quotas.
- Choosing an **eventual-consistency** boundary on purpose (usage may lag — and that's fine).

**Steps**
1. Consume desk integration events (ticket resolved, seat added, API call) → write usage records.
2. Enforce idempotency (unique constraint on event id) so redelivery can't double-meter.
3. Aggregate usage per tenant per billing period; apply plan quotas/overage rules.
4. Expose a usage query for the dashboard.
5. Test: replaying the same events yields identical usage (idempotent). Commit; merge.

**Definition of Done**
- Usage is correct and idempotent under duplicate/out-of-order delivery; quotas/overage computed per plan.

---

## ✅ Phase 8 — Billing & Ledger: Event Sourcing with Marten (the money core)

**What you'll learn**
- **Why event sourcing for a ledger** (immutable audit, temporal queries, correctness) — and why **not** for the rest of the system (surgical use = the architect judgment).
- **Marten**: streams, events, inline vs async projections, aggregates.
- **Double-entry** accounting (debits = credits), wallet balance as a projection.
- **Idempotent money movement**: idempotency keys + DB uniqueness (no double-charge), and **sagas/process managers** for multi-step flows with compensation.

**Steps**
1. Model ledger events (`WalletToppedUp`, `UsageCharged`, `RefundIssued`, `InvoiceGenerated`) as a Marten event stream per wallet.
2. Build projections: current wallet balance, account postings, period invoice.
3. Enforce double-entry invariants (every posting balances) and an **idempotency key** with a unique constraint on money-moving commands.
4. Implement the **top-up saga** (Wolverine): initiate → (mock) payment → post to ledger → credit wallet, **with compensation** on failure.
5. Drive charges from Metering (Phase 7) into `UsageCharged` postings.
6. Generate invoices from ledger projections; support refunds/adjustments as new events (never mutate history).
7. Test: concurrent/duplicate top-ups charge **once**; balances always reconcile; refund reverses correctly. Commit; merge.

**Definition of Done**
- Top up → accrue charges → invoice → refund, all as an auditable event stream; balances are always consistent; **no double-posting under retries or concurrency** (proven by a test).

---

## ✅ Phase 9 — Read models, reporting & caching (CQRS read side)

**What you'll learn**
- **Async projections** to read-optimized tables; **Dapper** for fast reporting SQL.
- Tenant dashboards (ticket stats, SLA compliance, usage & spend).
- Caching with **Redis + HybridCache** — *with a graceful fallback when the cache is down* (degrade to source, don't 500).

**Steps**
1. Build read models for dashboards from desk + ledger projections.
2. Use Dapper for the heavy reporting queries; keep them out of the write model.
3. Add Redis/HybridCache on hot reads with sane TTLs and a **fail-open** policy.
4. Pull Redis mid-request and prove reads still serve from source.
5. Test cache behavior (hit/miss/evict) and the degradation path. Commit; merge.

**Definition of Done**
- Dashboards served from read models/cache; a cache outage degrades gracefully instead of taking the endpoint down.

---

## ✅ Phase 10 — Resilience + API maturity

**What you'll learn**
- **Polly / `Microsoft.Extensions.Resilience`**: retries, circuit breakers, and **timeouts on every outbound call** — with **business errors excluded** from tripping the breaker.
- API hardening: versioning, pagination with a **max page size**, the built-in **rate limiter** (distributed via Redis), **idempotency keys** on mutating endpoints, `ProblemDetails` everywhere, OpenAPI + Scalar UI.

**Steps**
1. Add resilience pipelines to outbound calls (payment mock, inter-context HTTP if any): timeout + retry (retryable only) + circuit breaker that ignores 4xx/business errors.
2. Add API versioning + OpenAPI (`Microsoft.AspNetCore.OpenApi`) + Scalar.
3. Enforce max page size; standardize a paged response envelope.
4. Add the ASP.NET Core rate limiter, backed by Redis for multi-instance correctness.
5. Add idempotency-key support to money-moving and ticket-create endpoints.
6. Test timeout/breaker behavior and rate-limit responses. Commit; merge.

**Definition of Done**
- Every outbound call is bounded by a timeout; breakers ignore business errors; APIs are versioned, safely paginated, rate-limited, and idempotent on writes.

---

## ✅ Phase 11 — Testing strategy, done right

**What you'll learn**
- The test pyramid in .NET: unit (xUnit + NSubstitute + Shouldly), **integration on real containers** (Testcontainers: Postgres + RabbitMQ), HTTP (`WebApplicationFactory`).
- Testing the things your last project didn't: **migrations**, **concurrency/idempotency**, **event contracts**, **architecture rules**, and a **load test** on the ledger.

**Steps**
1. Build a Testcontainers fixture (real Postgres + RabbitMQ) shared across the integration suite — no in-memory shortcuts.
2. Add `WebApplicationFactory` end-to-end tests through the real pipeline (auth, tenancy, handlers).
3. **Run the actual EF/Marten migrations in tests** (so prod schema is validated).
4. Add concurrency + idempotency tests for the ledger (parallel top-ups) and metering (duplicate events).
5. Add **contract tests** asserting producer payloads match consumer expectations (so a renamed field fails CI).
6. Keep the NetArchTest suite green; add Verify snapshot tests for projections; NBomber load test the top-up path.
7. Coverage via Coverlet — but review **risk coverage**, not just the %. Commit; merge.

**Definition of Done**
- A real-container integration suite is green; idempotency/concurrency and event contracts are proven by tests; migrations run in CI; architecture rules enforced.

---

## ✅ Phase 12 — Observability (OpenTelemetry + Aspire)

**What you'll learn**
- **OpenTelemetry**: distributed tracing, metrics, and structured logs with correlation across contexts.
- Business metrics (SLA breaches, ledger postings, wallet balances), proper **health checks** (liveness vs readiness), and alerting.

**Steps**
1. Add the OTel SDK; export traces to Jaeger/Tempo, metrics to Prometheus, logs via Serilog.
2. Instrument a top-up so a **single trace** spans Desk → Metering → Billing.
3. Add custom metrics + a Grafana dashboard (SLA compliance, charge throughput, DLQ depth).
4. Add liveness/readiness endpoints that reflect real dependencies.
5. Add alerts (e.g. DLQ depth > 0, ledger projection lag). Commit; merge.

**Definition of Done**
- You can follow one wallet top-up across all contexts in a single distributed trace; dashboards + alerts are live.

---

## ✅ Phase 13 — Containerization hardening + full-stack compose

> The Docker baseline already exists from **Phase 1**. This phase *hardens and completes* it.

**What you'll learn**
- .NET's **built-in container publish** (`dotnet publish /t:PublishContainer`) — image building without a Dockerfile — vs. the hand-written multi-stage Dockerfile; when to use which.
- Hardening: chiseled/distroless runtime, **pinned digests**, image scanning, smallest viable image.
- A **full** `docker-compose.yml` (all app services + infra) alongside the Aspire AppHost.

**Steps**
1. Add a Dockerfile per deployable (the monolith Api now; the Ledger later) and/or switch to SDK container publish; keep non-root + pin digests.
2. Extend `docker-compose.yml` so the whole platform — app services *and* infra — runs with one `up` (mirrors your other repos).
3. Flesh out the Aspire AppHost so the platform also starts via Aspire with service discovery + telemetry.
4. Keep all secrets in env/user-secrets; add a CI secret-scanner that fails on any committed secret.
5. Commit; merge.

**Definition of Done**
- `docker compose up` runs the entire platform (app + infra); `dotnet run` on the AppHost does the same with the dashboard.
- Images are non-root + pinned; zero secrets in the repo (enforced in CI).

---

## ✅ Phase 14 — Kubernetes + CI/CD with security gates

**What you'll learn**
- K8s for .NET (Helm, or **Aspir8** to generate manifests from Aspire): probes, resource requests/limits, HPA, and **secrets via Sealed Secrets / External Secrets** (never committed).
- A CI/CD pipeline with **security as a first-class gate** and a **CD that actually deploys**.

**Steps**
1. Generate/author K8s manifests (Helm or Aspir8); set probes, requests/limits, HPA.
2. Manage secrets with Sealed Secrets or External Secrets — nothing base64'd into git.
3. GitHub Actions CI: build + Testcontainers tests + coverage gate + **CodeQL (SAST)** + **Trivy (image scan)** + dependency scan.
4. CD: on merge, build/push images **and deploy** with a real rollout (k8s or Azure Container Apps), image tags pinned to the commit SHA.
5. Verify a zero-downtime rolling update. Commit; merge.

**Definition of Done**
- Green pipeline with security gates; merge → deploy → rolling update with no downtime; secrets never in VCS; pushed images are what the cluster actually runs.

---

## ✅ Phase 15 — (Stretch) Extract the Ledger service + cloud

**What you'll learn**
- Cashing in the modular monolith: extract the **Billing & Ledger** context into its own deployable service along the seam you built (strangler approach).
- Cloud realities: managed Postgres, a managed broker (Azure Service Bus / Amazon MQ), **Key Vault** for secrets, cost/perf.

**Steps**
1. Split Billing & Ledger into its own service; it communicates only via the message bus + a thin API.
2. Swap the in-proc transport for the real broker across the process boundary; keep the outbox.
3. Deploy to a cloud (e.g. Azure Container Apps) with managed Postgres + Service Bus + Key Vault.
4. Re-run the resilience/observability tests across the network boundary. Commit; merge.

**Definition of Done**
- The ledger runs as an independent service; the rest of the platform is unchanged; everything still traces, retries, and reconciles across the new boundary.

---

## 🔁 Lessons from the Java platform, applied here

You just reviewed your Spring Boot platform. This roadmap is designed so you **fix each of those gaps by learning the right pattern**, not by patching:

| Java platform gap | Where Servio gets it right |
|---|---|
| Only one service validated auth; gateway had none | Phase 2 — tenant-aware auth + policies from the start; isolation proven by test |
| JWT secret + DB creds committed as defaults | Phases 2/13/14 — user-secrets → Key Vault, secret-scanner in CI, nothing in git |
| Dual-write (DB commit ≠ event publish), no outbox | Phase 6 — transactional outbox is the backbone, not an afterthought |
| Payment could double-charge; no idempotency key | Phases 8/10 — idempotency keys + DB uniqueness + exactly-once postings |
| Saga compensation not idempotent | Phases 6/8 — idempotent consumers + saga with real compensation |
| DLT was write-only; retries never fired | Phase 6 — DLQ has a consumer + alert + replay; retries actually run |
| Forked event contracts, no schema check | Phase 11 — contract tests fail CI when a payload drifts |
| Flyway migrations never validated in tests | Phase 11 — migrations run in the integration suite |
| Redis down → whole service 500s | Phase 9 — cache fails open to source |
| No timeouts; breaker tripped on business 4xx | Phase 10 — timeouts everywhere; breakers ignore business errors |
| Containers ran as root; CD deployed nothing; no scanning | Phases 13/14 — non-root images, real deploy, CodeQL + Trivy gates |

---

## 🏁 End Result

After these phases you'll have:
- ✅ A **distinctive** multi-tenant SaaS with an **auditable, event-sourced billing ledger** — a genuine architect-grade portfolio piece.
- ✅ Working command of modern .NET 10: Minimal APIs, EF Core, Marten, Wolverine, OpenTelemetry, Aspire, Testcontainers.
- ✅ Lived experience with the decisions that define the senior/architect role — **strong vs eventual consistency, surgical event sourcing, outbox/idempotency/sagas, and modular-monolith-then-extract**.
- ✅ A clean, security-gated CI/CD pipeline that actually deploys, with secrets done right.

---

## 📌 Rules We Follow

1. **One phase at a time** — never move on until the current phase builds, tests green, and is committed.
2. **Branch per phase** (`phase-N`), small commits per step; the history tells the story.
3. **Test as you build**, and test the **risk areas** (concurrency, idempotency, money, contracts) — not just the coverage %.
4. **No secrets in git. Ever.** user-secrets in dev, a secrets manager in prod, scanner in CI.
5. **Write an ADR** for every significant decision (why modular monolith, why ES only on the ledger, which isolation strategy). Architects are judged on *why*, not just *what*.
6. **Names communicate intent; no narrating comments** — keep this codebase comment-light and self-explaining.
7. **Make it work, make it right, make it fast — in that order.**
