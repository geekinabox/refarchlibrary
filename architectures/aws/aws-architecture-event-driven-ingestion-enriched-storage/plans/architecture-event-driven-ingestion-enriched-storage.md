# EVENT-DRIVEN INGESTION & ENRICHED STORAGE (AWS): ARCHITECTURE SPECIFICATION

## 1. DOCUMENT METADATA & LIFECYCLE STATUS

| Field | Value |
|---|---|
| **Lifecycle Phase** | INTENT (Initial Blueprint Draft) |
| **Target Platform** | AWS |
| **Primary Pattern** | Event-Driven Ingestion & Enriched Storage |
| **Archetype ID** | Archetype 1 |
| **Document Version** | 0.1.0-intent |
| **Next Lifecycle Checkpoint** | Checkpoint 1 (Post-Planning Baseline) |
| **Generated** | 2026-08-01T20:15Z |
| **Reference Domains** | Insurance claims document ingestion, invoice/receipt extraction, healthcare form anonymization |

---

## 2. EXECUTIVE SUMMARY & BLUEPRINT SCOPE

### High-Level Purpose

This blueprint defines a reusable AWS pattern for ingesting unstructured or semi-structured payloads (PDF, TIFF, scanned images, EDI, email attachments), enriching them via managed AI services, and persisting a validated, queryable record of extracted state.

The architectural drivers are:

| Driver | Design Response |
|---|---|
| **Bursty, unpredictable arrival rates** | Serverless ingress that scales to zero and absorbs spikes without pre-provisioned capacity |
| **Long, variable AI/business processing times** | Queue-mediated handoff to long-running container consumers |
| **Regulated payload classes (PII/PHI/PCI)** | Encryption-at-rest by default, VPC-private egress to AI services, no payload persistence outside governed stores |
| **Non-deterministic AI output quality** | Explicit confidence thresholds and a first-class human-in-the-loop exception path |
| **Multi-workload reuse** | Hard separation between pattern invariants and per-workload extension points |

### Problem Solved

- **Coupling failure.** Naive implementations invoke AI extraction and business persistence in a single synchronous handler. Downstream slowdowns propagate backward into the ingress tier, causing dropped events and duplicated uploads.
- **Timeout mismatch.** Lambda's 15-minute ceiling and Textract/Bedrock's asynchronous job semantics make monolithic serverless processing brittle for multi-page documents.
- **Backpressure absence.** Direct S3 → compute wiring provides no buffer; a 10,000-file bulk load saturates downstream databases and third-party APIs.
- **Silent AI degradation.** Without an exception lane, low-confidence extractions are written as fact. This pattern routes them to review instead.
- **Reimplementation cost.** Each new document-intake workload otherwise rebuilds the same ingress, retry, DLQ, and audit scaffolding.

### Reusability & Modularity Matrix

> **Rule of thumb:** Invariants define the *shape* of the pattern. Extension points define the *payload* of the pattern. Any implementation that violates an invariant is a fork, not an instance.

#### Fixed Invariants (Non-negotiable pattern rules)

| # | Invariant | Rationale |
|---|---|---|
| INV-01 | Raw payload is written to object storage **first**; all downstream processing references the object key, never the payload body | Single source of truth; enables replay |
| INV-02 | Ingress compute is **event-triggered and stateless**; no polling from the ingress tier | Preserves scale-to-zero and cost floor |
| INV-03 | A **durable queue** separates enrichment from business processing | Backpressure boundary; independent scaling |
| INV-04 | Every asynchronous hop has a **DLQ or equivalent terminal failure sink** | No silent message loss |
| INV-05 | Business validation and state transitions execute in **long-running containers**, not in ingress functions | Removes timeout ceiling; supports complex domain logic and connection pooling |
| INV-06 | Every payload carries an immutable **correlation ID** from ingress through terminal state | End-to-end traceability and idempotency |
| INV-07 | Consumers are **idempotent**; at-least-once delivery is assumed, never exactly-once | Queue semantics reality |
| INV-08 | AI output is accompanied by **confidence metadata** and evaluated against an explicit threshold before auto-acceptance | Prevents unreviewed low-quality writes |
| INV-09 | Encryption at rest (CMK) and in transit is mandatory on every hop | Regulated payload classes |
| INV-10 | An **exception/review lane** exists as a first-class state, not an error condition | Human-in-the-loop is expected behavior |

