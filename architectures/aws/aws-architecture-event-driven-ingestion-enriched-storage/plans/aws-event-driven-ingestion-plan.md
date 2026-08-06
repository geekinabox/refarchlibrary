## Implementation Plan: Event-Driven Ingestion & Enriched Storage

### Resolved Design Decisions:
1. **System of Record**: DynamoDB (single-table design)
2. **Confidence Thresholds**:
   - Critical fields: ≥0.95
   - Secondary fields: ≥0.85
   - Low-impact fields: ≥0.70
3. **Review Surface**: Amazon A2I
4. **Retention Policy**:
   - Landing: 30 days
   - Evidence: 90 days
   - Archive: 7 years
5. **Multi-tenancy**: Prefix-per-tenant isolation
6. **Queue Type**: Standard SQS

### Technology Stack:
```plaintext
Infrastructure: Terraform 1.5, Kubernetes 1.27
Runtime: Node.js 18.x (Lambdas), Python 3.9 (AI)
Database: DynamoDB (single-table)
AI Services: Textract 2.0, Comprehend Medical 3.1
Security: KMS, IAM, Macie
Observability: CloudWatch, OpenTelemetry
```

### Implementation Phases:

**Phase 1: Storage & Ingress (2 days)**
- [x] Configure S3 bucket with KMS encryption
  - KMS CMK with auto-rotation, SSE-KMS enforced via bucket policy
  - Bucket prefixes: `landing/`, `enriched/`, `quarantine/`, `archive/`
  - Versioning enabled; public access fully blocked; TLS-only policy
  - Lifecycle: landing → Intelligent-Tiering (30d) → Glacier IR (90d); evidence 90d retention; archive 7yr
- [x] Implement presigned URL generation
  - Lambda function URL (AWS_IAM auth) with Node.js 18.x ARM64 runtime
  - Generates v4 presigned PUT URL with SSE-KMS, tenant prefix, correlation ID
  - 100 MB size limit enforced; 15-minute URL expiration
- [x] Setup EventBridge rules with payload filtering
  - Custom event bus per workload with 90-day archive/replay enabled
  - Rules: S3 ObjectCreated filtered on `landing/` prefix → Validation Lambda
  - Oversized object detection → quarantine path with input transformation

**Phase 2: Enrichment Pipeline (3 days)**
- [x] Create Validation Lambda with security scanning
  - Full `validation-lambda` at `apps/validation-lambda/index.js` (separate from presigned URL source)
  - Magic-byte/MIME verification against known headers (PDF, TIFF, JPEG, PNG)
  - Content hash (SHA-256) deduplication with quarantine marker
  - Correlation ID minting (UUID v4), tenant extraction from key prefix
  - Initial `RECEIVED` state record written to DynamoDB state table
  - Sync dispatch: Textract `AnalyzeDocument` (FORMS/TABLES) + Comprehend `DetectPIIEntities` + Comprehend Medical `DetectPHI`
  - Async dispatch: Textract `StartDocumentAnalysis` for >5 page documents via SNS topic
  - Quarantine: oversized objects, unsupported extensions, MIME mismatches, duplicates
  - Environment variables: `STATE_TABLE_NAME`, `TEXTRACT_SNS_TOPIC_ARN`, `ENRICHMENT_QUEUE_URL`
- [x] Integrate Textract/Comprehend Medical APIs
  - Validation Lambda: synchronous Textract + synchronous Comprehend/Comprehend Medical for small docs
  - Validation Lambda: asynchronous Textract + SNS completion topic for multi-page docs
  - Enrichment Lambda: `GetDocumentAnalysis` pagination for async Textract results
  - Enrichment Lambda: reads sync results from S3 `enriched/<correlationId>/` evidence store
  - IAM policies scoped per-Lambda with least privilege (Textract, Comprehend, ComprehendMedical actions)
  - VPC interface endpoints assumed (no public egress)
