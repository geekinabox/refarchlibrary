================================================================================
# CLOUD-NATIVE PAAS WEB APP & ELASTIC MULTI-REGION DATA PATTERN: ARCHITECTURE SPECIFICATION
================================================================================

## 1. DOCUMENT METADATA & LIFECYCLE STATUS

| Field | Value |
|---|---|
| **Lifecycle Phase** | INTENT (Initial Blueprint Draft) |
| **Target Platform** | Azure |
| **Primary Pattern** | Cloud-Native PaaS Web App + Elastic Multi-Region Data |
| **Archetype ID** | Archetype 2 |
| **Document Version** | 0.1.0-intent |
| **Generated (UTC)** | 2026-08-01T20:27:16Z |
| **Next Lifecycle Checkpoint** | Checkpoint 1 (Post-Planning Baseline) |
| **Planning Toolchain** | Kilo Code Planning Phase |

---

## 2. EXECUTIVE SUMMARY & BLUEPRINT SCOPE

### High-Level Purpose

This blueprint defines a globally-distributed, active-active enterprise web application pattern built entirely on Azure managed PaaS primitives. It targets workloads where **read/write latency at the regional edge**, **elastic response to unpredictable load**, and **minimal infrastructure operations burden** are the dominant architectural drivers.

The pattern deliberately excludes IaaS and node-managed orchestration (AKS, VMSS). Every tier — ingress, compute, messaging, persistence, cache — is a first-party managed service with a platform-owned control plane. The strategic value proposition is a **near-zero infrastructure operations footprint** traded against reduced runtime configurability.

### Problem Solved

| Friction Point | Resolution in Pattern |
|---|---|
| Cross-continent read latency against a single-region primary database | Cosmos DB multi-region write replication places a writable replica in every serving region |
| Manual capacity planning and slow scale response under bursty portal traffic | App Service autoscale rules on CPU/memory thresholds with pre-warmed instance floor |
| Synchronous coupling between the request path and downstream enterprise systems | Domain events published to Event Grid / Service Bus; request path terminates at persistence |
| Session state pinning instances and blocking horizontal scale | Externalized session/token state in Azure Cache for Redis; App Service instances remain stateless |
| Regional failure requiring manual DNS cutover and RTO measured in hours | Front Door health-probe-driven automatic origin failover with sub-minute detection |
| Operational overhead of patching, node lifecycle, and cluster upgrades | Fully managed PaaS control planes across all tiers |

### Reusability & Modularity Matrix

#### Fixed Invariants — Non-negotiable pattern rules

> These constraints define the archetype. An implementation that violates any of them is a different pattern and must not claim conformance to this blueprint.

| # | Invariant | Rationale |
|---|---|---|
| **INV-1** | All public ingress traverses Azure Front Door. Origins are never directly internet-reachable. | Single enforcement point for WAF, TLS, and global routing; prevents origin-bypass attacks. |
| **INV-2** | Compute tier is stateless. No session affinity (ARR cookies disabled), no local disk persistence. | Precondition for horizontal autoscale and instant instance replacement. |
| **INV-3** | Session, token, and ephemeral state live exclusively in Azure Cache for Redis. | Externalized state is what makes INV-2 achievable. |
| **INV-4** | Cross-system integration is asynchronous and event-mediated. The synchronous request path terminates at the primary datastore. | Bounds request-path latency and blast radius to services under this blueprint's control. |
| **INV-5** | The data tier is multi-region with a defined write topology and an explicit conflict-resolution policy. | Regional read/write latency is the archetype's core promise. |
| **INV-6** | Service-to-service authentication uses Managed Identity. No connection strings, keys, or secrets in application configuration. | Eliminates the most common credential-leak vector; secrets live only in Key Vault as references. |
| **INV-7** | Every deployment targets a staging slot and reaches production via slot swap. | Warm-up before traffic exposure; instant rollback path. |
| **INV-8** | Infrastructure is declared as code (Bicep or Terraform). No portal-authored production resources. | Reproducibility across regions and environments is a hard requirement for multi-region parity. |

#### Flexibility & Extension Points — Swappable per implementation