#### Flexibility & Extension Points (Swappable per implementation)

| Extension Point | Options | Selection Criterion |
|---|---|---|
| **AI enrichment engine** | Textract (forms/tables), Comprehend / Comprehend Medical (entity + PHI detection), Bedrock (semantic extraction, classification, summarization), custom SageMaker endpoint | Structured field extraction → Textract; entity/PII detection → Comprehend; open-ended or schema-flexible extraction → Bedrock |
| **System of record** | DynamoDB or Aurora PostgreSQL (Serverless v2) | Key-access + high write volume + flexible schema → DynamoDB; relational joins, ad-hoc reporting, strong transactional integrity → PostgreSQL |
| **Payload schema** | Per-workload JSON Schema for the enrichment event contract | Workload-owned; versioned |
| **Validation rule engine** | In-code domain services, externalized rules engine, or Step Functions state machine | Complexity and change cadence of business rules |
| **Human review surface** | Amazon A2I, internal web UI backed by the container tier, or an external case-management system | Existing operational tooling |
| **Ingress channel** | Direct S3 upload (presigned URL), SFTP via AWS Transfer Family, API Gateway multipart, email via SES → S3 | Client capability |
| **Notification/egress fan-out** | EventBridge bus to downstream domains, SNS, or direct API callback | Consumer topology |
| **Queue technology** | SQS Standard (default), SQS FIFO (strict per-entity ordering), MSK/Kafka (replayable log, multi-consumer) | Ordering and replay requirements |
| **Multi-tenancy strategy** | Prefix-per-tenant in a shared bucket, or bucket-per-tenant | Isolation and compliance posture |

### Explicitly Out of Scope

- Client-side capture, scanning hardware, and upload UX
- Long-term analytics warehousing (this pattern feeds it; it does not own it)
- Model fine-tuning and training pipelines
- Master data management and downstream system-of-record synchronization

---

## 3. ARCHITECTURAL BOUNDARIES & DATA FLOW

### End-to-End Execution Sequence

1. **Deposit.** A producer writes a payload to the landing bucket under a tenant- and date-partitioned prefix (`s3://<bucket>/landing/<tenant>/<yyyy>/<mm>/<dd>/<uuid>.<ext>`). Upload is authorized by presigned URL or IAM role; SSE-KMS is enforced by bucket policy.
2. **Event emission.** S3 emits an `ObjectCreated:*` notification to EventBridge (default bus → custom bus). EventBridge, not direct S3→Lambda wiring, is the routing plane so that rules can be added, filtered, and archived without touching the bucket configuration.
3. **Rule evaluation.** An EventBridge rule filters on prefix, suffix, and object size, then invokes the **Validation Lambda**. Non-matching or oversized objects route to a quarantine rule.
4. **Structural validation.** The Validation Lambda performs cheap, fast checks: magic-byte/MIME verification, size and page-count bounds, malware-scan verdict lookup, duplicate detection by content hash. It mints the **correlation ID** and writes an initial `RECEIVED` record to the state store. Failures move the object to `s3://<bucket>/quarantine/` and terminate the flow with an audit event.
5. **Enrichment dispatch.** The Validation Lambda invokes the AI tier. Small synchronous payloads use the direct API (`AnalyzeDocument`, `DetectEntities`, `InvokeModel`). Large or multi-page documents use the asynchronous API (`StartDocumentAnalysis`) with an SNS completion topic, keeping the Lambda short-lived rather than blocking on a long job.
6. **Result normalization.** On completion, the **Enrichment Lambda** retrieves raw AI output, writes it verbatim to `s3://<bucket>/enriched/<correlation-id>.json` (immutable evidence for audit and reprocessing), and normalizes it into the workload's canonical event schema — flattening block geometry, attaching per-field confidence scores, and stripping vendor-specific envelopes.
7. **Handoff.** The normalized event — *metadata and pointers only, never the payload body* — is published to the primary SQS queue with `MessageGroupId` set to the entity key if FIFO ordering is in effect.
8. **Consumption.** ECS Fargate consumer tasks long-poll SQS (20s wait, batch of 10). Concurrency is governed by a target-tracking policy on queue depth via a CloudWatch backlog-per-task metric.
9. **Business validation.** The consumer applies domain rules: cross-field consistency, reference-data lookups, tenant-specific policy, duplicate-claim detection, and confidence-threshold evaluation. Rule execution is versioned and its outcome recorded.
10. **Branch — auto-accept.** All rules pass and confidence exceeds threshold → state transitions to `VALIDATED` and the enriched record is persisted transactionally to the system of record.
11. **Branch — exception.** Any rule fails or confidence falls below threshold → state transitions to `PENDING_REVIEW` and a task is created on the review surface. The message is deleted from the queue (the exception is now durable state, not an in-flight message) to avoid visibility-timeout churn.
12. **Human adjudication.** A reviewer corrects or confirms fields. Submission re-enters the consumer's validation path with a `human_verified` provenance flag; the correction delta is retained as labeled training/evaluation data.
13. **Terminal state and fan-out.** On `VALIDATED` or `REJECTED`, the consumer emits a domain event to EventBridge for downstream subscribers. The raw object transitions to Intelligent-Tiering / Glacier per the retention policy.
14. **Failure terminus.** Messages exceeding `maxReceiveCount` land in the DLQ, alarm on depth > 0, and are inspected and replayed via a redrive operation.

