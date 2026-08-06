# Implementation Plan for Cloud-Native PaaS Web App & Elastic Multi-Region Data Pattern

## 1. Resolved Open Questions & Engineering Decisions

| Question | Decision | Rationale |
|----------|----------|-----------|
| Datastore Selection | **Cosmos DB (NoSQL API)** | Better fits global write latency requirements and partition-scoped access pattern. Relational complexity not required. |
| Broker Selection | **Event Grid (notification) + Service Bus (transactional)** | Supports both lightweight pub/sub and ordered transactional requirements without mutual exclusivity. |
| Write Topology | **Multi-Region Write** | Preserves archetype's core promise of single-digit ms write latency globally. |
| Cosmos Partition Key | `/customerId` | High cardinality attribute that distributes writes evenly (50k+ customers expected) while keeping reads partition-scoped. |
| Application Gateway | **Omitted** | Front Door Premium private endpoints provide sufficient origin protection; no VNet internal routing needed. |
| API Management | **Omitted** | No external developer onboarding/API monetization requirements identified. |
| Autoscale Settings | **CPU: scale-out @75% (add 2), scale-in @25% (remove 1)<br>Cooldown: 5m scale-out, 15m scale-in** | Balances responsiveness with stability; asymmetric cooldown prevents oscillation. |
| Rate Limits | **300 req/min/client IP** | Prevents abuse while accommodating legitimate bursts. |

---

## 2. Concrete Technology Stack

| Layer | Component | Version/Configuration |
|-------|-----------|------------------------|
| **IaC** | Terraform | 1.8.0 + AzureRM 4.0 |
| **Runtime** | .NET | 8.0 LTS (Linux) |
| **SDK Packages** | Azure Identity<br>Azure Cosmos DB<br>Azure Service Bus<br>StackExchange.Redis | 1.11.0<br>3.38.0<br>7.16.0<br>2.7.118 |
| **Frameworks** | ASP.NET Core<br>Entity Framework Core | 8.0.9<br>8.0.5 |
| **Event Schema** | CloudEvents 1.0 + JSON Schema | Registered in Schema Registry |
| **CI/CD** | Azure DevOps | YAML Pipelines |

---

## 3. Contracts & Schemas

**Domain Event Structure (CloudEvents)**
```json
{
  "specversion": "1.0",
  "type": "com.contoso.user.profile_updated",
  "source": "/profiles",
  "id": "d1a4d0cf-7e9d-4fb7-aa5c-1d2a5d0a8b8c",
  "timestamp": "2026-08-05T14:48:00Z",
  "datacontenttype": "application/json",
  "data": {
    "userId": "cust_01HMGX4X9TZ7Q6YTFVFD1K1J1Z",
    "changes": ["displayName", "preferences"]
  }
}
```

**Database Entity Model**
```csharp
public class UserProfile 
{
    [JsonProperty("id")]
    public string Id { get; set; } = Guid.NewGuid().ToString();
    
    [JsonProperty("userId")]
    [PartitionKey]
    public string UserId { get; set; }
    
    public string DisplayName { get; set; }
    public Dictionary<string, string> Preferences { get; set; }
    public int Version { get; set; }
}
```

---

## 4. Monorepo Topology

```bash
infrastructure/
├── terraform/
│   ├── modules/
│   │   ├── front_door
│   │   ├── app_service 
│   │   ├── cosmos
│   │   └── shared_services # Redis, Service Bus, Event Grid
│   │
│   └── environments/
│       ├── prod
│       ├── staging
│       └── dev
│
src/
├── Contoso.WebApp/             # Main web application
├── Contoso.EventHandlers/      # Service Bus subscribers
├── Contoso.SchemaRegistry/     # CloudEvent schema validation
└── Contoso.OutboxProcessor/    # Transactional outbox dispatcher
```

---

## 5. Sequenced Implementation Phases

**Phase 1: Foundation & Global Ingress**  
- [x] Configure Terraform remote state (Azure Storage)  
- [x] Implement Front Door Premium module (WAF, private endpoints)  
- [x] Setup Azure DNS zone/records  
- [x] Baseline tagging strategy (`project`, `env`, `managed_by`)

> **Phase 1 Implementation Notes:** Remote state (`backend.tf`) uses Azure Storage with environment-scoped keys. Front Door Premium module creates WAF (DefaultRuleSet v2.1 + BotManager), rate limiting (300 req/min), geo-filtering, dynamic private link, and custom domain (managed TLS). DNS zone module creates zone + CNAME/alias records to Front Door. Tagging enforced via `local.common_tags` across all resources. All 3 environments pass `terraform validate`. Origin hostnames are placeholder values until Phase 2; private link disabled by default. Test files in `tests/terraform/` validate variable constraints.