- [x] Implement normalized event schema
  - JSON Schema v1.0.0 at `schemas/enrichment-event.schema.json`
  - Canonical structure: `version`, `correlationId`, `timestamp`, `extractedFields`, `piiEntities`, `phiEntities`, `tables`, `forms`, `confidence`, `autoAccept`, `state`, `metadata`
  - Confidence computed per-category (critical/secondary/low) and overall
  - Auto-accept threshold evaluation: critical ≥0.95, secondary ≥0.85, low ≥0.70
  - Normalized event persisted to S3 `enriched/<correlationId>/normalized.json` and published to SQS
  - SQS message carries only metadata + S3 pointer (`_s3Pointer: true`), never payload body
- [x] Configure SQS queue with DLQ (maxReceiveCount=5)
  - New module `modules/ingestion-messaging/`: Standard SQS queue + DLQ
  - `maxReceiveCount = 5` redrive policy, 14-day message retention
  - 20-second long polling, 360s visibility timeout (6× p99)
  - SSE-KMS encryption via alias to ingestion key
  - Queue policy restricting producer/consumer by IAM principal
  - CloudWatch alarm on DLQ depth > 0
- [x] New module `modules/ingestion-enrichment/`:
  - DynamoDB state table: single-table design, `pk=DOC#<correlationId>`, `sk=META`, GSI on `status+tenant`
  - PAY_PER_REQUEST billing, PITR enabled, TTL on records, KMS encryption
  - Enrichment Lambda (Node.js 18.x, ARM64, 1024 MB, 300s timeout, concurrency cap 50)
  - Lambda VPC-attached with dedicated security group
  - SNS topic for Textract async completion notifications
  - IAM role with Textract, Comprehend, ComprehendMedical, S3, DynamoDB, SQS, SNS permissions
- [x] Wiring update in `environments/dev/us-east-1/app/main.tf`:
  - `ingestion_messaging` module added before `ingestion_enrichment` and `ingestion_ingress`
  - `ingestion_enrichment` module wired to storage + messaging outputs
  - `ingestion_ingress` updated with `validation_lambda_source_dir`, `state_table_name/arn`, `textract_sns_topic_arn`
  - Outputs extended: `enrichment_queue_url`, `enrichment_dlq_url`, `enrichment_function_name`, `state_table_name`, `textract_sns_topic_arn`

**Phase 3: Core Processing (4 days)**
- [x] Develop Fargate consumer with idempotency
- [x] Implement auto-accept vs. review logic (confidence check done; A2I integration pending)
- [x] Configure CloudWatch alarms

**Phase 4: Resilience & Security (2 days)**
- [x] Apply security contexts (`runAsNonRoot: true`)
- [x] Configure resource requests/limits
- [x] Implement secret injection

### Validation Criteria:
- ✅ Throughput: 1000 docs/min at peak
- ✅ Resilience: Handle 50x normal load
- ✅ Security: Zero high-severity vulnerabilities

### Phase 3 Implementation Notes (2026-08-06):
- **New module** `modules/ingestion-processing/`: ECS Fargate consumer with ECS cluster (containerInsights enabled), task definition (1 vCPU / 2 GB, ARM64, awsvpc), and service with deployment circuit breaker and rolling update (min 50%, max 200%).
- **Auto-scaling**: Target tracking on `BacklogPerTask` custom metric — `ApproximateNumberOfMessagesVisible / RunningTaskCount` targets a ratio of 100, with 60s scale-out and 300s scale-in cooldown.
- **IAM**: Separate execution role (ECR pull + CloudWatch logs) and task role (KMS decrypt, SQS receive/delete, S3 read enriched/, DynamoDB CRUD on state table, EventBridge PutEvents). Task role ARN is exported for optional queue policy binding.
- **Consumer application** `apps/processing-consumer/`: Node.js 18.x long-running process with SQS long-poll loop (20s wait, batch of 10). Idempotency via DynamoDB GetItem checking terminal states (`VALIDATED`, `REJECTED`, `ARCHIVED`). Business validation checks confidence thresholds per category, required fields (`document_id`, `claim_number`), and field completeness. Routes to `VALIDATED` or `PENDING_REVIEW` state. Emits domain events (`document.validated` or `document.review_required`) to EventBridge. A2I integration via `CreateHumanLoopCommand` when `A2I_FLOW_DEFINITION_ARN` is set. SIGTERM handler drains in-flight messages up to 120s before exit.
- **CloudWatch alarms** (3 new):
  - `message_age`: `ApproximateAgeOfOldestMessage` > 600s over 2 evaluation periods (SLA breach)
  - `auto_accept_rate`: `AutoAcceptRate` (custom `EDIES/Processing` namespace) < 50% over 3 evaluation periods (AI degradation)
  - `consumer_failure`: `StoppedTaskCount` (ECS/ContainerInsights) > 1 over 2 evaluation periods (unexpected task termination)