| Extension Point | Options | Selection Criteria |
|---|---|---|
| **Primary datastore** | Cosmos DB (NoSQL API) **or** Azure SQL Database Hyperscale | Cosmos DB when partition-scoped access dominates and eventual consistency across regions is tolerable. Azure SQL Hyperscale when multi-entity ACID transactions, complex joins, or existing relational schemas are non-negotiable. See §4 decision matrix. |
| **Messaging broker** | Event Grid (fan-out notification) **or** Service Bus (ordered, transactional, session-aware) | Event Grid for lightweight pub/sub with many independent subscribers. Service Bus where FIFO ordering, sessions, duplicate detection, or transactional outbox semantics are required. Both may coexist. |
| **API surface** | REST (OpenAPI 3.1) **or** GraphQL | Client-shaping needs and existing enterprise API governance posture. |
| **Compute packaging** | Container image (ACR) **or** runtime-native code deployment (.NET / Node / Java / Python) | Container when build reproducibility and non-standard runtime deps matter; runtime-native for faster cold deploy and simpler pipelines. |
| **Layer-7 ingress composition** | Front Door alone **or** Front Door → Application Gateway (regional) | Add Application Gateway when regional path-based routing, mTLS termination, or private-VNet origin isolation is required beyond Front Door Premium's private-link support. |
| **API management layer** | Optional Azure API Management between Front Door and App Service | Insert when external developer onboarding, subscription keys, monetization, or per-consumer quota policy is in scope. |
| **Identity provider** | Entra ID, Entra External ID (B2C), or federated enterprise IdP | Consumer-facing vs. workforce-facing portal. |
| **Event payload schemas** | Per-implementation, registered in the schema registry | Defined at Checkpoint 1. |
| **Region set & write topology** | Per-implementation region pairs; single-write or multi-write | Data residency obligations and measured cross-region write conflict rate. |

### Out of Scope

- Batch or long-running compute (>230s request duration) — delegate to Container Apps Jobs or Durable Functions.
- Analytical query workloads — route via Cosmos DB Analytical Store / Synapse Link; not served from the transactional tier.
- Stateful workloads requiring local persistent volumes.

---

## 3. ARCHITECTURAL BOUNDARIES & DATA FLOW

### End-to-End Execution Sequence

1. **DNS resolution.** Client resolves the apex/subdomain via Azure DNS to the Front Door anycast endpoint. The nearest Microsoft edge PoP accepts the connection.
2. **TLS termination at edge.** Front Door terminates TLS 1.2+ using a managed certificate. HTTP/2 and HTTP/3 negotiated where the client supports them.
3. **WAF evaluation.** The Front Door WAF policy evaluates the request against the Microsoft Default Rule Set plus custom rules (geo-filtering, per-IP rate limits, bot protection). Blocked requests terminate here with a 403 and a WAF log entry.
4. **Caching decision.** Static assets and cacheable GET responses matching route rules are served from the edge cache. Cache-miss and all non-idempotent requests proceed to origin selection.
5. **Origin selection.** Front Door selects a healthy origin from the origin group using latency-based routing weighted by health probe state. Probes run against `/health/ready` at a fixed interval; origins failing the sample threshold are ejected from rotation.
6. **Origin transport.** The request travels to the regional App Service over the Microsoft backbone. Origin access is restricted to Front Door via the `X-Azure-FDID` header check plus service-tag/private-endpoint network restriction (INV-1).
7. **Authentication & authorization.** The App Service validates the bearer token (JWKS-cached signing keys), resolves tenant/role claims, and rejects unauthenticated requests before any application logic executes.
8. **Session hydration.** Session context is read from Azure Cache for Redis using the session identifier claim. Cache miss triggers reconstruction from the datastore or a re-authentication challenge, never instance-local state (INV-2, INV-3).
9. **Business logic execution.** The API handler executes domain logic against the primary datastore. Reads and writes target the **local regional replica**; the SDK is configured with a preferred-region list ordered by proximity.
10. **Transactional persistence.** The write commits to the regional replica. Cosmos DB: durable at local-region quorum, then replicated asynchronously. Azure SQL Hyperscale: committed at the primary, page servers replicate to secondaries.
11. **Domain event publication.** Post-commit, the service publishes a domain event to Event Grid / Service Bus using the transactional outbox pattern — the event record is written in the same transaction as the state change and relayed by a dispatcher, guaranteeing at-least-once delivery without dual-write inconsistency.
12. **Synchronous response.** The API returns to Front Door and out to the client. The request path is now complete; nothing downstream blocks it (INV-4).
13. **Asynchronous fan-out.** Subscribers (Functions, Logic Apps, downstream enterprise systems, integration workers) consume the event independently. Handler failures retry with exponential backoff and land in a dead-letter destination on exhaustion.
14. **Cross-region convergence.** Cosmos DB replicates the write to all configured regions; conflicts resolve by the configured policy (LWW on a monotonic property, or a custom stored-procedure resolver). Azure SQL Hyperscale propagates to named replicas serving read-only regional traffic.
15. **Telemetry.** Every hop emits structured, correlated telemetry — Front Door access logs, App Service Application Insights traces, Cosmos DB diagnostic logs, Service Bus metrics — joined on a W3C `traceparent` propagated from the edge.