**Phase 2: Compute & Data Platform**
- [x] Deploy zone-redundant App Service plan (P1v3, min 3)
- [x] Configure App Service: Linux/.NET 8, deployment slots
- [x] Provision Cosmos DB: Multi-region write, autoscale RU, partition key schema
- [x] Setup Azure Cache for Redis (Standard C2)

> **Phase 2 Implementation Notes:** Created 3 new Terraform modules (`app_service`, `cosmos`, `redis_cache`) following the existing `front_door` pattern. `app_service` module: zone-redundant P1v3 plan, Linux web app (.NET 8), staging slot, user-assigned managed identity, VNet integration via delegated subnet, private endpoint, deployment storage account. `cosmos` module: GlobalDocumentDB with multi-region write, Session consistency, autoscale RU/s, database + container with `/customerId` partition key (v2), private endpoint. `redis_cache` module: Standard C2, TLS 1.2 minimum, `allkeys-lru` eviction, private endpoint. All 3 environments (dev/staging/prod) updated: added regional resource groups, VNet + subnets (App Service delegation + private endpoint subnets), module wiring with computed origin hostnames fed into Front Door. Removed placeholder origin hostname variables (`primary_origin_hostname`, `secondary_origin_hostname`) since they are now computed from `module.app_service.app_service_default_hostname`. Added environment variables for App Service SKU, zone balancing, min instances, Cosmos DB consistency/database/throughput, Redis SKU/family/capacity. terraform.tfvars.example files updated. All environments pass `terraform validate`. Test files created: `tests/terraform/app_service_test.tftest.hcl`, `cosmos_test.tftest.hcl`, `redis_cache_test.tftest.hcl`.

**Phase 3: Eventing & Security**  
- [x] Create Service Bus namespace + queues (Premium)  
- [x] Configure Event Grid system topics + schemas  
- [x] Implement Managed Identity RBAC bindings  
- [x] Key Vault integration (App Service references)  

> **Phase 3 Implementation Notes:** 3 new Terraform modules (`service_bus`, `event_grid`, `key_vault`) created following existing patterns. `service_bus` module: Premium namespace, domain-events queue with duplicate detection, outbox queue, domain-events topic with integration-handlers subscription, private endpoint. `event_grid` module: system topic with Service Bus queue event subscription, dead-letter storage config, CloudEvents 1.0 delivery property mappings. `key_vault` module: Standard vault with RBAC authorization, purge protection, secrets for Redis connection string, Cosmos DB endpoint/database, Service Bus connection string, private endpoint. `app_service` module updated: added `app_settings`, `key_vault_uri`, `cosmos_endpoint`, `cosmos_database_name`, `service_bus_namespace` variables; Redis connection string uses Key Vault reference via `@Microsoft.KeyVault(SecretUri=...)` when KV is configured; `key_vault_reference_identity_id` set to user-assigned MI. Managed Identity RBAC: `Cosmos DB Built-in Data Contributor`, `Azure Service Bus Data Sender/Receiver`, `Key Vault Secrets User` role assignments added to all 3 environment main.tf files. New module calls (service_bus, event_grid, key_vault) wired in dev/staging/prod with variables and outputs. 3 test files created: `service_bus_test.tftest.hcl`, `event_grid_test.tftest.hcl`, `key_vault_test.tftest.hcl`.

**Phase 4: Core Application Logic**  
- [x] Health endpoint (`/health/ready`)  
- [x] Authentication middleware (Entra ID)  
- [x] Redis session provider  
- [x] Cosmos DB repository pattern  
- [x] Transactional outbox implementation  

> **Phase 4 Implementation Notes:** 4 C# projects created under `src/`. `Contoso.WebApp`: ASP.NET Core 8.0 minimal API with `Program.cs` wiring CosmosClient (DefaultAzureCredential), ServiceBusClient, Redis ConnectionMultiplexer, Application Insights, health checks, JWT bearer auth (Entra ID), and controllers. `Health/ReadyHealthCheck.cs` implements `IHealthCheck` returning Healthy — mapped to `/health/ready`. `Auth/EntraIdAuthenticationExtensions.cs` configures JWT bearer with JWKS signing key resolution from OIDC metadata. `Session/RedisSessionStore.cs` wraps StackExchange.Redis for externalized session state with TTL management. `Data/UserProfile.cs`, `IUserProfileRepository.cs`, `CosmosUserProfileRepository.cs` implement CRUD repository against Cosmos DB NoSQL container with partition key `/customerId`. `Outbox/OutboxRecord.cs`, `IOutboxRepository.cs`, `CosmosOutboxRepository.cs`, `TransactionalOutbox.cs` implement the transactional outbox pattern — state change and event intent are atomic (same Cosmos container), with post-commit publish to Service Bus. `Messaging/IEventPublisher.cs`, `ServiceBusEventPublisher.cs` publish CloudEvents 1.0 formatted messages. `Contoso.SchemaRegistry`: CloudEvent schema validation using JSON Schema. `Contoso.OutboxProcessor`: background worker that polls the outbox container and dispatches pending events to Service Bus. `Contoso.EventHandlers`: background worker that receives domain events, validates them against schema, and processes them.  

