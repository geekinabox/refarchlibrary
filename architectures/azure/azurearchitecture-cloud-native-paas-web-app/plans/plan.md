
## 7. TECHNICAL BASELINE [STUBBED — FOR CHECKPOINT 1: POST-PLANNING]

> **Lifecycle Note:** This section is stubbed during the Intent phase. It will be populated upon conclusion of the Kilo Code Planning phase prior to code execution.

- **Status:** Pending Kilo Code Planning
- **Concrete Technology Stack:** *[To be populated: runtime and framework versions, Azure SDK package versions, ORM/data-access library, IaC tool and provider versions]*
- **Contracts & Schemas:** *[To be populated: OpenAPI 3.1 specification or GraphQL SDL, CloudEvents 1.0 domain event schemas, datastore entity models, Cosmos partition key declaration or SQL migration baseline]*
- **Monorepo Topology:** *[To be populated: directory layout, module boundaries, shared contract package, IaC module structure, pipeline definitions]*
- **Open Decisions Carried Into Planning:**
  - Datastore selection — Cosmos DB vs. Azure SQL Hyperscale (§4.2 matrix)
  - Broker selection — Event Grid, Service Bus, or both (§2 extension points)
  - Region set, write topology, and data residency constraints
  - Cosmos partition key strategy (irreversible — must be fixed before build)
  - Whether Application Gateway and/or API Management are in scope
  - Concrete autoscale thresholds, cooldowns, probe intervals, and rate-limit values

---

## 8. AS-BUILT REALITIES & DECISION LOG [STUBBED — FOR CHECKPOINT 2: POST-BUILD]

> **Lifecycle Note:** This section is stubbed during the Intent phase. It will be populated upon conclusion of the execution phase to reflect runtime adjustments and record Architectural Decision Records (ADRs).

- **Status:** Pending Build Execution
- **As-Built Runtime Adjustments:** *[To be populated: environment variables, observed autoscale thresholds, actual retry counts and backoff windows, provisioned RU/s bands, connection pool sizes, measured request timeouts]*
- **Architectural Decision Records (ADRs):**
  - *ADR-001:* [Title — Decision / Divergence from initial intent and reasoning]