### Component Boundary Rationale

| Boundary | Responsibility | Explicitly NOT Responsible For |
|---|---|---|
| **Edge (Front Door / App Gateway)** | Global anycast entry, TLS, WAF, DDoS, edge cache, latency routing, origin health ejection | Business logic, authorization decisions, request body transformation |
| **Compute (App Service, Linux)** | Request handling, authN/authZ enforcement, domain logic, transaction orchestration, event publication | Session storage, long-running work, cross-system orchestration, scheduled jobs |
| **Cache (Redis)** | Session state, token/JWKS cache, idempotency keys, distributed locks, hot read-through | System of record. All cached data must be reconstructible from the datastore. |
| **Messaging (Event Grid / Service Bus)** | Durable async transport, subscriber fan-out, retry and dead-lettering, decoupling boundary | Business logic, request-path participation, transformation |
| **Data (Cosmos DB / SQL Hyperscale)** | System of record, transactional integrity, geo-replication, conflict resolution, PITR | Analytical scan workloads, message queueing, session state |

#### Why PaaS App Service rather than AKS or Container Apps

The archetype's stated driver is *low operational overhead*. App Service exposes the narrowest operational surface of the three: no node pools, no cluster version lifecycle, no ingress controller to operate, no service mesh. The cost is reduced control — no arbitrary sidecars, no custom networking topology, a hard request timeout, and coarser scaling granularity than KEDA. For the enterprise-portal domain this trade is favorable: the workload is request/response HTTP with predictable resource shape. Workloads needing event-driven scale-to-zero, per-queue-depth scaling, or sidecar patterns should select a different archetype rather than force-fit this one.

#### Why the edge is a separate tier from regional ingress

Front Door operates at anycast global scope; Application Gateway operates within a single region and VNet. Collapsing them means either forfeiting global routing or terminating global traffic in one region. Keeping them distinct allows regional implementations to add Application Gateway only where VNet-internal L7 routing or mTLS is genuinely required, without altering the global contract.

#### Why events are published post-commit via an outbox

Publishing before commit risks emitting events for transactions that later roll back. Publishing after commit without an outbox risks a lost event if the process dies between commit and publish. The outbox makes the state change and the event intent atomic, moving the delivery guarantee to at-least-once — which forces subscribers to be idempotent, an explicit and accepted constraint of this pattern.

#### Why session state is externalized rather than sticky

Session affinity would make instance replacement user-visible and would skew load distribution under autoscale, blunting the elasticity the archetype exists to provide. Redis externalization costs one network round trip (sub-millisecond in-region) and buys free instance mobility.

---

## 4. TECHNICAL SPECIFICATION & COMPONENT DESIGN

### 4.1 Target Services & Configuration Rationale

