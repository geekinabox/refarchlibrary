# Cloud-Native PaaS Web App — Architecture Guide

## 1. Technical Overview & Core Paradigm

### Architectural Pattern

Stateless, event-driven request-path architecture deployed across **active-active multi-region Azure PaaS** services. Every tier from edge to persistence is a first-party managed platform service — no IaaS, no Kubernetes, no node lifecycle management. The pattern guarantees:

- **Stateless compute** — App Service instances hold zero affinity to any request; session state lives in Redis
- **Eventual consistency across regions** — Cosmos DB multi-region write with Session-level consistency
- **Asynchronous fan-out** — post-commit domain events published via transactional outbox pattern
- **Single enforcement edge** — Azure Front Door Premium terminates TLS, evaluates WAF rules, and routes via latency-based origin selection

### Core Tech Stack

| Layer | Technology | Rationale |
|---|---|---|
| **Runtime** | .NET 8.0 LTS on Linux (ASP.NET Core) | Long-term support, AOT-ready, high throughput on App Service Linux |
| **Global ingress** | Azure Front Door Premium | Private-link origins, WAF with DRS 2.1, latency-based routing, edge caching |
| **Compute** | App Service Premium v3 (Linux) | Zone-redundant, VNet integration, deployment slots, no cluster ops |
| **Session cache** | Azure Cache for Redis (Standard C2) | Sub-millisecond in-region reads, externalized state per INV-2 |
| **Primary datastore** | Cosmos DB NoSQL API | Multi-region write, autoscale RU/s, partition-key-scoped access |
| **Messaging — transactional** | Service Bus Premium | Ordered delivery, duplicate detection, sessions, dead-letter queues |
| **Messaging — notification** | Event Grid Standard | Push-based fan-out, per-subscriber filtering |
| **Secrets & identity** | Key Vault + User-Assigned Managed Identity | No connection strings in app config; RBAC-only auth |
| **Observability** | Application Insights + Log Analytics | W3C traceparent correlation across all hops |
| **IaC** | Terraform 1.8 + AzureRM 4.0 | Multi-environment parameterized modules |

### Why This Stack Drives System Design

Every architectural invariant flows from the choice of managed services:

- Cosmos DB's multi-region write API requires partition-key-disciplined access and Session consistency — which forces the `UserProfile` entity model to anchor on `/customerId` and all query paths to be partition-scoped
- App Service's statelessness requirement means Redis is not optional — and Redis failure must degrade gracefully (re-authenticate) rather than fail closed
- Service Bus Premium's resource isolation justifies the transactional outbox pattern: state change and event intent are atomic in Cosmos DB, with the `Contoso.OutboxProcessor` background worker handling dispatch asynchronously
- Front Door Premium's private-link requirement means every downstream Azure resource must have private endpoints provisioned — driving the VNet/subnet topology shared across all regional modules

## 2. End-to-End System Flow

### System Topology

```mermaid
flowchart LR
    subgraph Edge["Global Edge (Azure Front Door Premium)"]
        FD[Front Door<br/>TLS / WAF / DDoS<br/>Latency Routing]
        WAF[WAF Policy<br/>DRS 2.1 + Bot Manager<br/>Rate Limit 300/min/IP]
    end

    subgraph RegionA["Region A — Active Primary"]
        ASP_A[App Service Plan P1v3<br/>Zone-Redundant x3]
        APP_A[Linux Web App<br/>ASP.NET Core 8.0 API]
        REDIS_A[Cache for Redis<br/>Standard C2]
        ACR[(ACR<br/>Geo-Replicated)]
    end

    subgraph RegionB["Region B — Active Secondary"]
        ASP_B[App Service Plan P1v3<br/>Zone-Redundant x3]
        APP_B[Linux Web App<br/>ASP.NET Core 8.0 API]
        REDIS_B[Cache for Redis<br/>Standard C2]
    end

    subgraph Messaging["Async Integration Tier"]
        SB[Service Bus Premium<br/>domain-events queue<br/>outbox queue<br/>integration-handlers topic]
        EG[Event Grid<br/>System Topic]
        DLQ_STORE[(DLQ Blob Storage<br/>30-day retention)]
    end

    subgraph Data["Multi-Region Data Tier"]
        CDB[(Cosmos DB NoSQL<br/>Multi-Region Write<br/>Session Consistency<br/>Autoscale RU/s)]
    end

    subgraph Observability["Cross-Cutting"]
        AI[Application Insights]
        KV[Key Vault<br/>References Only]
        MI[Managed Identity<br/>User-Assigned]
    end

    Client -->|HTTPS| FD
    FD --> WAF
    WAF -->|latency routing| APP_A
    WAF -->|latency routing| APP_B
    APP_A --- REDIS_A
    APP_B --- REDIS_B
    APP_A -->|local r/w| CDB
    APP_B -->|local r/w| CDB
    APP_A -->|domain events| SB
    APP_B -->|domain events| SB
    SB -.->|fan-out| EG
    EG -.->|dead-letter| DLQ_STORE
    SB -.->|dead-letter| DLQ_STORE
    CDB -.->|geo-replication| CDB
    APP_A -.-> AI
    APP_B -.-> AI
    APP_A -.->|secret refs| KV
    APP_B -.->|secret refs| KV
    MI -.->|RBAC| CDB
    MI -.->|RBAC| SB
    MI -.->|RBAC| KV
```

