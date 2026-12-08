# Terraform Production Handbook

**Audience:** DevOps engineers moving from console/CI-CD experience to production-grade Infrastructure as Code  
**Primary cloud:** AWS  
**Working environment:** Ubuntu / Linux  
**CI/CD:** GitHub + GitHub Actions  
**Document type:** Production reference + learning companion  
**Status:** Living handbook (start with Phase 1; deepen as you practice)

> **Safety notice:** Many Terraform commands create, change, or destroy **billable AWS resources**. Never run `terraform apply` or `terraform destroy` without reading the plan. Prefer a dedicated AWS account or sandbox for learning. Clean up resources after every practice session.

---

## Table of Contents

1. [What Is Infrastructure as Code (IaC)?](#1-what-is-infrastructure-as-code-iac)
2. [What Is Terraform?](#2-what-is-terraform)
3. [Why Production Teams Use Terraform](#3-why-production-teams-use-terraform)
4. [Manual AWS Console vs Terraform](#4-manual-aws-console-vs-terraform)
5. [Terraform Architecture](#5-terraform-architecture)
6. [Core Workflow](#6-core-workflow)
7. [Installation (Ubuntu / Linux)](#7-installation-ubuntu--linux)
8. [Project Layout (Production Style)](#8-project-layout-production-style)
9. [Language Building Blocks](#9-language-building-blocks)
10. [Complete Command Reference](#10-complete-command-reference)
11. [State Management](#11-state-management)
12. [Providers, Versions, and Lock Files](#12-providers-versions-and-lock-files)
13. [Variables, Locals, and Outputs](#13-variables-locals-and-outputs)
14. [Dependencies and Lifecycle](#14-dependencies-and-lifecycle)
15. [Security Baseline](#15-security-baseline)
16. [Cost Awareness and Cleanup](#16-cost-awareness-and-cleanup)
17. [Production Best Practices (Overview)](#17-production-best-practices-overview)
18. [Learning Roadmap Map](#18-learning-roadmap-map)
19. [Lesson 1 Assignment](#19-lesson-1-assignment)
20. [Glossary](#20-glossary)

---

## 1. What Is Infrastructure as Code (IaC)?

**Infrastructure as Code** means you define servers, networks, load balancers, databases, IAM, and related cloud resources in **version-controlled files**, then apply those files through automation—not by clicking endlessly in a cloud console.

### Why IaC exists in production

| Pain without IaC | What IaC fixes |
|---|---|
| “It works in my account” | Same config for every environment |
| Manual mistakes (wrong SG rule, missed AZ) | Peer-reviewed, repeatable changes |
| Hard to recreate after outage | Rebuild from code + state |
| No audit trail of who changed what | Git history + PR approvals |
| Slow onboarding | New engineers read the repo |

### Common IaC tools (context)

| Tool | Style | Notes |
|---|---|---|
| **Terraform** | Declarative | Cloud-agnostic; huge provider ecosystem; industry default for multi-cloud / AWS platform teams |
| AWS CloudFormation | Declarative | AWS-native |
| Pulumi | Imperative (languages) | Code in TS/Python/Go |
| Ansible | Often procedural | Strong for config management; also used for some provisioning |
| CDK | Constructs → CloudFormation | AWS-focused developer experience |

This handbook focuses on **Terraform + AWS** for production platform work.

---

## 2. What Is Terraform?

**Terraform** is an open-source Infrastructure as Code tool (HashiCorp) that:

1. Reads configuration written in **HCL** (HashiCorp Configuration Language).
2. Talks to cloud APIs through **providers** (for example `hashicorp/aws`).
3. Compares **desired state** (your `.tf` files) with **actual state** (recorded in Terraform state + live cloud).
4. Creates an **execution plan**, then applies only the required create/update/delete operations.

### One-line mental model

> You declare *what* infrastructure should look like. Terraform figures out *how* to reach that shape safely (plan → apply).

### What Terraform is good at

- Provisioning and updating cloud infrastructure (VPC, EC2, ALB, RDS, IAM, ECS, …)
- Multi-environment consistency (dev / staging / prod)
- Team collaboration via Git + remote state + CI/CD
- Drift detection when used with regular plans

### What Terraform is not (alone)

- Not a full application CI/CD replacement (pair with GitHub Actions / Jenkins)
- Not ideal as a long-running configuration agent (prefer cloud-init, Ansible, SSM, etc.)
- Not a secrets manager (use SSM Parameter Store, Secrets Manager, Vault—never commit secrets)
- Not magic against bad architecture; bad designs in code are still bad designs

---

## 3. Why Production Teams Use Terraform

### Real production scenario

A product team needs a new staging environment that mirrors production networking:

- Custom VPC across 2–3 Availability Zones  
- Public subnets (ALB) + private subnets (app / data)  
- NAT Gateway(s)  
- Security groups with least privilege  
- ECS Fargate or Auto Scaling EC2 behind an ALB  
- RDS in private subnets  
- CloudWatch logs/alarms  
- IAM roles with least privilege  

**Without Terraform:** days of console clicks, inconsistent naming, forgotten routes, undocumented SG rules, painful recreation during incidents.

**With Terraform:** one reviewed PR, `plan` in CI, manual approval for prod, reproducible environment in minutes/hours with audit history.

### Why not only the AWS Console?

| Concern | Console-only | Terraform |
|---|---|---|
| Repeatability | Low | High |
| Peer review | Weak | PR + plan output |
| Disaster recovery rebuild | Slow / tribal knowledge | Code + remote state |
| Multi-account scale | Painful | Modules + workspaces/envs |
| Compliance evidence | Screenshots / tickets | Git + CI artifacts |
| Drift visibility | Manual inspection | Regular `plan` / automation |

### Why Terraform specifically (for many DevOps teams)

- **Provider ecosystem:** AWS, Azure, GCP, Kubernetes, GitHub, Datadog, etc.
- **Plan before apply:** see blast radius before change
- **State tracking:** knows what it manages
- **Modules:** reusable building blocks (VPC module, ECS service module)
- **CI/CD friendly:** `fmt`, `validate`, `plan`, gated `apply`
- **Hiring / industry standard:** widely expected in mid/senior DevOps interviews

---

## 4. Manual AWS Console vs Terraform

### Scenario: create one Amazon Linux EC2 instance for a demo app

#### A) Manual console path (typical)

1. Open EC2 → Launch instance  
2. Choose AMI, instance type, key pair  
3. Pick VPC/subnet (or default VPC)  
4. Create/select security group (SSH 22, HTTP 80)  
5. Add tags by hand  
6. Launch  
7. Later: remember what you created, or forget and keep paying  

**Problems in production culture**

- Another engineer cannot reproduce the exact same setup  
- No PR review of security group rules  
- Tags inconsistent → cost allocation broken  
- Destroy/recreate knowledge lives in someone’s head  

#### B) Terraform path (desired)

1. Write HCL declaring instance, SG, tags, subnet  
2. `terraform init`  
3. `terraform plan` → review create actions  
4. `terraform apply` after confirmation  
5. Commit code to Git  
6. Destroy with `terraform destroy` when done (or remove resources from config and apply)

**Minimal conceptual example (Lesson 1 preview — not yet full production networking):**

```hcl
# WARNING: Creates billable AWS resources if applied.
# Use a sandbox account. Destroy after practice.

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "ap-south-1"
}

resource "aws_instance" "demo" {
  ami           = "ami-0abcdef1234567890" # replace with a valid regional AMI
  instance_type = "t3.micro"

  tags = {
    Name        = "tf-lesson1-demo"
    Environment = "learning"
    ManagedBy   = "terraform"
  }
}
```

> Later lessons replace this with VPC, SG, IAM instance profile, user data, and modules. Do **not** treat the snippet above as production-ready.

---

## 5. Terraform Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                     Your .tf configuration                   │
│  (resources, variables, modules, providers, backends)       │
└─────────────────────────────┬───────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                     Terraform Core                           │
│  - Graph of resources                                        │
│  - Plan (diff desired vs state)                              │
│  - Apply (ordered API calls)                                 │
└───────────────┬─────────────────────────────┬───────────────┘
                │                             │
                ▼                             ▼
┌──────────────────────────┐    ┌──────────────────────────────┐
│        Providers         │    │     State backend            │
│  hashicorp/aws, etc.     │    │  local / S3 (+ lock)         │
│  translate HCL → APIs    │    │  tracks real resource IDs    │
└─────────────┬────────────┘    └──────────────────────────────┘
              │
              ▼
┌──────────────────────────┐
│     Cloud APIs (AWS)     │
│  EC2, VPC, IAM, ECS…     │
└──────────────────────────┘
```

### Key components

| Component | Role |
|---|---|
| **Configuration (`.tf`)** | Desired infrastructure declaration |
| **Provider plugins** | Authenticated API clients for AWS (and others) |
| **State file** | Mapping of config addresses → real resource IDs/attributes |
| **Backend** | Where state is stored (local disk vs remote S3, etc.) |
| **Plan** | Proposed create/update/delete operations |
| **Apply** | Executes the plan against the cloud |

---

## 6. Core Workflow

Production mental loop (never skip plan in shared environments):

```text
Write / change .tf
        │
        ▼
terraform fmt          # style
        │
        ▼
terraform init         # providers / modules / backend
        │
        ▼
terraform validate     # syntax + basic config checks
        │
        ▼
terraform plan         # preview blast radius
        │
        ▼
Review plan (human / PR)
        │
        ▼
terraform apply        # mutate cloud (paid / destructive risk)
        │
        ▼
Verify in AWS Console / tests
        │
        ▼
Commit + PR + CI artifacts
```

### Desired state vs actual state

- **Desired:** what your code says should exist  
- **Recorded:** what Terraform state believes exists  
- **Actual:** what AWS currently has  

Healthy operations keep these three aligned. Drift = actual diverged from recorded/desired (someone changed console, failed apply, partial outage, etc.).

---

## 7. Installation (Ubuntu / Linux)

### Recommended: HashiCorp apt repository

```bash
# Update and install prerequisites
sudo apt-get update
sudo apt-get install -y gnupg software-properties-common curl

# Add HashiCorp GPG key
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg

# Add HashiCorp repo
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | \
  sudo tee /etc/apt/sources.list.d/hashicorp.list

# Install Terraform
sudo apt-get update
sudo apt-get install -y terraform

# Verify
terraform version
```

### Also install / configure for AWS practice

```bash
# AWS CLI v2 (follow official AWS docs for your OS/arch)
aws --version

# Configure credentials WITHOUT hardcoding in Terraform files
# Prefer: IAM role (EC2/CloudShell), AWS SSO, or short-lived keys via env/profile
aws configure --profile learning
export AWS_PROFILE=learning
export AWS_REGION=ap-south-1
```

### Version guidance (keep current)

- Use a **currently supported Terraform CLI** (1.6+ recommended; prefer latest stable 1.x).
- Pin AWS provider with optimistic constraint, e.g. `~> 5.0`, and commit `.terraform.lock.hcl`.
- Align team members and CI runners on the same Terraform major/minor policy.

---

## 8. Project Layout (Production Style)

Start simple in Phase 1, grow toward this shape:

```text
terraform-aws-platform/
├── README.md
├── TERRAFORM_PRODUCTION_GUIDE.md
├── versions.tf                 # terraform + provider requirements
├── providers.tf                # provider config / aliases
├── backend.tf                  # remote state (later phase)
├── main.tf                     # root composition (calls modules)
├── variables.tf
├── outputs.tf
├── terraform.tfvars.example    # safe example values (NO secrets)
├── .gitignore                  # ignore .terraform/, *.tfstate*, secrets
├── modules/
│   ├── vpc/
│   ├── security-groups/
│   ├── alb/
│   ├── asg-ec2/
│   └── ecs-service/
├── envs/
│   ├── dev/
│   │   ├── backend.hcl
│   │   ├── terraform.tfvars
│   │   └── main.tf
│   ├── staging/
│   └── prod/
└── .github/workflows/
    └── terraform.yml
```

### `.gitignore` essentials

```gitignore
.terraform/
.terraform.lock.hcl.bak
*.tfstate
*.tfstate.*
crash.log
crash.*.log
override.tf
override.tf.json
*_override.tf
*_override.tf.json
*.tfvars
!*.tfvars.example
.terraformrc
terraform.rc
*.pem
.env
```

> Commit lock file (`.terraform.lock.hcl`) for applications/root modules used in CI. Do **not** commit state files or real `*.tfvars` with secrets.

---

## 9. Language Building Blocks

### 9.1 `terraform {}` block

Controls Terraform behavior for the root module: required CLI version, required providers, backend.

```hcl
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Introduced later (Phase 3+): remote backend
  # backend "s3" { ... }
}
```

**Why:** prevents “works on my laptop” version skew.  
**If skipped:** team members may get different plans/applies; upgrades can surprise prod.

### 9.2 `provider` block

Configures how Terraform authenticates and which region/account to target.

```hcl
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "learning-platform"
      ManagedBy = "terraform"
    }
  }
}
```

**Why:** region, assume-role, aliases for multi-account.  
**If wrong:** resources land in unexpected regions/accounts → cost + security incidents.

### 9.3 `resource` block

Declares something Terraform should manage.

```hcl
resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "prod-main-vpc"
  }
}
```

Format: `resource "<TYPE>" "<NAME>" { ... }`  
Address in state: `aws_vpc.main`

### 9.4 `data` source

Reads existing information without owning/creating it (AMI lookup, account ID, existing VPC, etc.).

```hcl
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}
```

**Why:** avoid hardcoding AMI IDs that go stale.  
**Caution:** `most_recent = true` can change plans over time—pin deliberately in prod if needed.

### 9.5 `variable` / `output` / `locals`

- **variable:** inputs into a module/root  
- **locals:** computed named values for DRY readability  
- **output:** export values to CLI, CI, or other modules/stacks  

### 9.6 Modules

Reusable packages of Terraform config (your `modules/vpc` or a trusted registry module). Covered deeply in Phase 3—do not jump there before fundamentals.

---

## 10. Complete Command Reference

> Legend: **Safe** = usually non-mutating for cloud. **Mutating** = can create/change/destroy paid resources. **State** = can affect state integrity—use carefully.

### 10.1 Setup and formatting

| Command | Purpose | Risk |
|---|---|---|
| `terraform version` | Show CLI version | Safe |
| `terraform -help` | Global help | Safe |
| `terraform fmt` | Format HCL to canonical style | Safe (rewrites files) |
| `terraform fmt -check` | CI check; non-zero if unformatted | Safe |
| `terraform fmt -recursive` | Format entire tree | Safe |
| `terraform init` | Download providers/modules; configure backend | Mostly safe; backend migration can be sensitive |
| `terraform init -upgrade` | Upgrade providers/modules within constraints | Can change lock file |
| `terraform init -reconfigure` | Re-init backend config | Sensitive if backend changes |
| `terraform init -migrate-state` | Move state between backends | **High**—backup first |

**Why `init` matters:** without it, providers/modules are missing and other commands fail.  
**Why `fmt` matters:** consistent diffs, cleaner reviews, CI gate.

### 10.2 Validation and inspection

| Command | Purpose | Risk |
|---|---|---|
| `terraform validate` | Validate syntax/config consistency after init | Safe |
| `terraform providers` | Show required providers | Safe |
| `terraform providers lock` | Cross-platform lock file generation | Safe-ish (updates lock) |
| `terraform console` | Interactive expression evaluation | Safe |
| `terraform graph` | DOT dependency graph | Safe |
| `terraform output` | Show output values from state | Safe |
| `terraform output -json` | Machine-readable outputs | Safe |
| `terraform show` | Show current state or a saved plan | Safe |
| `terraform show -json plan.out` | JSON plan for policy tools | Safe |

### 10.3 Plan / apply / destroy

| Command | Purpose | Risk |
|---|---|---|
| `terraform plan` | Preview changes | Safe for cloud; reads APIs |
| `terraform plan -out=tfplan` | Save exact plan binary | Safe |
| `terraform plan -var-file=dev.tfvars` | Plan with var file | Safe |
| `terraform plan -target=ADDRESS` | Targeted plan | Risky habit in prod |
| `terraform apply` | Apply (interactive confirm) | **Mutating / paid** |
| `terraform apply tfplan` | Apply saved plan exactly | **Mutating / paid** |
| `terraform apply -auto-approve` | No interactive confirm | **Dangerous in prod** |
| `terraform apply -replace=ADDRESS` | Force replace resource | **Mutating** |
| `terraform destroy` | Destroy all managed resources | **Destructive / paid stop** |
| `terraform destroy -target=ADDRESS` | Targeted destroy | **Destructive**; can orphan deps |

**Production rule:** In shared/prod pipelines, apply **only** a previously reviewed saved plan (`terraform apply tfplan`). Avoid casual `-auto-approve` on production.

### 10.4 State operations (advanced; Phase 3+)

| Command | Purpose | Risk |
|---|---|---|
| `terraform state list` | List resources in state | Safe |
| `terraform state show ADDRESS` | Show one resource from state | Safe |
| `terraform state pull` | Download raw state JSON | Sensitive data possible |
| `terraform state push` | Upload state JSON | **Very high**—can corrupt |
| `terraform state mv` | Rename address in state | High—coordinate team |
| `terraform state rm` | Remove from state (not cloud) | High—can cause orphan/dupe management |
| `terraform state replace-provider` | Rewrite provider in state | High |
| `terraform import ADDRESS ID` | Bring existing cloud object under management | Medium/high—config must match |
| `terraform refresh` / `apply -refresh-only` | Sync state from real infra | Medium—review carefully |

### 10.5 Workspaces (know the trade-offs)

| Command | Purpose |
|---|---|
| `terraform workspace list` | List workspaces |
| `terraform workspace new NAME` | Create workspace |
| `terraform workspace select NAME` | Switch workspace |
| `terraform workspace show` | Current workspace |
| `terraform workspace delete NAME` | Delete empty workspace |

**Production note:** Many teams prefer **separate directories/state keys per environment** (`envs/dev`, `envs/prod`) over many workspaces in one root. Workspaces are not a security boundary.

### 10.6 Login / registry (when used)

| Command | Purpose |
|---|---|
| `terraform login` | Auth to Terraform Cloud/Enterprise (if used) |
| `terraform logout` | Remove credentials |
| `terraform get` | Install modules (usually via init) |
| `terraform test` | Run Terraform tests (modern testing framework) |
| `terraform force-unlock LOCK_ID` | Break a stuck state lock | **Dangerous**—only after proving no other apply is running |

### 10.7 Useful global flags

| Flag | Meaning |
|---|---|
| `-chdir=DIR` | Run as if started in another directory |
| `-var 'key=value'` | Pass variable |
| `-var-file=FILE` | Load tfvars |
| `-compact-warnings` | Shorter warnings |
| `-no-color` | CI-friendly logs |
| `-input=false` | Never prompt (CI) |
| `-lock=false` | Disable state locking | **Avoid in teams** |
| `-lock-timeout=5m` | Wait for lock |
| `-parallelism=N` | Limit concurrent operations |

---

## 11. State Management

### What state stores

- Resource addresses (`aws_instance.demo`)  
- Cloud IDs (instance id, VPC id, ARNs)  
- Dependencies metadata  
- Sensitive values sometimes (treat state as **secret**)

### Local vs remote state

| Mode | Pros | Cons | When |
|---|---|---|---|
| Local `terraform.tfstate` | Simple for learning | No team locking; easy to lose; secrets on laptop | Solo lessons only |
| Remote S3 (+ DynamoDB/native lock) | Shared, durable, lockable | Needs bootstrap IAM/bucket | Team / staging / prod |

### Locking

If two engineers (or CI jobs) apply together without a lock, state can corrupt and infrastructure can diverge. Production always uses **remote state with locking**.

### Golden rules

1. Never hand-edit state unless you are recovering an incident and know the procedure.  
2. Never commit state to Git.  
3. Encrypt remote state at rest; restrict IAM read/write.  
4. Backup/version state (S3 versioning).  
5. One state per environment/stack boundary (avoid giant monolith state if possible).

---

## 12. Providers, Versions, and Lock Files

### Provider

A plugin that implements resources/data sources for a platform (`aws_instance`, `aws_vpc`, …).

### Version constraints (common patterns)

| Constraint | Meaning |
|---|---|
| `~> 5.0` | `>= 5.0` and `< 6.0` |
| `>= 5.40, < 6.0` | Explicit range |
| `= 5.46.0` | Exact pin (rare except for break-glass) |

### Lock file: `.terraform.lock.hcl`

- Created/updated by `terraform init`  
- Records selected provider versions + hashes  
- Commit it for reproducible CI/prod applies  

---

## 13. Variables, Locals, and Outputs

### Variables

```hcl
variable "environment" {
  type        = string
  description = "Deployment environment name"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod."
  }
}
```

**Sources (precedence matters):** defaults, `terraform.tfvars`, `*.auto.tfvars`, `-var-file`, `-var`, environment `TF_VAR_name`.

### Locals

```hcl
locals {
  name_prefix = "${var.project}-${var.environment}"
  common_tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}
```

### Outputs

```hcl
output "vpc_id" {
  description = "ID of the main VPC"
  value       = aws_vpc.main.id
}
```

Mark truly sensitive outputs with `sensitive = true` (still may exist in state).

---

## 14. Dependencies and Lifecycle

### Implicit dependency

Using one resource attribute in another creates an edge in the graph:

```hcl
resource "aws_subnet" "public" {
  vpc_id = aws_vpc.main.id
}
```

Terraform creates VPC before subnet.

### Explicit `depends_on`

Use sparingly when dependency cannot be inferred (for example certain IAM eventual consistency cases). Prefer implicit references.

### Lifecycle meta-arguments (preview)

| Argument | Use |
|---|---|
| `create_before_destroy` | Zero/near-zero downtime replacements when supported |
| `prevent_destroy` | Guardrails for irreplaceable resources (use carefully) |
| `ignore_changes` | Ignore drift on specific attributes (e.g., ASG desired capacity managed elsewhere) |
| `replace_triggered_by` | Force replace when another value changes |

Misuse of `ignore_changes` / `prevent_destroy` can hide real problems—treat as deliberate exceptions.

---

## 15. Security Baseline

1. **Never** put AWS access keys in `.tf` files or Git.  
2. Prefer **IAM roles**, **OIDC for GitHub Actions**, or SSO short-lived credentials.  
3. Least-privilege IAM for humans and for Terraform runners.  
4. Secrets → AWS Secrets Manager / SSM SecureString / Vault; inject at runtime.  
5. Encrypt state; limit who can `s3:GetObject` on state buckets.  
6. Restrict security groups; no `0.0.0.0/0` on SSH in production.  
7. Private subnets for app/data; public only for load balancers/bastion patterns you intentionally accept.  
8. Enable CloudTrail / config monitoring in real orgs.  
9. PR reviews required for `envs/prod`.  
10. Manual approval before production `apply`.

---

## 16. Cost Awareness and Cleanup

### Learning costs (order-of-magnitude; always check current AWS pricing)

| Resource | Cost note |
|---|---|
| `t3.micro` EC2 | Usually low; free tier eligible sometimes |
| NAT Gateway | **Often surprisingly expensive** + data processing |
| ALB | Hourly + LCU charges |
| RDS | Instance hours + storage |
| EIP unused | Charges if allocated and not attached |
| S3 / CloudWatch | Usually small at learning scale |

### Cleanup checklist after every practice

```bash
# Review what Terraform will delete
terraform plan -destroy

# WARNING: destroys managed infrastructure
terraform destroy
```

Also verify in AWS Console that orphan resources (EIPs, ENIs, old volumes, unused ALBs) are gone.

---

## 17. Production Best Practices (Overview)

Detailed training comes in Phase 4–5. Baseline expectations in real companies:

| Area | Practice |
|---|---|
| Environments | Separate state + IAM for dev/staging/prod |
| Code structure | Thin roots + versioned modules |
| Reviews | PR + `plan` artifact attached |
| CI | `fmt -check`, `validate`, `plan` on every change |
| CD | Gated apply; OIDC; no long-lived keys |
| Drift | Scheduled plans / drift detection jobs |
| Changes | Prefer additive/backward-compatible; blue-green where needed |
| Rollback | Re-apply known-good commit / restore patterns; understand state |
| Cost | Tags mandatory; budgets/alerts; right-size NAT/HA choices |
| Testing | `validate`, policy-as-code (OPA/Checkov/tfsec), terratest where justified |

**Honest limitation:** a learning project that creates VPC+EC2 is **not** automatically production-ready. Production readiness also needs observability, backups, IAM boundaries, network design, change management, and runbooks.

---

## 18. Learning Roadmap Map

| Phase | Focus | Exit criteria |
|---|---|---|
| **1 Fundamentals** | IaC mindset, CLI workflow, HCL blocks, local state | You can explain and run init/fmt/validate/plan/apply/destroy confidently |
| **2 AWS core** | VPC networking, SG, EC2, IAM, ALB, ASG, S3, RDS, ECR/ECS, CW | You can diagram and provision a standard 3-tier AWS layout |
| **3 Advanced** | Modules, loops, remote state, import, lifecycle, aliases | You can structure reusable modules and manage state safely |
| **4 Production practices** | Multi-env, security, reviews, drift, cost, DR | You can review Terraform PRs like a senior engineer |
| **5 CI/CD** | GitHub Actions/Jenkins, OIDC, approvals | You can ship infra changes through gated pipelines |
| **6 Projects + incidents** | Full builds + break/fix drills | You can design, deploy, and troubleshoot independently |

**Rule:** do not skip ahead until the current lesson’s assignment is done and reviewed.

---

## 19. Lesson 1 Assignment

### Goal

Prove you understand *why* Terraform exists—before writing lots of HCL.

### Tasks

1. **Write (in your own words, Hinglish or English):**  
   - What is IaC?  
   - What problem does Terraform solve vs AWS Console?  
   - What are the risks of applying Terraform without reading `plan`?

2. **Compare table:** Manual EC2 creation vs Terraform EC2 creation across: speed (second environment), auditability, rollback, onboarding a new teammate.

3. **Environment prep (no paid resources required yet):**  
   - Install Terraform on Ubuntu/Linux  
   - Run `terraform version`  
   - Install/configure AWS CLI with a **sandbox/learning** profile  
   - Create a GitHub repo folder structure skeleton from Section 8 (empty modules OK)

4. **Do not yet** run `apply` against AWS until Lesson 2/3 when we write and review first code together.

### Submit for mentor review

Paste:

- Your written answers  
- `terraform version` output  
- Your proposed folder tree (`tree` or `find`)  
- Confirmation you are using a non-production AWS account for learning  

---

## 20. Glossary

| Term | Meaning |
|---|---|
| **HCL** | HashiCorp Configuration Language |
| **Provider** | Plugin for a platform API |
| **Resource** | Managed infrastructure object |
| **Data source** | Read-only lookup |
| **State** | Terraform’s record of managed objects |
| **Backend** | State storage location |
| **Plan** | Preview of actions |
| **Apply** | Execute plan |
| **Drift** | Real infra differs from code/state |
| **Module** | Reusable Terraform package |
| **Root module** | The working directory you run Terraform in |
| **Blast radius** | How much can break from one change |
| **OIDC** | Federated auth (e.g., GitHub Actions → AWS without static keys) |

---

## Document Control

| Field | Value |
|---|---|
| Title | Terraform Production Handbook |
| Primary use | Learning companion + production reference |
| Cloud | AWS |
| Next lesson | Phase 1 / Lesson 1 deep-dive discussion + readiness check, then installation verification and first configuration |
| Owner | You + mentor reviews |

---

*End of handbook v1 — expand lesson-by-lesson as you complete assignments. This file is a guide, not a license to skip fundamentals or treat every sample as production-ready.*
