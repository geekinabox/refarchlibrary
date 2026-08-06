# Terraform Best Practices

## Scope

Use Terraform for all cloud infrastructure created by this project. Avoid creating or modifying resources manually in cloud web consoles (AWS, Azure, GCP, etc.) or with direct cloud CLI commands unless troubleshooting. Import any lasting manually created resource into Terraform.

## Safety

- Never store cloud credentials, access keys, secret keys, service account keys, passwords, tokens, or private keys in Terraform files, variable files, state, outputs, or Git.
- Use native CLI profiles, managed identities, workload identity federation, IAM roles, or a secrets manager for authentication.
- Never commit `*.tfvars`, state files, plan files, crash logs, or the `.terraform/` directory.
- Review every saved plan before applying it.
- Do not run `terraform destroy` without explicit approval.
- Do not use `-auto-approve` for production changes.
- Do not edit Terraform state manually. Use Terraform state commands when necessary.
- Grant IAM permissions according to least privilege. Do not use cloud platform root or super-admin accounts.

## Required Workflow

Run commands from the Terraform root directory (`infrastructure/terraform/` relative to project root, or `../infrastructure/terraform` when working from a file inside `plans/`):

```text
terraform fmt -recursive
terraform init
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
```

For shared or production infrastructure, require review of both the code and plan before applying.

## File Organization

- `versions.tf`: required Terraform and provider versions.
- `providers.tf`: provider configuration and default tags/labels.
- `main.tf`: primary resources and module calls.
- `variables.tf`: input variables.
- `outputs.tf`: useful, non-sensitive outputs.
- `locals.tf`: derived names, tags/labels, and reusable values.
- `data.tf`: data sources.
- `backend.tf`: remote state configuration.
- `terraform.tfvars.example`: documented non-secret example values.
- `modules/`: reusable modules once repeated infrastructure appears.

Split large configurations by responsibility, such as `network.tf`, `storage.tf`, and `iam.tf`. Do not create a file for every individual resource.

The root directory housing these configurations is `infrastructure/terraform/`. When authoring plan/intent files located within a `plans/` directory, assume the root Terraform directory is located at `../infrastructure/terraform`.

The directory structure for Terraform code should follow a standard pattern, such as:

```text
infrastructure/terraform/
├── environments/
│   ├── dev/
│   │   └── <region>/
│   │       ├── app/
│   │       │   ├── main.tf
│   │       │   ├── variables.tf
│   │       │   └── ...
│   │       └── network/
│   │           ├── main.tf
│   │           ├── variables.tf
│   │           └── ...
│   └── prod/
│       └── <region>/
│           ├── app/
│           │   ├── main.tf
│           │   ├── variables.tf
│           │   └── ...
│           └── network/
│               ├── main.tf
│               ├── variables.tf
│               └── ...
└── modules/
    └── <module_name>/
        ├── main.tf
        ├── variables.tf
        └── ...
```

This structure separates environments, regions, and different components of the infrastructure (e.g., app, network). It also promotes the use of reusable modules.

## Naming Standard

Use lowercase kebab-case for cloud resource names:

```text
<prefix>-<application>-<environment>-<purpose>[-<region>][-<suffix>]
```

Examples:

```text
patter-dev-assets
patter-prod-api-us-east-1
patter-dev-uploads-a1b2c3
```

Rules:

- Project prefix: `[project name]` (e.g., `patter`).
- Environments: `dev`, `test`, `stage`, and `prod`.
- Use only lowercase letters, numbers, and hyphens unless a specific cloud service requires another format.
- Keep names meaningful and within provider- or service-specific length limits.
- Add a random suffix only when global uniqueness is required (e.g., cloud storage buckets, storage accounts).
- Do not place subscription/account IDs, credentials, personal names, or sensitive information in resource names.
- Terraform resource labels, variables, locals, and outputs use `snake_case`.
- Use descriptive Terraform labels such as `resource_type.frontend_assets`, not `resource_type.resource1`.

## Standard Tags and Labels

Apply these standard key-value tags or labels to every cloud resource that supports them:

```hcl
Project     = "[project name]"
Environment = "dev"
ManagedBy   = "terraform"
```

Add `Owner`, `Service`, and `CostCenter` when those values are established. Define common tags/labels once in provider default settings (`default_tags` / `default_labels`) or locals.

## Variables and Outputs

- Give every variable a type and description.
- Use validation for constrained inputs such as environment names.
- Provide defaults only when a safe default exists.
- Mark secret variables and outputs as `sensitive = true`, while recognizing that sensitive values can still be stored in state.
- Output only values needed by users, deployments, or other Terraform configurations.

## State

- Local state is acceptable only during initial experimentation.
- Before collaboration or production, migrate state to a protected remote backend (e.g., AWS S3 with DynamoDB locking, Azure Blob Storage, GCP Cloud Storage) with encryption, versioning, locking, and restricted access.
- Use separate state for each environment.
- Never copy state files between environments.

## Versions and Modules

- Declare a compatible Terraform version.
- Pin provider versions with bounded constraints and commit `.terraform.lock.hcl`.
- Use trusted modules and pin module versions or commit references.
- Prefer small modules built around a cohesive capability rather than wrappers around single resources.

## Quality

- Format and validate every change.
- Inspect provider documentation instead of guessing resource arguments.
- Add lifecycle protections such as `prevent_destroy` only where accidental deletion would be costly.
- Avoid broad `ignore_changes`; document any necessary exception.
- Keep environments consistent by varying inputs rather than copying configurations.
- Update this document when the team adopts new conventions.