### Request Processing Sequence (Authenticated API Call)

```mermaid
sequenceDiagram
    participant Client
    participant FD as Front Door Premium
    participant AS as App Service (Region A)
    participant Redis as Cache for Redis
    participant CDB as Cosmos DB
    participant SB as Service Bus
    participant OBP as Outbox Processor
    participant EH as Event Handler

    Client->>FD: HTTPS POST /api/profiles
    FD->>FD: TLS termination, WAF evaluation
    FD->>FD: Latency-based origin selection
    FD->>AS: Forward request (X-Azure-FDID validated)
    
    AS->>AS: JWT bearer validation (JWKS cached)
    AS->>Redis: Hydrate session context
    AS->>CDB: Execute domain logic (partition-scoped)
    CDB-->>AS: Write committed (local replica)
    
    AS->>CDB: Write outbox record (same container)
    Note over AS,CDB: Transactional outbox — state change and event intent are atomic
    
    AS-->>FD: HTTP 201 Created
    FD-->>Client: Response
    
    AS->>SB: Publish CloudEvent (post-commit)
    Note over AS,SB: ResilientServiceBusPublisher with Polly retry + circuit breaker
    
    OBP->>CDB: Poll for pending outbox records
    CDB-->>OBP: Pending events batch
    OBP->>SB: Dispatch to outbox queue
    OBP->>CDB: Mark as published
    
    SB->>EH: Deliver domain event
    EH->>EH: Validate against CloudEvent schema
    EH-->>SB: Complete message / Dead-letter if invalid
```

### Health Probe & Failover Sequence

```mermaid
sequenceDiagram
    participant FD as Front Door
    participant AS_A as App Service (Region A)
    participant AS_B as App Service (Region B)

    loop Every 30s
        FD->>AS_A: GET /health/ready
        AS_A-->>FD: 200 OK
        FD->>AS_B: GET /health/ready
        AS_B-->>FD: 200 OK
    end

    Note over AS_A: Region A failure
    FD->>AS_A: Health probe
    FD->>AS_A: Health probe (failing)
    FD->>AS_A: Health probe (failing again)
    
    Note over FD: Threshold breached<br/>(2 of 4 samples)
    FD->>AS_B: Route all traffic to Region B
    AS_B-->>FD: Requests served from secondary
    
    Note over AS_A: Region A restored
    FD->>AS_A: Health probe succeeds
    Note over FD: Traffic rebalanced
```

## 3. Deep-Dive Component Architecture

### 3.1 Solution Structure

