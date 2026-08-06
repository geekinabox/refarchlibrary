# Kubernetes Best Practices

## Scope

Use Declarative Infrastructure as Code (Helm, Kustomize, or raw Kubernetes manifests) for all cluster workloads and configurations created by this project. Avoid creating, modifying, or deleting cluster resources manually using `kubectl edit`, `kubectl exec` patches, or direct dashboard edits unless troubleshooting. Import or export any lasting manually created resource into version-controlled manifests.

## Safety

- Never store plain-text secrets, passwords, API tokens, TLS private keys, or cloud credentials in Kubernetes manifests, Helm value files, ConfigMaps, or Git.
- Use encrypted or external secret management solutions (e.g., External Secrets Operator, Sealed Secrets, Vault, or Cloud KMS secret sync) to inject secrets dynamically.
- Never commit `*.key`, `*.pem`, unencrypted secret manifests, local kubeconfig files (`.kube/config`), or temporary port-forward scripts.
- Always run `kubectl diff` or `helm diff` before applying changes to live clusters.
- Review resource definitions for proper `resources.requests` and `resources.limits` to prevent OOMKills and noisy-neighbor issues.
- Do not run workloads as `root` (UID 0). Enforce non-root security contexts (`runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`).
- Do not deploy workloads without readiness and liveness probes configured.
- Restrict cluster-wide administrative privileges. Avoid cluster-admin ClusterRoles unless strictly required for infrastructure operators.

## Required Workflow

Run commands from the deployment manifest directory (`infrastructure/k8s/` relative to project root, or `../infrastructure/k8s` when working from a file inside `plans/`):

### For Kustomize (Declarative Native)
```text
kubectl kustomize overlay/dev/ | kubectl diff -f -
kubectl apply -k overlay/dev/
```

### For Helm (Package Managed)
```text
helm lint charts/<chart-name>
helm diff upgrade <release-name> charts/<chart-name> -f values-dev.yaml
helm upgrade --install <release-name> charts/<chart-name> -f values-dev.yaml --namespace <target-namespace>
```

For shared or production clusters, require pull request review of code, rendered manifests, and diff output before applying via GitOps (e.g., ArgoCD, Flux) or manual CI/CD pipelines.

## File Organization

The root directory housing Kubernetes configurations is `infrastructure/k8s/`. When authoring plan/intent files located within a `plans/` directory, assume the root Kubernetes directory is located at `../infrastructure/k8s`.

The repository structure for Kubernetes manifests should follow standard industry patterns depending on tool choice:

### Standard Structure (Kustomize / Raw Manifests)

```text
infrastructure/k8s/
├── base/
│   ├── kustomization.yaml
│   ├── deployment.yaml
│   ├── service.yaml
│   ├── configmap.yaml
│   ├── hpa.yaml
│   └── network-policy.yaml
├── overlays/
│   ├── dev/
│   │   ├── kustomization.yaml
│   │   ├── replica_count.yaml
│   │   └── configmap-env.yaml
│   └── prod/
│       ├── kustomization.yaml
│       ├── replica_count.yaml
│       └── resource_limits.yaml
└── charts/                  # Optional: custom Helm charts when applications are packaged
    └── <app-name>/
        ├── Chart.yaml
        ├── values.yaml
        ├── values-dev.yaml
        ├── values-prod.yaml
        └── templates/
            ├── deployment.yaml
            ├── service.yaml
            ├── ingress.yaml
            └── _helpers.tpl
```

Split manifests by API kind (`deployment.yaml`, `service.yaml`, `ingress.yaml`, `serviceaccount.yaml`, `network-policy.yaml`). Do not combine all resource definitions into a single unorganized file.

## Naming Standard

Use lowercase kebab-case for all Kubernetes resource names, metadata labels, and namespace definitions:

```text
<prefix>-<application>-<environment>-<purpose>
```

Examples:

```text
patter-api-dev-app
patter-ingress-prod-gateway
patter-worker-test-processor
```

Rules:

- Project prefix: `[project name]` (e.g., `patter`).
- Environments: `dev`, `test`, `stage`, and `prod`.
- Use only lowercase letters, numbers, and hyphens (`-`).
- Keep names meaningful and within standard Kubernetes metadata character limits (63 characters max for RFC 1123 label compatibility).
- Do not embed passwords, sensitive keys, or developer personal names in manifest names or labels.
- Kubernetes resource keys in YAML use standard camelCase fields (`spec.template.spec.containers`), while metadata keys/labels use DNS-subdomain notation (`app.kubernetes.io/name`).

## Standard Labels and Annotations

Apply the standard [Kubernetes Recommended Labels](https://kubernetes.io/docs/concepts/overview/working-with-objects/common-labels/) to every resource manifest:

```yaml
metadata:
  labels:
    app.kubernetes.io/name: "patter-api"
    app.kubernetes.io/instance: "patter-api-dev"
    app.kubernetes.io/component: "backend"
    app.kubernetes.io/part-of: "patter"
    app.kubernetes.io/managed-by: "kustomize" # or "helm" / "argocd"
    app.kubernetes.io/version: "1.2.0"
    environment: "dev"
```

Include ownership and operational annotations when available (`app.kubernetes.io/created-by`, `prometheus.io/scrape`).

## Resource Management & Autoscaling

- Define explicit `requests` (CPU and memory) for every container to enable deterministic scheduling.
- Set `limits` to guard against runaway memory leaks (OOMKill limits).
- Use `HorizontalPodAutoscaler` (HPA) definitions for production workloads based on CPU/memory utilization or custom metrics.
- Configure Pod Disruption Budgets (`PodDisruptionBudget`) for mission-critical services to maintain availability during node drains/upgrades.

## State & Storage

- Workloads should remain stateless whenever possible.
- Store stateful data using `StatefulSets` and dynamic volume provisioners (`PersistentVolumeClaims`), avoiding hardcoded host paths (`hostPath`).
- Never copy secret keys or persistent volumes manually between environments.

## Quality & Governance

- Validate all Kubernetes manifests against JSON schemas (e.g., `kubeconform` or `kubeval`).
- Enforce policy-as-code linting (e.g., `conftest`, `checkov`, or `kyverno`) to verify compliance with security practices prior to merge.
- Use explicit container image tags (`image: repo/app:v1.2.0` or immutable digests `@sha256:...`). Never rely on `:latest` in production.
- Isolate workloads logically using dedicated `Namespaces` and enforce boundary controls via `NetworkPolicies`.
- Keep environment configurations consistent by altering parameters through Helm `values.yaml` files or Kustomize overlays rather than duplicating base manifest definitions.
- Update this document when the team adopts new Kubernetes platform standards.