### Component Boundary Rationale

| Boundary | Left Side | Right Side | Justification |
|---|---|---|---|
| **Storage ↔ Event plane** | S3 | EventBridge | Bucket configuration becomes a stable, rarely-changed resource; routing logic evolves independently in rules. Also yields event archive and replay for free. |
| **Event plane ↔ Ingress compute** | EventBridge | Lambda | Work here is spiky, short (<60s target), stateless, and embarrassingly parallel — the exact economic profile where per-invocation billing and scale-to-zero beat reserved capacity. |
| **Ingress compute ↔ Queue** | Lambda | SQS | **The critical seam.** Ingest rate is determined by external producers; processing rate is determined by database and rules-engine capacity. The queue is the shock absorber that lets these two rates diverge without failure. |
| **Queue ↔ Core compute** | SQS | ECS Fargate | Business processing is long-running, needs warm connection pools and cached reference data, may exceed Lambda's 15-minute ceiling, and benefits from large deployment artifacts and unrestricted runtime/language choice. Container-per-workload also matches how domain teams already package software. |
| **Core compute ↔ State store** | Fargate | DynamoDB / Aurora | Only the container tier writes terminal business state. Ingress functions may write only lifecycle audit records. Enforced by scoped IAM policies, not convention. |
| **Core compute ↔ Human review** | Fargate | Review surface | Human latency is measured in hours; message visibility timeouts are measured in minutes. Exceptions must therefore be persisted as state, never held as in-flight messages. |

> **Anti-pattern explicitly rejected:** invoking Textract/Bedrock and writing to the system of record inside a single Lambda. It couples ingest rate to database capacity, hits the 15-minute ceiling on large documents, and forces full reprocessing on any downstream failure.

---

## 4. TECHNICAL SPECIFICATION & COMPONENT DESIGN

### Target Services & Configuration Rationale

#### Storage Tier

| Setting | Value | Rationale |
|---|---|---|
| Bucket layout | `landing/`, `enriched/`, `quarantine/`, `archive/` prefixes | Lifecycle and IAM policies attach cleanly to prefixes |
| Encryption | SSE-KMS, customer-managed key, bucket key enabled | Regulated payloads; bucket key reduces KMS request cost |
| Versioning | Enabled | Protects against overwrite and accidental deletion |
| Public access | Fully blocked; TLS-only bucket policy | Baseline control |
| Lifecycle | `landing/` → Intelligent-Tiering at 30d → Glacier IR at 90d; `enriched/` retained per workload retention policy | Cost control on cold evidence |
| Object Lock | Optional, compliance mode, for regulated workloads | Immutable audit evidence |

#### Event & Ingress Tier

| Component | Configuration | Rationale |
|---|---|---|
| EventBridge | Custom bus per workload; archive enabled with 90-day retention; schema discovery on | Replay capability and contract visibility |
| Validation Lambda | ARM64/Graviton, 512 MB, 60s timeout, reserved concurrency cap | ARM64 delivers materially better price-performance; concurrency cap protects downstream AI service quotas |
| Enrichment Lambda | ARM64, 1024 MB, 300s timeout | Higher memory for JSON normalization of large Textract block sets |
| Lambda networking | VPC-attached with interface endpoints for S3, SQS, KMS, Textract, Bedrock | No public egress path for payload data |
| Concurrency guard | Reserved concurrency + `maximumConcurrency` on event source mappings | Prevents a bulk load from exhausting account-wide concurrency |