```
src/
├── Contoso.WebApp/                  # ASP.NET Core 8.0 Minimal API — primary request handler
│   ├── Program.cs                   # DI wiring, middleware pipeline, service registration
│   ├── Auth/
│   │   └── EntraIdAuthenticationExtensions.cs
│   ├── Data/
│   │   ├── UserProfile.cs           # Entity model (Cosmos DB container "profiles")
│   │   ├── IUserProfileRepository.cs
│   │   ├── CosmosUserProfileRepository.cs
│   │   └── ICosmosClientWrapper.cs  # Abstraction for resilient Cosmos access
│   ├── Health/
│   │   └── ReadyHealthCheck.cs      # GET /health/ready for Front Door probes
│   ├── Messaging/
│   │   ├── IEventPublisher.cs       # Abstraction for event publishing
│   │   └── ServiceBusEventPublisher.cs  # CloudEvents 1.0 → Service Bus
│   ├── Middleware/
│   │   ├── TraceparentPropagationMiddleware.cs  # W3C trace context
│   │   └── StructuredLoggingMiddleware.cs       # Request-scoped structured telemetry
│   ├── Outbox/
│   │   ├── OutboxRecord.cs          # Outbox entity model (Cosmos container "outbox")
│   │   ├── IOutboxRepository.cs
│   │   ├── CosmosOutboxRepository.cs
│   │   └── TransactionalOutbox.cs   # Atomic save+publish with outbox pattern
│   ├── Resilience/
│   │   ├── ResiliencePolicies.cs    # Polly pipelines for Cosmos/Redis/Service Bus
│   │   ├── ResilientCosmosClient.cs
│   │   ├── ResilientRedisSessionStore.cs  # Degrades gracefully on cache failure
│   │   └── ResilientServiceBusPublisher.cs
│   └── Session/
│       └── RedisSessionStore.cs     # Externalized session state (key prefix "session:")
├── Contoso.OutboxProcessor/         # Background worker – polls Cosmos outbox container
│   ├── Program.cs
│   └── OutboxDispatcher.cs
├── Contoso.EventHandlers/           # Background worker – subscribes to Service Bus
│   ├── Program.cs
│   └── ProfileUpdateHandler.cs
├── Contoso.DLQProcessor/            # Background worker – drains dead-letter queues
│   ├── Program.cs
│   └── DLQProcessorService.cs
├── Contoso.SchemaRegistry/          # Shared library – CloudEvent JSON Schema validation
│   └── CloudEventValidator.cs

infrastructure/terraform/
├── modules/
│   ├── app_service/                 # App Service plan + Linux web app + staging slot
│   ├── cosmos/                      # Cosmos DB account + database + containers + private endpoint
│   ├── redis_cache/                 # Azure Cache for Redis + private endpoint
│   ├── front_door/                  # Front Door Premium + WAF + origins + routes
│   ├── dns_zones/                   # Azure DNS zone + alias records
│   ├── service_bus/                 # Service Bus Premium + queues + topic + subscription
│   ├── event_grid/                  # Event Grid system topic + subscriptions
│   ├── key_vault/                   # Key Vault + secrets + private endpoint
│   └── dead_letter_processor/       # DLQ storage + containers + metric alerts
└── environments/
    ├── dev/                         # Single-region (default), all modules wired
    ├── staging/                     # Mirrors prod structure
    └── prod/                        # Multi-region, full WAF enforcement
```

### 3.2 Data Structures & Schemas

**UserProfile** — Cosmos DB container `profiles`, partition key `/customerId`

```json
{
  "id": "d1a4d0cf-7e9d-4fb7-aa5c-1d2a5d0a8b8c",
  "userId": "cust_01HMGX4X9TZ7Q6YTFVFD1K1J1Z",
  "displayName": "Jane Doe",
  "preferences": { "theme": "dark", "language": "en-US" },
  "version": 3,
  "createdAt": "2026-08-05T14:48:00Z",
  "updatedAt": "2026-08-06T09:15:00Z"
}
```

**OutboxRecord** — Cosmos DB container `outbox`, partition key `/aggregateId`

```json
{
  "id": "a1b2c3d4-...",
  "aggregateId": "cust_01HMGX4X9TZ7Q6YTFVFD1K1J1Z",
  "eventType": "com.contoso.user.profile_updated",
  "payload": "{\"specversion\":\"1.0\",\"type\":\"com.contoso.user.profile_updated\",...}",
  "status": "published",
  "retryCount": 0,
  "createdAt": "2026-08-06T09:15:00Z",
  "lastAttemptAt": "2026-08-06T09:15:00Z",
  "ttl": 86400
}
```

**CloudEvent (published to Service Bus)**

```json
{
  "specversion": "1.0",
  "type": "com.contoso.user.profile_updated",
  "source": "/profiles/cust_01HMGX4X9TZ7Q6YTFVFD1K1J1Z",
  "id": "d1a4d0cf-7e9d-4fb7-aa5c-1d2a5d0a8b8c",
  "time": "2026-08-06T09:15:00Z",
  "datacontenttype": "application/json",
  "data": {
    "userId": "cust_01HMGX4X9TZ7Q6YTFVFD1K1J1Z",
    "changes": ["displayName", "preferences"]
  }
}
```

### 3.3 Dependency Injection Wiring (Program.cs Entry Point)