| Layer | Service | Baseline SKU/Tier | Configuration Rationale |
|---|---|---|---|
| Global ingress | Azure Front Door | Premium | Premium is required for managed private-link origins, Microsoft-managed DRS WAF rules, and bot protection. Standard cannot satisfy INV-1's private-origin requirement. |
| Regional L7 (optional) | Application Gateway v2 | WAF_v2 | Added only when VNet-internal path routing or mTLS termination is in scope. |
| Compute | App Service (Linux) | Premium v3 P1v3+ | Premium v3 provides VNet integration, private endpoints, deployment slots, and zone redundancy. Standard tier lacks private endpoint support and cannot satisfy INV-1. |
| Compute plan | App Service Plan | Zone-redundant, min 3 instances | Zone redundancy requires ≥3 instances; this is also the availability floor for a production origin. |
| Registry | Azure Container Registry | Premium | Geo-replication to each serving region avoids cross-region image pull during regional scale-out. |
| Session/cache | Azure Cache for Redis | Standard C1+ / Enterprise | Standard for single-region session cache. Enterprise (with active geo-replication) only when session continuity must survive regional failover. |
| Messaging — notification | Event Grid | Standard | Push-based fan-out, per-subscriber filters, native dead-lettering to Blob Storage. |
| Messaging — transactional | Service Bus | Premium | Premium provides resource isolation, private endpoints, and geo-DR pairing. Sessions and duplicate detection require Standard+; Premium required for INV-1 network posture. |
| Data — NoSQL option | Cosmos DB (NoSQL API) | Autoscale RU/s, multi-region write | Multi-region write is the only configuration delivering single-digit-ms local writes globally. |
| Data — relational option | Azure SQL Database Hyperscale | Gen5, ≥2 HA replicas | Hyperscale decouples compute from page-server storage, enabling rapid scale and fast named-replica provisioning. |
| Secrets | Azure Key Vault | Standard, RBAC, purge protection | Key Vault references in App Service configuration; no secret material in app settings (INV-6). |
| Identity | Entra ID + Managed Identity | User-assigned MI | User-assigned identity survives slot swaps and is assignable across regional instances with a single RBAC grant set. |
| Observability | Application Insights + Log Analytics | Workspace-based | Workspace-based App Insights allows a single cross-region query surface and unified retention policy. |
| IaC | Bicep or Terraform | — | Region set is a module parameter; regional parity is enforced by construction (INV-8). |

### 4.2 Datastore Selection Matrix

| Dimension | Cosmos DB (NoSQL) | Azure SQL Hyperscale |
|---|---|---|
| Write topology | Multi-region write (active-active) | Single write region; read-only named replicas elsewhere |
| Local write latency | Single-digit ms in every region | Low in-region; cross-region writes incur WAN RTT |
| Transactional scope | Single logical partition (batch/TX) | Full multi-table ACID |
| Consistency model | Five tunable levels; **Session** is the pattern default | Strong within the primary |
| Conflict handling | LWW or custom resolver required | N/A — single writer |
| Query surface | Partition-key-anchored; cross-partition queries expensive | Full T-SQL, joins, window functions |
| Scaling lever | Autoscale RU/s per container | vCore scale + named replicas |
| Schema evolution | Schema-on-read | Migration-managed |
| Select when | Partition-scoped access dominates; global write locality is the priority | Relational integrity across entities is mandatory; existing schema/reporting estate |

> **Consistency default:** Session consistency. It guarantees read-your-writes and monotonic reads within a session token while preserving multi-region write latency. Strong consistency is incompatible with multi-region write and must not be selected without downgrading the topology — an explicit ADR is required if an implementation does so.

> **Partition key discipline:** For Cosmos DB implementations, the partition key must be selected such that (a) cardinality exceeds expected physical partition count by at least an order of magnitude, (b) no single logical partition approaches the 20 GB ceiling, and (c) the dominant read path is partition-scoped. Partition key choice is irreversible without a container migration and must be recorded at Checkpoint 1.

### 4.3 Resilience, Backpressure & Failure Modes

#### Failure mode analysis