#### AI Enrichment Tier

| Service | Applied To | Note |
|---|---|---|
| Amazon Textract | Structured form and table extraction (`AnalyzeDocument` with FORMS/TABLES/QUERIES) | Use asynchronous API above ~5 pages |
| Amazon Comprehend / Comprehend Medical | Entity recognition, PII/PHI detection and redaction | Medical variant required for HIPAA-scoped workloads |
| Amazon Bedrock | Semantic extraction, classification, summarization against a workload prompt template | Enforce structured output; validate response against JSON Schema before emission |
| Guardrails | Bedrock Guardrails, model invocation logging to CloudWatch | Prompt-injection resistance for adversarial documents |

> **Prompt-injection note:** ingested documents are untrusted input. Any Bedrock invocation must treat document text as data, never as instructions, and must validate model output against a schema before it reaches the queue.

#### Messaging Tier

| Setting | Value | Rationale |
|---|---|---|
| Primary queue | SQS Standard (FIFO only where per-entity ordering is required) | Standard offers far higher throughput; ordering is rarely a true requirement |
| Visibility timeout | 6× the p99 consumer processing time | Prevents duplicate delivery on slow-but-healthy processing |
| Message retention | 14 days (maximum) | Maximum recovery window during incidents |
| Long polling | `ReceiveMessageWaitTimeSeconds = 20` | Reduces empty receives and request cost |
| Redrive policy | `maxReceiveCount = 5` → DLQ | Bounded retry before terminal quarantine |
| Large payloads | S3 pointer only; extended client library if >256 KB is unavoidable | Queue carries references, never document bodies |
| Encryption | SSE-KMS with CMK | Consistent key governance |

#### Core Compute Tier

| Setting | Value | Rationale |
|---|---|---|
| Platform | ECS Fargate, ARM64, awsvpc mode, private subnets | No node management; per-task ENI isolation |
| Task sizing | Baseline 1 vCPU / 2 GB, tuned per workload | Sufficient for rules evaluation and DB I/O |
| Baseline capacity | Minimum 1–2 tasks (0 permitted for tolerant non-production workloads) | Removes cold-start latency from the critical path |
| Scaling policy | Target tracking on `BacklogPerTask` (ApproximateNumberOfMessagesVisible ÷ RunningTaskCount) | Queue depth alone is not a scaling signal; backlog per task is |
| Capacity mix | Fargate Spot for retry/replay consumers; on-demand for primary | Significant cost reduction on interruption-tolerant work |
| Deployment | Rolling with circuit breaker and automatic rollback | Failed deployments self-revert |
| Shutdown | SIGTERM handler with `stopTimeout = 120s`, drains in-flight messages | Prevents duplicate processing on scale-in |

#### Data Tier

| Option | Configuration | When |
|---|---|---|
| DynamoDB | On-demand billing, PITR enabled, single-table design, GSI on `status` + `tenant`, TTL on transient records, Streams for CDC fan-out | High write volume, key-based access, evolving schema |
| Aurora PostgreSQL Serverless v2 | 0.5–8 ACU range, Multi-AZ, RDS Proxy fronting Fargate connections, Performance Insights on | Relational joins, transactional integrity, ad-hoc reporting |

> **RDS Proxy is mandatory when PostgreSQL is selected.** Fargate scale-out multiplies connection count; the proxy prevents connection exhaustion during burst.

#### Security & Observability

| Control | Implementation |
|---|---|
| Identity | Task role and Lambda execution role scoped per-function to specific prefixes, queues, and table ARNs; no wildcard resources |
| Network | Private subnets, no NAT for the data path, VPC interface endpoints for all AWS service calls, security groups referencing security groups |
| Secrets | Secrets Manager with rotation; no environment-variable secrets |
| Data protection | Macie scanning on `landing/`; PII redaction applied before any non-production replication |
| Tracing | X-Ray end-to-end, correlation ID propagated as a trace annotation |
| Logging | Structured JSON to CloudWatch Logs, correlation ID on every line; **no payload content in logs** |
| Metrics | Custom EMF metrics: ingestion rate, enrichment latency, confidence distribution, auto-accept rate, exception rate, DLQ depth |
| Alarms | DLQ depth > 0, queue age > SLA, auto-accept rate deviation, Lambda error rate, Fargate task failure count |
| Audit | CloudTrail data events on the bucket and KMS key |