The registration order in `Program.cs` defines the service topology:

```
ApplicationInsightsTelemetry
→ HealthChecks (ReadyHealthCheck)
→ EntraId JWT Bearer Authentication + Authorization
→ CosmosClient (DefaultAzureCredential, Direct mode)
→ ResilientCosmosClient (wraps CosmosClient in Polly retry/circuit-breaker pipeline)
→ IUserProfileRepository (CosmosUserProfileRepository using ResilientCosmosClient.InnerClient)
→ ServiceBusClient (DefaultAzureCredential, fully-qualified namespace)
→ IEventPublisher (ServiceBusEventPublisher → ResilientServiceBusPublisher)
→ ConnectionMultiplexer (StackExchange.Redis)
→ RedisSessionStore → ResilientRedisSessionStore (degrades on failure)
→ TransactionalOutbox (singleton)
→ Controllers
```

Middleware pipeline (order matters):

```
TraceparentPropagationMiddleware     ← must run first to establish Activity.Current
StructuredLoggingMiddleware           ← captures request start time before auth
AuthenticationMiddleware              ← JWT bearer validation
AuthorizationMiddleware               ← role/policy enforcement
Health check endpoint (/health/ready)
Controller route mapping
```

### 3.4 Resilience Strategy

Three distinct Polly v8 pipelines configured in `ResiliencePolicies.cs`:

| Dependency | Retries | Backoff | Circuit Breaker | Timeout |
|---|---|---|---|---|
| **Cosmos DB** | 3 | Exponential + jitter (max 5s) | 50% failure ratio, 8-min throughput, 30s sampling, 15s break | 10s |
| **Redis** | 2 | Exponential + jitter (max 200ms) | 30% failure ratio, 4-min throughput, 10s sampling, 5s break | 500ms |
| **Service Bus** | 3 | Exponential + jitter (max 5s) | 50% failure ratio, 10-min throughput, 30s sampling, 30s break | 5s |

Redis failures **degrade gracefully** — `ResilientRedisSessionStore` catches all exceptions, logs a warning, and returns `default` or no-ops the operation. The system continues without session state (user re-authenticates) rather than failing open or blocking the request.

Cosmos DB and Service Bus failures propagate to the caller after all retries are exhausted and the circuit is open.

### 3.5 Infrastructure Modules & Resource Topology

```
Environment (dev/staging/prod)
├── Resource Group (global)
│   └── Front Door Premium Profile
│       ├── WAF Policy (DRS 2.1 + BotManager + RateLimit + GeoBlock)
│       ├── Endpoint
│       ├── Origin Group (health probe /health/ready, 30s interval)
│       ├── Origin (primary, private-link to App Service)
│       ├── Origin (secondary, conditional — private-link)
│       ├── Route (/* → origin group, HTTPS-only redirect)
│       └── Security Policy (WAF association)
├── Resource Group (regional)
│   ├── Virtual Network
│   │   ├── Subnet (App Service VNet integration)
│   │   └── Subnet (Private Endpoints)
│   ├── App Service Plan (Linux P1v3, zone-redundant, min 3)
│   │   ├── Linux Web App (user-assigned MI, staging slot)
│   │   └── VNet integration + private endpoint
│   ├── Cosmos DB Account (GlobalDocumentDB, multi-region write)
│   │   └── SQL Database (refarchdb)
│   │       └── Container "profiles" (/customerId, autoscale)
│   │       └── Container "outbox" (/aggregateId, TTL 86400)
│   ├── Azure Cache for Redis (Standard C2, allkeys-lru)
│   │   └── Private endpoint
│   ├── Service Bus Namespace (Premium)
│   │   ├── Queue "domain-events" (duplicate detection, DLQ)
│   │   ├── Queue "outbox" (duplicate detection, DLQ)
│   │   ├── Topic "domain-events"
│   │   │   └── Subscription "integration-handlers"
│   │   └── Private endpoint
│   ├── Event Grid System Topic
│   │   └── Event Subscription (→ Service Bus queue, dead-letter → Blob)
│   ├── Key Vault (Standard, purge protection)
│   │   └── Secrets (Redis connection, Cosmos endpoint/database, Service Bus endpoint)
│   │   └── Private endpoint
│   ├── DLQ Storage Account (Standard LRS, 30-day retention)
│   │   ├── Container "dead-letter-events"
│   │   ├── Container "dead-letter-servicebus"
│   │   └── Container "dead-letter-outbox"
│   └── RBAC Role Assignments
│       ├── MI → Cosmos DB Built-in Data Contributor
│       ├── MI → Azure Service Bus Data Sender
│       ├── MI → Azure Service Bus Data Receiver
│       └── MI → Storage Blob Data Contributor
```

