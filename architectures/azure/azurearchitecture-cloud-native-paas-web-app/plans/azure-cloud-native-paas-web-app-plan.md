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
- [ ] Configure Terraform remote state (Azure Storage)  
- [ ] Implement Front Door Premium module (WAF, private endpoints)  
- [ ] Setup Azure DNS zone/records  
- [ ] Baseline tagging strategy (`project`, `env`, `managed_by`)  

**Phase 2: Compute & Data Platform**  
- [ ] Deploy zone-redundant App Service plan (P1v3, min 3)  
- [ ] Configure App Service: Linux/.NET 8, deployment slots  
- [ ] Provision Cosmos DB: Multi-region write, autoscale RU, partition key schema  
- [ ] Setup Azure Cache for Redis (Standard C2)  

**Phase 3: Eventing & Security**  
- [ ] Create Service Bus namespace + queues (Premium)  
- [ ] Configure Event Grid system topics + schemas  
- [ ] Implement Managed Identity RBAC bindings  
- [ ] Key Vault integration (App Service references)  

**Phase 4: Core Application Logic**  
- [ ] Health endpoint (`/health/ready`)  
- [ ] Authentication middleware (Entra ID)  
- [ ] Redis session provider  
- [ ] Cosmos DB repository pattern  
- [ ] Transactional outbox implementation  

**Phase 5: Resiliency & Observability**  
- [ ] Circuit breaker policies (Redis/Cosmos/service bus)  
- [ ] Structured logging (ILogger + Application Insights)  
- [ ] Distributed tracing (`traceparent` propagation)  
- [ ] Dead-letter queue processors  

**Phase 6: Automation & Validation**  
- [ ] CI/CD pipeline (staging slot deployment → swap)  
- [ ] Synthetic transactions (Front Door health probes)  
- [ ] Autoscale testing (locust.io load generator)  
- [ ] Failover validation (region isolation test)  

---

> **Note:** Finalized plan ready for execution.