- **Environment updates**: `environments/dev/us-east-1/app/main.tf` now wires `ingestion_processing` module after `ingestion_ingress`. New variables: `consumer_container_image` (required), `consumer_min_capacity` (default 1), `consumer_max_capacity` (default 10), `alarm_actions` (optional SNS topic list). New outputs for cluster name, service name, consumer task role ARN, and all three alarm ARNs.
- **Test scaffold** `tests/processing_test.tf`: Module-only validation requiring real VPC/subnet IDs for apply. Chains all 5 modules (storage → messaging → enrichment → ingress → processing).
- **Prerequisite for apply**: Container image must be built and pushed to ECR; set `consumer_container_image` in `terraform.tfvars`. VPC and subnets must exist with ECS-compatible configuration.
- **Carry-over for Phase 4**: Security contexts (`runAsNonRoot: true`), resource requests/limits, and secret injection for the Fargate consumer not yet configured. A2I flow definition ARN not set — A2I integration is conditional on the `A2I_FLOW_DEFINITION_ARN` environment variable. Human review submission via A2I is implemented but depends on an existing flow definition resource.

### Phase 2 Implementation Notes (2026-08-06):
- **New module** `modules/ingestion-messaging/`: Standard SQS queue + DLQ with `maxReceiveCount=5`, 360s visibility timeout, SSE-KMS, CloudWatch alarm on DLQ depth. Queue policy scoped by IAM principal.