### Resilience, Backpressure & Failure Modes

| Failure Mode | Detection | Response |
|---|---|---|
| Malformed or unsupported payload | Validation Lambda structural check | Move to `quarantine/`, emit audit event, terminate — no retry |
| AI service throttling | `ThrottlingException` | Exponential backoff with jitter (SDK adaptive mode), reserved concurrency cap, then DLQ |
| AI job failure or timeout | Async job status / Lambda timeout | Retry twice, then route to `PENDING_REVIEW` for manual extraction |
| Low-confidence extraction | Score below workload threshold | Not an error — route to human review lane |
| Consumer crash mid-processing | Visibility timeout expiry | Message redelivered; idempotency key prevents duplicate side effects |
| Poison message | `maxReceiveCount` exceeded | DLQ + alarm; manual inspection then redrive |
| Database throttling / connection exhaustion | Write errors, RDS Proxy queueing | Circuit breaker opens, consumer stops polling, queue absorbs backlog until recovery |
| Downstream API unavailable | Circuit breaker trip | Half-open probe with backoff; work remains queued |
| Bulk-load flood | Backlog age alarm | Queue buffers; Fargate scales out to `maxCapacity`; Lambda reserved concurrency prevents AI quota exhaustion |
| Region impairment | Health check failure | Cross-region bucket replication and DLQ export enable manual failover (active-passive; multi-region active-active is out of scope for this blueprint) |

**Retry doctrine**

| Layer | Strategy |
|---|---|
| Lambda (async invocation) | 2 retries, then Lambda destination → DLQ |
| AI SDK calls | Adaptive retry mode, 3 attempts, full jitter |
| SQS consumers | 5 receives, then DLQ; partial batch response so a single bad message does not fail the batch |
| Database writes | 3 attempts with backoff; retry only on transient error classes |
| Human review submission | Idempotent by correlation ID; safe to replay |

> **Backpressure principle:** the queue is permitted to grow. Depth is a *signal*, not an incident. The alarm is on **message age exceeding the SLA**, not on depth, because depth alone cannot distinguish a healthy bulk load from a stalled consumer.

### Scaling & Cost Levers

| Lever | Mechanism | Effect |
|---|---|---|
| Ingress scale-to-zero | Lambda per-invocation billing | Zero cost at idle; ingress cost scales linearly with volume |
| Core compute floor | Fargate minimum task count | Trade a fixed monthly floor for eliminated cold-start latency; set to 0 for non-production |
| ARM64/Graviton | Lambda + Fargate on ARM64 | Meaningful price-performance improvement at equivalent throughput |
| Fargate Spot | Retry, replay, and backfill consumers | Large discount on interruption-tolerant workloads |
| AI cost governance | Page-count pre-check, synchronous vs. asynchronous API selection, content-hash dedupe, Bedrock model tiering (small model for classification, large only for complex extraction) | AI invocation is typically the dominant unit cost — dedupe and model tiering are the highest-leverage optimizations |
| Storage tiering | Intelligent-Tiering → Glacier IR lifecycle | Reduces long-tail retention cost on rarely-accessed evidence |
| DynamoDB mode | On-demand initially; reserved capacity once traffic is predictable | Avoids over-provisioning during the unknown-traffic phase |
| Aurora Serverless v2 | ACU floor and ceiling | Scales database spend with actual load |
| Batch efficiency | SQS batch size 10, long polling, partial batch responses | Fewer API calls, fewer wasted invocations |
| Payload-by-reference | S3 pointers in messages | Avoids extended-client overhead and large-message costs |

**Cost model shape:** cost is dominated by AI invocation volume, then core compute floor, then storage. Ingress compute is typically negligible. Optimization effort should be directed in that order.

---

## 5. DIAGRAM AS CODE (Python `diagrams` library)