| Failure | Detection | Automatic Response | Residual Risk |
|---|---|---|---|
| Single App Service instance unhealthy | Front Door health probe + App Service health check path | Instance ejected from rotation; platform replaces it | Brief elevated latency on surviving instances |
| Availability zone loss | Platform-internal | Zone-redundant plan redistributes across surviving zones | Capacity reduction until scale-out completes |
| Full region loss | Front Door probe failure threshold | All traffic shifts to remaining origins within probe detection window | In-flight requests fail; Cosmos writes not yet replicated may be lost (bounded by RPO) |
| Redis unavailable | Client connection failure / circuit breaker | Circuit opens; degraded mode re-authenticates rather than serving stale/incorrect session | Users experience re-login; throughput drops |
| Datastore throttling (429) | SDK-surfaced status | SDK retry honoring `x-ms-retry-after-ms`; autoscale RU raises ceiling | Sustained overage beyond max RU/s surfaces as client-visible 429 |
| Downstream subscriber failure | Delivery attempt failure | Broker-managed exponential retry, then dead-letter | Event delayed; requires operational drain of DLQ |
| Poison message | Delivery-count threshold | Dead-lettered after max delivery count | Requires manual or automated remediation |
| Traffic spike beyond scale rate | Autoscale metric breach | Scale-out at configured rate; edge rate limiting sheds excess | Scale-out lag (minutes) — mitigated by instance floor and pre-warming |

#### Backpressure and rate limiting

| Control | Placement | Baseline |
|---|---|---|
| Edge rate limit | Front Door WAF custom rule | Per-client-IP threshold over a 1-minute window; tune per implementation |
| Per-consumer quota | API Management (when present) | Subscription-scoped rate + quota policy |
| Concurrency bound | App Service | Max concurrent requests capped below the point of thread-pool exhaustion |
| Broker buffering | Service Bus / Event Grid | Queue depth is the shock absorber between burst ingress and downstream capacity |
| Datastore throttling | Cosmos DB autoscale ceiling | Max RU/s acts as the hard cost and load ceiling |

#### Retry and circuit-breaker policy

| Dependency | Retry | Circuit Breaker | Timeout |
|---|---|---|---|
| Cosmos DB / SQL | SDK-native, honoring server retry-after | Open after consecutive failure threshold | Well under the App Service request ceiling |
| Redis | Bounded exponential with jitter, low attempt count | Open aggressively — degrade rather than queue | Aggressively short; cache must never dominate request latency |
| Service Bus / Event Grid publish | Exponential with jitter; outbox retains unpublished events | Open on sustained broker failure; outbox drains on recovery | Short — publish is post-commit and must not extend the response |
| Downstream HTTP | Exponential with jitter; retry idempotent verbs only | Per-dependency bulkhead isolation | Per-dependency budget |

> **Universal rules:** every retry uses jitter (no synchronized retry storms); every retried operation is idempotent or idempotency-keyed via Redis; every subscriber is idempotent because delivery is at-least-once (§3, step 11); every dead-letter destination has an owner, an alert, and a documented drain procedure defined at Checkpoint 1.

#### Dead-letter topology

| Source | Destination | Trigger |
|---|---|---|
| Event Grid subscription | Blob Storage dead-letter container | Retry window expiry or non-retryable response |
| Service Bus queue/subscription | Native `$DeadLetterQueue` | Max delivery count, TTL expiry, or explicit dead-letter |
| Outbox dispatcher | Poison table/container | Repeated publish failure beyond threshold |

### 4.4 Scaling & Cost Levers

#### Scaling drivers

| Tier | Trigger | Direction | Notes |
|---|---|---|---|
| App Service | CPU % / memory % / HTTP queue length over a rolling window | Out and in, asymmetric | Scale-out aggressive, scale-in conservative to avoid oscillation; cooldown enforced |
| App Service | Scheduled profile | Out | Pre-scale ahead of known business-hour ramp rather than reacting to it |
| Cosmos DB | Autoscale RU/s | 10× band between floor and ceiling | Scales instantly; billed against the ceiling only when consumed |
| SQL Hyperscale | vCore scale / named replica count | Manual or automated | Read replicas absorb regional read traffic |
| Redis | Tier/shard scale | Manual | Sized to session working set, not request rate |
| Front Door | Platform-managed | — | No capacity management by the implementation |

#### Cost profile and levers

> **Scale-to-zero is not available in this archetype.** App Service Premium v3 with a zone-redundant three-instance floor establishes a fixed monthly baseline per region. This is the explicit cost of always-warm, low-latency ingress. Workloads with genuinely intermittent traffic and tolerance for cold start are a poor fit and should be routed to a serverless archetype.

