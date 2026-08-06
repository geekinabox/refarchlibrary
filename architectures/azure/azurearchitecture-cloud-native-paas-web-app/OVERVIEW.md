# Cloud-Native PaaS Web App — Business Overview

## 1. Executive Summary

This solution is a **globally distributed, active-active enterprise web application pattern** built entirely on Azure managed PaaS services. It delivers single-digit-millisecond read/write latency from any serving region while requiring **near-zero infrastructure operations overhead** — no clusters to patch, no node pools to manage, no ingress controllers to operate.

The architecture solves the tension between **global user reach** and **operational simplicity**. Traditional approaches force a choice: deploy VMs/containers in every region (high ops cost) or serve everyone from one region (high latency for distant users). This pattern collapses that trade-off by composing Azure's managed services — Front Door, App Service, Cosmos DB, Redis, Service Bus, Event Grid — into a cohesive system where every tier is fully platform-managed.

**Core design principles:**
- Stateless compute enables instant horizontal scaling and zero-warmup instance replacement
- Multi-region Cosmos DB write replication places a writable replica in every serving region
- Asynchronous, event-mediated integration decouples the request path from downstream systems
- Every service-to-service interaction uses Managed Identity — no connection strings or keys in code
- Infrastructure is declared as Terraform code, reproducible across environments and regions

## 2. Target Fit & Business Scenarios

This architecture is designed for workloads where **user experience depends on geographic proximity** and **traffic is unpredictable**:

| Scenario | Fit |
|---|---|
| **Global customer portal** | Users on every continent; latency-sensitive UI; bursty traffic around product launches or events |
| **Multi-region SaaS application** | Enterprise tenants distributed across geographies; data sovereignty requires regional presence |
| **Partner-facing API platform** | External API consumers needing low-latency reads and writes regardless of location |
| **Internal line-of-business app** | Globally distributed workforce accessing a shared system; elastic demand during business cycles |
| **E-commerce / marketplace** | Catalog and cart operations requiring fast reads globally; write-heavy order flow with downstream integration |

**What this is NOT built for:**
- Batch or long-running compute (hand off to Container Apps Jobs / Durable Functions)
- Analytical query workloads (route via Cosmos DB Analytical Store / Synapse Link)
- Stateful workloads requiring local persistent volumes
- Scale-to-zero or infrequent traffic patterns (a 3-instance minimum floor is inherent in the design)

## 3. Ideal Audience

This reference architecture is built for:

- **Cloud Architects** evaluating Azure PaaS patterns for global-scale web applications
- **Platform Engineering Teams** establishing internal reference architectures for application teams
- **Application Developers** building .NET 8 applications on Azure that must operate across multiple regions
- **DevOps / Infrastructure Engineers** implementing Infrastructure-as-Code pipelines for managed Azure services
- **Technical Decision Makers** assessing the operational cost trade-off between IaaS and PaaS for a global workload

The audience is assumed to be familiar with Azure fundamentals and cloud-native patterns. No prior knowledge of the specific Cosmos DB, Service Bus, or Front Door APIs is required — the codebase demonstrates the wiring.

## 4. Customization & Extension Guide

The architecture was intentionally built with swappable components. Here is how an enterprise can adapt it:

### Datastore Selection
The codebase uses **Cosmos DB (NoSQL API)** with multi-region write and Session consistency. The repository interface (`IUserProfileRepository`) abstracts all data access. To switch to **Azure SQL Hyperscale**, implement the interface against SQL, configure named replicas for regional reads, and adjust the Terraform `cosmos` module — or replace it entirely with the `azurerm_mssql_*` resources.

### Messaging Topology
Both **Event Grid** and **Service Bus** are provisioned. The `IEventPublisher` interface abstracts event publishing. Lightweight notifications can route through Event Grid; ordered transactional events go through Service Bus. An implementation can use one, the other, or both without changing application logic.

### API Surface
The current implementation is a RESTful ASP.NET Core minimal API. The same `Program.cs` wiring can serve a **GraphQL** endpoint by replacing `AddControllers()` with `AddGraphQLServer()` from HotChocolate or the Microsoft GraphQL library — the repository, outbox, and messaging layers are API-agnostic.

### Identity Provider
Entra ID (Azure AD) is configured via JWT bearer authentication. Swap to **Entra External ID (B2C)** or a federated enterprise IdP by changing the authority and token validation parameters in `Auth/EntraIdAuthenticationExtensions.cs`.

### Compute Packaging
The default is runtime-native .NET 8 deployment. The same App Service module supports **container images from Azure Container Registry** — set `docker_registry_server_url` on the web app to switch to container deployment without altering application code.

### Region Topology
Terraform variables control region set, multi-region write enablement, and secondary origin configuration. Add or remove regions by editing the `locations` list in the Cosmos module and adding origin blocks in the Front Door module. The data plane and ingress plane scale linearly with region count.

### Business Rules & Event Handlers
Domain event processing is isolated in `Contoso.EventHandlers/ProfileUpdateHandler.cs`. Add new handlers by implementing additional `BackgroundService` classes that subscribe to the relevant Service Bus queues or Event Grid topics. The `CloudEventValidator` in `Contoso.SchemaRegistry` allows registering new JSON Schemas per event type.

### Observability
Application Insights is wired via the standard .NET telemetry SDK. Add custom metrics, sampling rules, or dashboard queries by extending the `TelemetryConfiguration` in `Program.cs`.