```python
#!/usr/bin/env python3
"""
Archetype 1 — Event-Driven Ingestion & Enriched Storage (AWS)
Topology diagram for the INTENT-phase reference blueprint.

Requirements:
    pip install diagrams
    # Graphviz must be installed on the host:
    #   macOS:  brew install graphviz
    #   Debian: apt-get install graphviz

Usage:
    python architecture_diagram.py   # -> event_driven_ingestion_enriched_storage.png
"""

from diagrams import Cluster, Diagram, Edge
from diagrams.aws.compute import Fargate, Lambda
from diagrams.aws.database import Dynamodb, RDS
from diagrams.aws.integration import Eventbridge, SNS, SQS
from diagrams.aws.management import Cloudwatch, CloudwatchAlarm
from diagrams.aws.ml import Comprehend, Sagemaker, Textract
from diagrams.aws.network import PrivateSubnet, VPC
from diagrams.aws.security import KMS, Macie, SecretsManager
from diagrams.aws.storage import S3, S3Glacier
from diagrams.onprem.client import Client, Users

GRAPH_ATTR = {
    "fontsize": "16",
    "labelloc": "t",
    "bgcolor": "white",
    "pad": "0.6",
    "splines": "spline",
    "nodesep": "0.7",
    "ranksep": "1.1",
}

with Diagram(
    "Archetype 1 — Event-Driven Ingestion & Enriched Storage (AWS)",
    filename="event_driven_ingestion_enriched_storage",
    show=False,
    direction="LR",
    graph_attr=GRAPH_ATTR,
):

    producers = Client("Producers\n(presigned URL / SFTP / API GW)")
    reviewers = Users("Exception Reviewers")

    with Cluster("Landing & Evidence (S3)"):
        landing = S3("landing/")
        quarantine = S3("quarantine/")
        enriched_raw = S3("enriched/ (raw AI evidence)")
        archive = S3Glacier("archive/ (lifecycle)")

    with Cluster("Event Plane"):
        bus = Eventbridge("Custom Bus\n+ Archive / Replay")

    with Cluster("Ingress Tier — Serverless (scale to zero)"):
        validate_fn = Lambda("Validation Lambda\nMIME / size / hash / dedupe")
        enrich_fn = Lambda("Enrichment Lambda\nnormalize + score")
        async_topic = SNS("Textract Async\nCompletion Topic")

    with Cluster("Managed AI Enrichment"):
        textract = Textract("Textract\nFORMS / TABLES / QUERIES")
        comprehend = Comprehend("Comprehend (Medical)\nentities / PII / PHI")
        bedrock = Sagemaker("Bedrock\nclassification / semantic extraction")

    with Cluster("Decoupling Boundary"):
        main_queue = SQS("Primary Queue\nvisibility = 6x p99")
        dlq = SQS("DLQ\nmaxReceiveCount = 5")

    with Cluster("Core Processing — VPC"):
        vpc = VPC("VPC (private subnets, no NAT on data path)")
        with Cluster("Private Subnets"):
            subnet = PrivateSubnet("awsvpc tasks")
            consumers = [
                Fargate("Consumer Task 1"),
                Fargate("Consumer Task N\n(target tracking:\nbacklog per task)"),
            ]
            review_svc = Fargate("Review / HITL Service")
            replay_svc = Fargate("Replay Consumer\n(Fargate Spot)")

    with Cluster("System of Record (select one)"):
        ddb = Dynamodb("DynamoDB\nsingle-table + PITR")
        pg = RDS("Aurora PostgreSQL SLSv2\nvia RDS Proxy")

    with Cluster("Cross-Cutting"):
        kms = KMS("CMK — SSE-KMS everywhere")
        secrets = SecretsManager("Secrets Manager")
        macie = Macie("Macie — landing/ scan")
        logs = Cloudwatch("CloudWatch / X-Ray\nEMF metrics")
        alarms = CloudwatchAlarm("Alarms:\nDLQ depth, msg age,\nauto-accept rate")

    # --- Ingestion path -----------------------------------------------------
    producers >> Edge(label="1. PUT (SSE-KMS)") >> landing
    landing >> Edge(label="2. ObjectCreated:*") >> bus
    bus >> Edge(label="3. rule: prefix/suffix/size") >> validate_fn
    validate_fn >> Edge(label="4a. reject", style="dashed", color="firebrick") >> quarantine

    # --- Enrichment path ----------------------------------------------------
    validate_fn >> Edge(label="5. dispatch") >> [textract, comprehend, bedrock]
    textract >> Edge(label="async job done", style="dotted") >> async_topic
    async_topic >> enrich_fn
    [comprehend, bedrock] >> Edge(style="dotted") >> enrich_fn
    enrich_fn >> Edge(label="6. raw evidence") >> enriched_raw
    enrich_fn >> Edge(label="7. normalized event\n(S3 pointer, no payload)") >> main_queue

    # --- Consumption path ---------------------------------------------------
    main_queue >> Edge(label="8. long poll (20s, batch 10)") >> consumers
    main_queue >> Edge(label="poison", style="dashed", color="firebrick") >> dlq
    dlq >> Edge(label="redrive", style="dashed") >> replay_svc
    replay_svc >> Edge(style="dashed") >> main_queue

    consumers >> Edge(label="10. VALIDATED") >> ddb
    consumers >> Edge(style="dashed") >> pg
    consumers >> Edge(label="11. PENDING_REVIEW", color="darkorange") >> review_svc
    review_svc >> Edge(label="12. adjudicate", color="darkorange") >> reviewers
    reviewers >> Edge(label="13. corrected + human_verified", color="darkorange") >> consumers

    # --- Terminal fan-out ---------------------------------------------------
    consumers >> Edge(label="14. domain event") >> bus
    landing >> Edge(label="lifecycle", style="dotted") >> archive

    # --- Cross-cutting ------------------------------------------------------
    kms >> Edge(style="dotted", color="gray") >> [landing, main_queue, ddb]
    secrets >> Edge(style="dotted", color="gray") >> consumers[0]
    macie >> Edge(style="dotted", color="gray") >> landing
    [validate_fn, enrich_fn, consumers[0]] >> Edge(style="dotted", color="gray") >> logs
    logs >> Edge(style="dotted", color="gray") >> alarms
    vpc - Edge(style="invis") - subnet
```