| Lever | Mechanism | Trade-off |
|---|---|---|
| Instance floor | Lower minimum instance count in non-production | Reduced burst headroom; below 3 forfeits zone redundancy |
| Region count | Serve from fewer regions | Direct linear saving on compute + replicated RU/s; increases latency for excluded geographies |
| Cosmos write topology | Single-region write instead of multi-region | Roughly halves RU cost; forfeits INV-5's local-write guarantee — requires an ADR |
| Autoscale RU band | Narrow the max/min RU ratio | Tighter cost ceiling; risk of 429 under unmodeled spikes |
| Reserved capacity | 1- or 3-year reservations on App Service and Cosmos DB | Material discount on the predictable baseline; commitment risk |
| Edge caching | Aggressive cache rules on static and cacheable GETs | Fewer origin requests, lower compute and RU cost; stale-content risk demands a purge strategy |
| Log volume | Sampling and per-table retention tiers | Telemetry is a top-three cost line at scale; sampling reduces trace fidelity |
| Non-production posture | Lower SKUs, single region, no zone redundancy | Environment drift from production — mitigated by parameterized IaC (INV-8) |

#### Baseline SLO targets

| Metric | Target | Measured At |
|---|---|---|
| Availability (global) | 99.95% | Front Door endpoint |
| API latency p95 (in-region) | < 300 ms | App Service server-side |
| API latency p99 (in-region) | < 800 ms | App Service server-side |
| Regional failover detection | < 60 s | Front Door probe |
| Event delivery p95 (post-commit) | < 5 s | Subscriber ingestion |
| DLQ depth | 0 sustained | Broker metric, alerting |

> Concrete numeric thresholds, autoscale rule values, cooldown windows, and probe intervals are implementation-specific and are fixed at Checkpoint 1.

---

## 5. DIAGRAM AS CODE (Python `diagrams` library)

> **Prerequisites:** `pip install diagrams` and a local Graphviz installation (`brew install graphviz` / `apt-get install graphviz`).
> **Execution:** `python architecture_diagram.py` → emits `azure_paas_multiregion_blueprint.png`.