### 3.6 CI/CD Pipeline

The Azure DevOps pipeline (`scripts/azure-devops-pipeline.yml`) has four stages:

1. **Build** (parallel jobs): Restore + build + test `Contoso.WebApp`, `Contoso.OutboxProcessor`, `Contoso.DLQProcessor`; validate Terraform
2. **DeployStaging**: Deploy WebApp artifact to staging slot via `AzureWebApp` task; run Terraform plan
3. **DeployProd**: Swap staging slot to production using `AzureAppServiceManage` task
4. **SmokeTest**: Curl `/health/ready` (expect 200) and `/api/profiles` without auth (expect 401)

## 4. Visual Reference & Screenshot Specifications

### System Topology

![System Topology](./assets/arch-topology.png)

> **Visual Spec:** Full-system architecture diagram showing the complete Azure resource layout. Left side: global clients connecting to Front Door Premium. Center column: two regional App Service deployments (Region A, Region B), each with attached Redis Cache and VNet/private-endpoint topology. Right column: Cosmos DB multi-region write with bidirectional replication arrow. Below the region boxes: Service Bus Premium (domain-events queue, outbox queue, topic) and Event Grid system topic. Bottom row: cross-cutting planes — Managed Identity, Key Vault, Application Insights, Log Analytics. Use the Python `diagrams` library script from the intent document (`azure_paas_multiregion_blueprint.py`) to generate.

### Request Flow Sequence

![Request Flow Sequence](./assets/arch-request-sequence.png)

> **Visual Spec:** Time-sequence diagram for a single authenticated API POST request. Swimlanes: Client → Front Door → App Service → Redis → Cosmos DB → Service Bus → Outbox Processor → Event Handler. Show the 14 steps from the intent document: TLS termination, WAF evaluation, origin selection, JWT validation, session hydration from Redis, Cosmos DB local write, outbox record write, HTTP 201 response, post-commit Service Bus publish, outbox dispatcher poll, event handler receive. Include the `traceparent` header propagation annotation across all hops.

### Health Probe & Failover

![Health Probe and Failover](./assets/arch-failover.png)

> **Visual Spec:** Swimlane diagram with three columns: Front Door, App Service Region A, App Service Region B. Show three phases: (1) normal operation — probes succeed to both regions, traffic split by latency; (2) Region A failure — consecutive probe failures, Front Door removes Region A from origin group, all traffic shifts to Region B; (3) Region A recovery — probes succeed again, traffic rebalanced. Annotate the probe interval (30s), sample size (4), successful samples required (2), and the two probe-failure-to-failover windows.

### Terraform Module Dependency Graph

![Module Dependency Graph](./assets/arch-terraform-modules.png)

> **Visual Spec:** Directed graph of Terraform module dependencies for one environment. Nodes: front_door, dns_zones, app_service, cosmos, redis_cache, service_bus, event_grid, key_vault, dead_letter_processor. Directed edges showing `depends_on` or data-flow relationships. For example: front_door receives `primary_origin_hostname` from app_service; app_service receives `cosmos_endpoint` and `service_bus_namespace`; event_grid receives `service_bus_queue_id` from service_bus; dead_letter_processor receives `service_bus_namespace_id` from service_bus. Generated via `terraform graph` piped to Graphviz.

### Cosmos DB Data Model

![Cosmos DB Data Model](./assets/arch-cosmos-model.png)

> **Visual Spec:** Entity-relationship diagram showing the two Cosmos DB containers under the `refarchdb` database. Container "profiles": partition key `/customerId`, attributes id, userId, displayName, preferences (map), version, createdAt, updatedAt. Container "outbox": partition key `/aggregateId`, attributes id, aggregateId, eventType, payload (stringified CloudEvent), status, retryCount, createdAt, lastAttemptAt, ttl. Show the one-to-many relationship: one profile can have many outbox records. Annotate the partition key selection rationale for each container.

### Application Insights Dashboard

![Application Insights Dashboard](./assets/arch-observability.png)