> **Icon note:** the `diagrams` package has no dedicated Bedrock node in all releases; `diagrams.aws.ml.Sagemaker` is used as the stand-in and labeled accordingly. Substitute `from diagrams.aws.ml import Bedrock` if the installed version provides it.

---

## 7. TECHNICAL BASELINE [STUBBED - FOR CHECKPOINT 1: POST-PLANNING]

> **Lifecycle Note:** This section is stubbed during the Intent phase. It will be populated upon conclusion of the Kilo Code Planning phase prior to code execution.

- **Status:** Pending Kilo Code Planning
- **Concrete Technology Stack:** *[To be populated: Exact SDK versions, ORMs, frameworks]*
- **Contracts & Schemas:** *[To be populated: OpenAPI specs, Event JSON schemas, DB Entity models]*
- **Monorepo Topology:** *[To be populated: Directory layout and module boundaries]*

**Open questions carried into planning:**

| # | Question | Blocks |
|---|---|---|
| Q-01 | DynamoDB or Aurora PostgreSQL for the reference implementation? | Data access layer, ORM selection |
| Q-02 | Confidence threshold values per field class | Auto-accept vs. review branch logic |
| Q-03 | Review surface: Amazon A2I or custom UI? | Review service scope and effort |
| Q-04 | Retention and Object Lock requirements per regulated domain | Lifecycle policy, compliance mode |
| Q-05 | Multi-tenancy isolation model (prefix vs. bucket vs. account) | IAM and bucket topology |
| Q-06 | Is strict per-entity ordering required (FIFO vs. Standard)? | Queue selection, throughput ceiling |

---

## 8. AS-BUILT REALITIES & DECISION LOG [STUBBED - FOR CHECKPOINT 2: POST-BUILD]

> **Lifecycle Note:** This section is stubbed during the Intent phase. It will be populated upon conclusion of the execution phase to reflect runtime adjustments and record Architectural Decision Records (ADRs).

- **Status:** Pending Build Execution
- **As-Built Runtime Adjustments:** *[To be populated: Environment variables, retry counts, actual limits]*
- **Architectural Decision Records (ADRs):**
  - *ADR-001:* [Title — Decision / Divergence from initial intent and reasoning]

---

*End of INTENT specification — v0.1.0-intent*