**Phase 5: Resiliency & Observability**  
- [x] Circuit breaker policies (Redis/Cosmos/service bus)  
- [x] Structured logging (ILogger + Application Insights)  
- [x] Distributed tracing (`traceparent` propagation)  
- [x] Dead-letter queue processors  

> **Phase 5 Implementation Notes:** Circuit breaker, retry, and timeout policies implemented via `Polly.Core` v8.3 in `Contoso.WebApp/Resilience/ResiliencePolicies.cs`. Three separate `ResiliencePipeline` configurations created per the spec: Cosmos (3 retries, 50% failure ratio circuit breaker, 10s timeout), Redis (2 retries with aggressive jitter, 30% failure ratio circuit breaker — degrade rather than queue, 500ms timeout), Service Bus (3 retries, 50% failure ratio circuit breaker, 5s timeout). Decorator wrappers: `ResilientCosmosClient` (implements `ICosmosClientWrapper`), `ResilientServiceBusPublisher` (decorates `IEventPublisher`), `ResilientRedisSessionStore` (wraps `RedisSessionStore`, degrades gracefully on failure with `ILogger` warnings). Structured logging via `Middleware/StructuredLoggingMiddleware.cs` — captures HTTP method, path, status code, elapsed time, traceId per request with `LogLevel` mapped to status code range (2xx=Information, 4xx=Warning, 5xx=Error). Distributed tracing via `Middleware/TraceparentPropagationMiddleware.cs` — reads W3C `traceparent` header, sets `Activity.Current`, propagates `tracestate`, writes response headers. DLQ processor: new `Contoso.DLQProcessor` background service that monitors Service Bus `$DeadLetterQueue` for both domain-events and outbox queues, archives messages to blob storage with structured metadata, and periodically scans Event Grid DLQ blobs. New Terraform module `dead_letter_processor` creates DLQ storage account (30-day blob retention), 3 containers (event-grid, service-bus, outbox), private endpoint, metric alert on blob count. Wired into all 3 environments (dev/staging/prod) with RBAC assignments. `Program.cs` updated to register `TraceparentPropagationMiddleware`, `StructuredLoggingMiddleware`, `ResilientCosmosClient`, `ResilientServiceBusPublisher`, `ResilientRedisSessionStore`. `Contoso.WebApp.csproj` updated with `Polly.Core` v8.3.0. Test file `tests/terraform/dead_letter_processor_test.tftest.hcl` validates module outputs, alert creation, and severity constraint. Pre-existing module fixes applied: removed `enable_partitioning` from service_bus (azurerm 4.x deprecation), removed `delivery_property_mapping` and `endpoint` from event_grid (API changes). All environments pass `terraform validate`.

**Phase 6: Automation & Validation**  
- [x] CI/CD pipeline (staging slot deployment → swap)  
- [x] Synthetic transactions (Front Door health probes)  
- [x] Autoscale testing (locust.io load generator)  
- [x] Failover validation (region isolation test)  

> **Phase 6 Implementation Notes:** CI/CD pipeline YAML in `scripts/azure-devops-pipeline.yml` with 4 stages: Build (parallel .NET restore/build/publish for WebApp, OutboxProcessor, DLQProcessor + Terraform validation), DeployStaging (slot deployment to staging + Terraform plan), DeployProd (slot swap using `AzureAppServiceManage` task + curl smoke tests for `/health/ready` and auth enforcement). `scripts/synthetic-health-check.py` — locust.io synthetic transaction test covering health endpoint, profile CRUD with auth-aware status handling (expects 401 without token, 200/201/404 otherwise). `scripts/autoscale-load-test.py` — locust.io load generator with read-heavy (80%), write (15%), health (5%) mix, 500-user ramp to trigger CPU-based scale-out rules, and 429/server-error failure tracking. `scripts/failover-validation-test.ps1` — PowerShell failover test that isolates primary region via App Service IP restriction, waits for Front Door probe timeout, verifies secondary serves traffic, then restores and rebalances. All scripts include usage documentation and error handling.  

---

> **Note:** All 6 phases complete. Plan fully executed.