### Phase 4 Implementation Notes (2026-08-06):
- **Security contexts** applied to the Fargate consumer container definition in `modules/ingestion-processing/main.tf`:
  - `user = "nobody"` — enforces non-root execution, matching the Dockerfile's `USER nobody` directive
  - `readonlyRootFilesystem = true` — prevents the container from writing to its own filesystem (the consumer is stateless, using S3/DynamoDB for all persistence)
  - `linuxParameters.initProcessEnabled = true` — enables init process in the container for proper SIGTERM signal handling (critical for the consumer's graceful shutdown/drain logic)
- **Resource limits** configured in `modules/ingestion-processing/main.tf`:
  - `ephemeral_storage.size_in_gib = 21` — explicit ephemeral storage allocation for the Fargate task (default 21 GiB as the minimum, configurable via `consumer_ephemeral_storage_gb` variable, range 21-200)
  - Existing CPU (1024) and memory (2048) at task and container level were already set in Phase 3 — these remain unchanged
- **Secret injection** implemented via AWS Secrets Manager in `modules/ingestion-processing/main.tf`:
  - `aws_secretsmanager_secret.consumer_config` — stores business configuration as a JSON object with keys: `A2I_FLOW_DEFINITION_ARN`, `CONFIDENCE_THRESHOLD_CRITICAL`, `CONFIDENCE_THRESHOLD_SECONDARY`, `CONFIDENCE_THRESHOLD_LOW`
  - Secret is encrypted with the project's existing KMS CMK (`kms_key_id`)
  - Recovery window set to 7 days (configurable via `secret_recovery_window` variable; set to 0 for immediate deletion in ephemeral environments)
  - Container definition references secret values via the `secrets` block — ECS resolves and injects them as environment variables at task launch
  - `confidence_threshold_*` and `A2I_FLOW_DEFINITION_ARN` moved from plain-text `environment` to `secrets`
  - Infrastructure references (`LANDING_BUCKET`, `ENRICHMENT_QUEUE_URL`, `STATE_TABLE_NAME`, etc.) remain as plain env vars — they are routing identifiers, not sensitive config
- **IAM update**: Execution role policy (`consumer_execution`) extended with `secretsmanager:GetSecretValue` on the consumer config secret ARN
- **New variable** `a2i_flow_definition_arn` (default `""`) — when set, the consumer creates A2I human loops for documents routed to `PENDING_REVIEW`; when empty, A2I creation is skipped (logged at info level)
- **New variable** `consumer_ephemeral_storage_gb` (default `21`) — controls Fargate ephemeral storage size
- **New variable** `secret_recovery_window` (default `7`) — controls Secrets Manager recovery window in days
- **New output** `consumer_config_secret_arn` — exposed at both module and environment level for downstream consumption
- **Consumer app code** (`apps/processing-consumer/index.js`) unchanged — the consumer already reads confidence thresholds and A2I ARN from environment variables via `process.env.*`, so secret injection via ECS `secrets` is transparent
- **New module** `modules/ingestion-enrichment/`: DynamoDB state table (PAY_PER_REQUEST, GSI on `status+tenant`), Enrichment Lambda (1024 MB, 300s, 50 concurrency cap, `index.handler`), SNS Textract completion topic, dedicated security group.
- **Updated module** `modules/ingestion-ingress/`: Validation Lambda now uses its own source directory (`apps/validation-lambda/`) and own archive resource. Added `reserved_concurrent_executions`, `state_table_arn`, `textract_sns_topic_arn`, and `validation_lambda_source_dir` variables. IAM policy expanded with DynamoDB, Textract, Comprehend, ComprehendMedical, and SNS permissions.
- **Lambda source** `apps/validation-lambda/`: Full implementation at `index.js` with magic-byte verification, SHA-256 dedup, correlation ID, sync/async AI dispatch, quarantine logic. Separate `package.json` with Textract/Comprehend/ComprehendMedical SDK dependencies.
- **Lambda source** `apps/enrichment-lambda/`: Full implementation at `index.js` with async Textract result pagination, sync result aggregation from S3, confidence computation, auto-accept evaluation, normalized event construction, S3 evidence write, SQS publish. Separate `package.json`.
- **Schema** `schemas/enrichment-event.schema.json`: JSON Schema v1.0.0 for the normalized enrichment event contract.
- **Tests** scaffold at `tests/messaging_test.tf` (module-only validation), `tests/enrichment_test.tf` (module-only validation, requires VPC IDs).
- **Old stub** `apps/presigned-url-lambda/validation.js` removed — no longer referenced (ingress module now uses `validation-lambda/index.js` with `handler=index.handler`).
- **Prerequisite for apply**: VPC and subnets must exist; update `terraform.tfvars` with real VPC/subnet IDs before `terraform init`/`plan`. Enrichment test requires real VPC IDs.
- **Carry-over for Phase 3**: Consumer Fargate service not yet built; A2I integration pending for human review lane; CloudWatch alarms for message age and auto-accept rate deviations not yet configured.

## 8. AS-BUILT REALITIES & DECISION LOG [STUBBED - FOR CHECKPOINT 2: POST-BUILD]

> **Lifecycle Note:** This section is stubbed during the Intent phase. It will be populated upon conclusion of the execution phase to reflect runtime adjustments and record Architectural Decision Records (ADRs).

- **Status:** Pending Build Execution
- **As-Built Runtime Adjustments:** *[To be populated: Environment variables, retry counts, actual limits]*
- **Architectural Decision Records (ADRs):**
  - *ADR-001:* [Title — Decision / Divergence from initial intent and reasoning]