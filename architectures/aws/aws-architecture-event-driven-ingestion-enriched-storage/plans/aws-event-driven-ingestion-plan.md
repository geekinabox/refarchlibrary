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
- [ ] Create Validation Lambda with security scanning
- [ ] Integrate Textract/Comprehend Medical APIs
- [ ] Implement normalized event schema
- [ ] Configure SQS queue with DLQ (maxReceiveCount=5)

**Phase 3: Core Processing (4 days)**
- [ ] Develop Fargate consumer with idempotency
- [ ] Implement auto-accept vs. review logic
- [ ] Configure CloudWatch alarms

**Phase 4: Resilience & Security (2 days)**
- [ ] Apply security contexts (`runAsNonRoot: true`)
- [ ] Configure resource requests/limits
- [ ] Implement secret injection

### Validation Criteria:
- ✅ Throughput: 1000 docs/min at peak
- ✅ Resilience: Handle 50x normal load
- ✅ Security: Zero high-severity vulnerabilities

### Phase 1 Implementation Notes (2026-08-06):
- **Terraform root**: `infrastructure/terraform/` — shared `versions.tf`, `providers.tf`, `locals.tf`, `variables.tf`, `outputs.tf`
- **Module** `modules/ingestion-storage/`: KMS key + alias, S3 bucket with versioning/encryption/policy/lifecycle/EventBridge notification
- **Module** `modules/ingestion-ingress/`: Presigned URL Lambda (Lambda Function URL, AWS_IAM auth), Validation Lambda (EventBridge-triggered, placeholder for Phase 2), EventBridge custom bus + archive + S3 ObjectCreated rules
- **Environment** `environments/dev/us-east-1/app/`: wires modules, `terraform.tfvars.example` with placeholder VPC/subnet IDs
- **Lambda source** `apps/presigned-url-lambda/`: `index.js` (presigned URL generator), `validation.js` (stub), `package.json`
- **TFLint** config at `.tflint.hcl` with AWS ruleset
- **Tests** scaffold at `tests/storage_test.tf` (module-only validation)
- **Carry-over for Phase 2**: Validation Lambda needs enrichment business logic, SQS queue integration, AI service integration (Textract/Comprehend), normalized event schema enforcement
- **Prerequisite for apply**: VPC and subnets must exist; update `terraform.tfvars` with real VPC/subnet IDs before `terraform init`/`plan`

## 8. AS-BUILT REALITIES & DECISION LOG [STUBBED - FOR CHECKPOINT 2: POST-BUILD]

> **Lifecycle Note:** This section is stubbed during the Intent phase. It will be populated upon conclusion of the execution phase to reflect runtime adjustments and record Architectural Decision Records (ADRs).

- **Status:** Pending Build Execution
- **As-Built Runtime Adjustments:** *[To be populated: Environment variables, retry counts, actual limits]*
- **Architectural Decision Records (ADRs):**
  - *ADR-001:* [Title — Decision / Divergence from initial intent and reasoning]