```python
#!/usr/bin/env python3
"""
Archetype 2 — Cloud-Native PaaS Web App & Elastic Multi-Region Data Pattern (Azure)
Lifecycle Phase: INTENT (v0.1.0-intent)

Renders the end-to-end topology: global edge -> regional stateless PaaS compute
-> async messaging fan-out -> geo-replicated data tier, with cross-cutting
identity, secrets, and observability planes.
"""

from diagrams import Cluster, Diagram, Edge
from diagrams.azure.compute import ContainerRegistries
from diagrams.azure.database import CacheForRedis, CosmosDb, SQLDatabases
from diagrams.azure.devops import ApplicationInsights, Pipelines
from diagrams.azure.identity import ActiveDirectory, ManagedIdentities
from diagrams.azure.integration import EventGridDomains, ServiceBus
from diagrams.azure.network import ApplicationGateway, DNSZones, FrontDoors
from diagrams.azure.security import KeyVaults
from diagrams.azure.storage import BlobStorage
from diagrams.azure.web import AppServices
from diagrams.onprem.client import Users

GRAPH_ATTR = {
    "fontsize": "26",
    "bgcolor": "white",
    "splines": "spline",
    "pad": "0.6",
    "nodesep": "0.7",
    "ranksep": "1.1",
}

with Diagram(
    "Archetype 2 — Cloud-Native PaaS Web App & Elastic Multi-Region Data (Azure)",
    filename="azure_paas_multiregion_blueprint",
    show=False,
    direction="LR",
    graph_attr=GRAPH_ATTR,
):

    clients = Users("Global Clients\n(Web / Mobile / Partner)")

    # ---------------------------------------------------------------- EDGE ---
    with Cluster("Global Edge Tier (Anycast)"):
        dns = DNSZones("Azure DNS")
        front_door = FrontDoors("Front Door Premium\nTLS · WAF · Cache\nLatency Routing")
        dns >> Edge(color="darkgreen") >> front_door

    # ------------------------------------------------ CROSS-CUTTING PLANES ---
    with Cluster("Platform Services (Cross-Cutting)"):
        entra = ActiveDirectory("Entra ID\nOIDC / JWT")
        identity = ManagedIdentities("User-Assigned\nManaged Identity")
        vault = KeyVaults("Key Vault\n(references only)")
        acr = ContainerRegistries("ACR Premium\ngeo-replicated")
        pipeline = Pipelines("CI/CD\nSlot Swap Deploy")
        insights = ApplicationInsights("App Insights\n+ Log Analytics")

    regional_apps = []

    # ------------------------------------------------------- REGION: PRIMARY -
    with Cluster("Region A — Primary (Zone-Redundant)"):
        agw_a = ApplicationGateway("App Gateway v2\n(optional, VNet L7)")

        with Cluster("Stateless Compute — App Service Plan P1v3"):
            app_a = AppServices("Linux App Service\nREST / GraphQL API\nAutoscale: CPU / Mem")

        redis_a = CacheForRedis("Cache for Redis\nSession · Tokens\nIdempotency Keys")

        agw_a >> Edge(color="darkgreen") >> app_a
        app_a >> Edge(color="firebrick", style="dashed", label="session r/w") >> redis_a
        regional_apps.append(app_a)

    # ----------------------------------------------------- REGION: SECONDARY -
    with Cluster("Region B — Active Secondary (Zone-Redundant)"):
        agw_b = ApplicationGateway("App Gateway v2\n(optional, VNet L7)")

        with Cluster("Stateless Compute — App Service Plan P1v3"):
            app_b = AppServices("Linux App Service\nREST / GraphQL API\nAutoscale: CPU / Mem")

        redis_b = CacheForRedis("Cache for Redis\nSession · Tokens\nIdempotency Keys")

        agw_b >> Edge(color="darkgreen") >> app_b
        app_b >> Edge(color="firebrick", style="dashed", label="session r/w") >> redis_b
        regional_apps.append(app_b)

    # ------------------------------------------------------------ MESSAGING -
    with Cluster("Asynchronous Integration Tier"):
        service_bus = ServiceBus("Service Bus Premium\nOrdered · Sessions\nDLQ")
        event_grid = EventGridDomains("Event Grid\nFan-Out Notification")
        dlq_store = BlobStorage("Dead-Letter Store\n(Event Grid DLQ)")

        event_grid >> Edge(color="darkorange", style="dotted", label="undeliverable") >> dlq_store

    # ----------------------------------------------------------- DATA TIER --
    with Cluster("Elastic Multi-Region Data Tier"):
        cosmos = CosmosDb("Cosmos DB (NoSQL)\nMulti-Region WRITE\nSession Consistency\nAutoscale RU/s")
        sql_hs = SQLDatabases("Azure SQL Hyperscale\nALTERNATIVE OPTION\nPrimary + Named Replicas")

        cosmos >> Edge(color="purple", style="bold", label="geo-replication\n(conflict policy)") >> sql_hs

    # ------------------------------------------------------------- WIRING ---
    clients >> Edge(color="darkgreen", label="HTTPS 443") >> dns

    for gw in (agw_a, agw_b):
        front_door >> Edge(
            color="darkgreen", label="latency routing\nX-Azure-FDID + private origin"
        ) >> gw

    for app in regional_apps:
        app >> Edge(color="blue", label="local-region r/w") >> cosmos
        app >> Edge(color="darkorange", label="domain events\n(outbox, post-commit)") >> service_bus
        app >> Edge(color="darkorange", style="dashed") >> event_grid
        app >> Edge(color="gray50", style="dotted") >> insights
        app >> Edge(color="gray50", style="dotted", label="secret refs") >> vault

    entra >> Edge(color="black", style="dashed", label="JWT validation") >> front_door
    identity >> Edge(color="gray50", style="dotted", label="RBAC — no secrets") >> cosmos
    acr >> Edge(color="gray50", style="dotted", label="image pull") >> regional_apps[0]
    pipeline >> Edge(color="gray50", style="dotted", label="staging slot swap") >> regional_apps[0]
    service_bus >> Edge(color="gray50", style="dotted") >> insights
    cosmos >> Edge(color="gray50", style="dotted") >> insights
```

---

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

================================================================================
*End of INTENT specification — v0.1.0-intent*
================================================================================