> **Visual Spec:** Mockup of an Azure Application Insights workbook/dashboard with four tiles. Top-left: Map view showing request volume by Azure region with latency heatmap. Top-right: Time-series chart showing p50/p95/p99 response latency over the last 24 hours. Bottom-left: Failed requests breakdown by HTTP status code (4xx vs 5xx) with drill-down to exception details. Bottom-right: Service Bus queue depth chart showing domain-events and outbox queue length with dead-letter count overlaid. Include the W3C `traceparent` correlation ID search bar.

## 5. Extension Vectors & Customization Guide

### 5.1 Swappable Data Access

The `IUserProfileRepository` interface in `src/Contoso.WebApp/Data/IUserProfileRepository.cs` is the single boundary between business logic and persistence. To replace Cosmos DB with Azure SQL Hyperscale:

1. Implement `IUserProfileRepository` using `Microsoft.Data.SqlClient` and EF Core
2. Register the new implementation in `Program.cs` instead of `CosmosUserProfileRepository`
3. Replace the Terraform `cosmos` module with `azurerm_mssql_server` + `azurerm_mssql_database` (Hyperscale tier)
4. Configure named replicas in `azurerm_mssql_server` for regional read traffic
5. Update `app_settings` in the `app_service` module to pass the SQL connection string via Key Vault reference

### 5.2 Swappable Event Publisher

The `IEventPublisher` interface in `src/Contoso.WebApp/Messaging/IEventPublisher.cs` abstracts event delivery. Currently implemented via Service Bus. To use Event Grid directly for notifications:

1. Create `EventGridEventPublisher : IEventPublisher` using `Azure.Messaging.EventGrid`
2. Register it in `Program.cs` — optionally both publishers via a composite/fan-out pattern
3. The `TransactionalOutbox` class consumes `IEventPublisher` and is agnostic to the transport

### 5.3 Swappable Session Store

`RedisSessionStore` in `src/Contoso.WebApp/Session/RedisSessionStore.cs` is not behind an interface (to keep the wrapper light), but `ResilientRedisSessionStore` is the single consumed type. To replace Redis with another cache:

1. Create the new session store class with the same four public methods (`SetAsync`, `GetAsync`, `RemoveAsync`, `RefreshTtlAsync`)
2. Replace the `ResilientRedisSessionStore` registration in `Program.cs`
3. Swap the Terraform `redis_cache` module for the new cache service module

### 5.4 Adding New Event Handlers

The `Contoso.EventHandlers/ProfileUpdateHandler.cs` demonstrates the pattern:

1. Create a new `BackgroundService` subclass in `Contoso.EventHandlers`
2. Use `ServiceBusClient` to receive from the desired queue/topic subscription
3. Validate incoming CloudEvents using `CloudEventValidator` (register new schemas in `CloudEventValidator.CreateDefault()`)
4. Register in `Program.Main` via `services.AddHostedService<NewHandler>()`

### 5.5 Custom Middleware

The middleware pipeline in `Program.cs` accepts additional middleware between trace propagation and structured logging. Insert custom middleware by adding `app.UseMiddleware<MyMiddleware>()` calls. The `IApplicationBuilder` extension pattern shown in `TraceparentPropagationMiddlewareExtensions` is the convention.

### 5.6 Terraform Module Reuse

Each Terraform module in `infrastructure/terraform/modules/` is independently reusable. Key variable-driven switches:

| Module | Variable | Effect |
|---|---|---|
| `app_service` | `sku_name`, `minimum_instance_count`, `zone_balancing_enabled` | Scale/cost profile |
| `cosmos` | `locations`, `consistency_level`, `containers[].autoscale_max_throughput` | Region topology and throughput |
| `front_door` | `waf_mode`, `rate_limit_threshold`, `blocked_country_codes` | Security posture |
| `service_bus` | `capacity` (messaging units), `max_delivery_count` | Throughput and retry policy |
| `dead_letter_processor` | `dlq_blob_count_threshold`, `alert_severity` | Operational alert sensitivity |

### 5.7 Adding a New Region

1. Add the region to `locations` in the `cosmos` module call
2. Clone the `app_service`, `redis_cache`, and supporting modules for the new region
3. Add a new `azurerm_cdn_frontdoor_origin` block to the `front_door` module call
4. Re-run Terraform — Cosmos DB replication is automatic, Front Door begins health probing

### 5.8 Swapping Identity Providers

In `src/Contoso.WebApp/Auth/EntraIdAuthenticationExtensions.cs`:

