

You are operating in **Planning Mode**. Do not write or generate any implementation code. Your sole task is to analyze the attached/specified architecture specification file and create a new [name-]PLAN file withteh content for implementation plan for this architecture add a concrete, logically sequenced implementation plan and task list.

### Planning Instructions & Governance Constraints

1. **No Code Generation:** Focus entirely on blueprinting, task breakdown, and technical stack selection.
2. **Logical Sequence & Grouping:** Structure the implementation plan into appropriately major, grouped sections that we will step through sequentially once we begin coding.
3. **Respect Governance & Best Practices:** Adhere to the Terraform (`/TERRAFORM_BEST_PRACTICES.md`) and Kubernetes (`/KUBERNETES_BEST_PRACTICES.md`) standards located in the project root:


* **Directory Structure:** Assume Terraform files live under `infrastructure/terraform/` (organized by environment/modules) and K8s manifests under `infrastructure/k8s/` (organized by `base/` and `overlays/` or Helm charts).


* **Naming & Tagging:** Ensure resource planning follows kebab-case naming (`<prefix>-<application>-<environment>-<purpose>`) and includes standard default tags/labels (`Project`, `Environment`, `ManagedBy = "terraform"`, `app.kubernetes.io/*`).


* **Security & State:** Mandate remote state locking, non-root container security contexts (`runAsNonRoot: true`), explicit resource requests/limits, and dynamic secret injection (no plain-text secrets in manifests/code).




4. **Resolve Open Questions:** Address and make definitive engineering choices for the open questions listed in Section 7 of the intent spec (Q-01 through Q-06), documenting your rationale:
* *Select the System of Record:* Choose between DynamoDB single-table design or Aurora PostgreSQL Serverless v2 with RDS Proxy.
* *Establish Standards:* Define confidence thresholds, multi-tenancy isolation model (prefix vs. bucket), queue type (Standard vs. FIFO), and review surface approach.


5. **Target Deliverables in Section 7:** Populate Section 7 of the file with:
* **Concrete Technology Stack:** Exact infrastructure-as-code tools, runtime versions, SDKs, and frameworks.
* **Contracts & Schemas:** Core event JSON schema structures, S3 key layout definitions, and database entity models.
* **Monorepo / Project Topology:** Directory layout and module boundaries matching our Terraform and K8s standards.


* **Sequenced Implementation Tasks:** Broken down into major thematic phases (e.g., Phase 1: Storage & Ingress, Phase 2: Enrichment Pipeline, Phase 3: Consumer & Core Logic, Phase 4: Observability & Resilience) with clear dependencies.  You can add new phases and order as is appropriate this is just an examples.

create tasks for these phases with [] checkboxes that can be filled later during actual coding 


do not change the prereq intent document