1. Change `authority` to the new IdP's OIDC endpoint
2. Update `TokenValidationParameters` (issuer, audience, signing key resolver) for the new provider's token format
3. If using a federated IdP, configure the Entra ID tenant as the federation broker rather than changing the authority directly

## 6. Implementation Notes & Edge Cases

### 6.1 Cosmos DB Partition Key Irreversibility

The partition key `/customerId` was selected for high cardinality (50k+ expected customers) and partition-scoped access patterns. This choice is **irreversible** without a container migration. The `profiles` container's `partition_key_version = 2` (hash-based) provides optimal distribution for string partition keys. Cross-partition queries (queries without `PartitionKey` in `QueryRequestOptions`) are expensive and should be avoided in the hot path.

### 6.2 Outbox Concurrency

The outbox pattern in `TransactionalOutbox.SaveAndPublishAsync` creates the outbox record **after** the state change succeeds but **before** the event is published. If the process crashes between `CreateItemAsync` (outbox record) and `ReplaceItemAsync` (mark published), the `Contoso.OutboxProcessor` background worker picks up the orphaned `pending` record on its next poll cycle (every 5 seconds). This means subscribers must be **idempotent** — at-least-once delivery is guaranteed, not exactly-once.

### 6.3 Redis Degradation

The `ResilientRedisSessionStore` catches all Redis failures and degrades rather than failing the request. This means:
- **Read failure**: returns `default(T)` — the caller sees no cached data and must reconstruct from Cosmos DB or re-authenticate
- **Write failure**: the write is silently dropped — the session data is lost but can be reconstructed
- **Circuit open**: all Redis operations skip the network call and immediately return degraded responses until the circuit half-opens

This design deliberately sacrifices session continuity for availability, consistent with INV-2 (stateless compute).

### 6.4 Service Bus Duplicate Detection

Both `domain-events` and `outbox` queues have `requires_duplicate_detection = true` with a 30-second window. The `MessageId` is set to the CloudEvent `id` (a GUID). This prevents the outbox dispatcher from inserting duplicate events if it retries a message it already sent but crashed before marking it "published." The window is short (30s) to limit memory pressure on the broker.

### 6.5 Front Door Private Link Dependencies

The Front Door private-link configuration requires the origin (App Service) to be deployed first because `primary_private_link_id` is computed from the App Service module's `private_endpoint_id` output. In multi-region deployments, the Terraform graph must ensure the secondary region's App Service is provisioned before the Front Door module can reference its private link. This is handled by data-flow dependencies through module outputs.

### 6.6 Key Vault Reference Bootstrapping

The Redis connection string is stored as a Key Vault secret and referenced via `@Microsoft.KeyVault(SecretUri=...)` in App Service settings. The user-assigned managed identity must have `Key Vault Secrets User` permission at deployment time — this is granted by `azurerm_role_assignment.web_app_key_vault_secrets`. During initial deployment, the Key Vault module must be applied before or concurrently with the App Service module to avoid startup failures.

### 6.7 Cross-Region Write Conflicts

Cosmos DB multi-region write uses **Last-Writer-Wins (LWW)** on the `_ts` (timestamp) property by default. The `UserProfile` entity includes an application-level `version` field incremented on every update, but Cosmos DB does not use this for conflict resolution — it is advisory. Implementations requiring custom conflict resolution should deploy a stored-procedure-based conflict resolver in the Cosmos DB container.

### 6.8 Rate Limiting Hierarchy

Three rate-limiting layers, applied in order:

1. **Front Door WAF**: 300 requests/minute per client IP (fixed window). Hard DDoS mitigation.
2. **App Service concurrency**: Managed by thread-pool configuration. Not explicitly capped in code beyond the defaults.
3. **Cosmos DB autoscale**: RU/s ceiling (default 4000 RU/s). SDK-initiated retries with `x-ms-retry-after-ms` headers. If sustained load exceeds the ceiling, clients see HTTP 429.

The Front Door limit is the primary backpressure mechanism; Cosmos DB throttling is the final cost ceiling.

### 6.9 Health Probe Design

The `/health/ready` endpoint returns `200 OK` immediately with no dependency checks. This is intentional: Front Door probes fire every 30 seconds and the origin group requires 2 of 4 samples. If the health check depended on Cosmos DB or Redis availability, a transient downstream issue would eject the entire region from the origin group. Dependency health is monitored via Application Insights, not via the Front Door probe path.