# 3-Tier AWS Architecture Specification

| Field | Value |
|---|---|
| **Document type** | Infrastructure architecture specification |
| **Scope** | Terraform stack under `infra/` |
| **Environment** | Production baseline (`environments/prod`) |
| **Cloud** | Amazon Web Services |
| **IaC** | Terraform >= 1.6, AWS provider ~> 5.0 |
| **Status** | Production-oriented baseline (see [Known limitations](#12-known-limitations--hardening-roadmap)) |

**Related documents**

- Deployment runbook: [`README.md`](./README.md)
- Environment composition: [`environments/prod/main.tf`](./environments/prod/main.tf)
- Configuration template: [`environments/prod/terraform.tfvars.example`](./environments/prod/terraform.tfvars.example)

---

## 1. Executive summary

This stack provisions a classic **three-tier web architecture** on AWS:

1. **Presentation tier** — Internet-facing Application Load Balancer in public subnets  
2. **Application tier** — Auto Scaled EC2 capacity in private subnets  
3. **Data tier** — Amazon RDS for PostgreSQL in isolated private subnets  

The design prioritizes **network isolation**, **least-privilege security groups**, **multi-AZ placement**, and **operational access via SSM** rather than public SSH.

---

## 2. Design goals

| Goal | Implementation |
|---|---|
| High availability foundation | Resources span **two Availability Zones** |
| Reduced attack surface | App and database tiers are private; no public SSH |
| Clear trust boundaries | Security group chaining: Internet → ALB → App → DB |
| Elastic application capacity | EC2 Auto Scaling with CPU target tracking |
| Managed data persistence | RDS PostgreSQL with encryption and Secrets Manager credentials |
| Operational safety | Deletion protection options, tagged resources, CloudWatch alarm baseline |
| Cost controllability | Tunable NAT HA, ASG size, and RDS Multi-AZ via variables |

---

## 3. Architecture overview

### 3.1 Logical diagram

```text
                         AWS Region (default: ap-south-1)
┌─────────────────────────────────────────────────────────────────┐
│ VPC CIDR: 10.20.0.0/16                                          │
│                                                                 │
│  Availability Zone A                 Availability Zone B        │
│  ┌──────────────────────┐            ┌──────────────────────┐   │
│  │ Public subnet        │            │ Public subnet        │   │
│  │ 10.20.0.0/24         │            │ 10.20.1.0/24         │   │
│  │                      │            │                      │   │
│  │   ┌────────────┐     │            │                      │   │
│  │   │    ALB     │◄────┼────────────┼─── multi-AZ ALB ◄────┼───┼── Clients / Internet
│  │   └──────┬─────┘     │            │                      │   │
│  │     NAT Gateway*     │            │                      │   │
│  └──────────┼───────────┘            └──────────────────────┘   │
│             │ health checks + request forwarding                │
│             ▼                                                   │
│  ┌──────────────────────┐            ┌──────────────────────┐   │
│  │ Private app subnet   │            │ Private app subnet   │   │
│  │ 10.20.10.0/24        │            │ 10.20.11.0/24        │   │
│  │   EC2 (ASG)          │            │   EC2 (ASG)          │───┼── egress via NAT
│  └──────────┬───────────┘            └──────────┬───────────┘   │
│             │                                   │               │
│             └─────────────────┬─────────────────┘               │
│                               ▼ TCP 5432 (App SG only)          │
│  ┌──────────────────────┐            ┌──────────────────────┐   │
│  │ Private DB subnet    │            │ Private DB subnet    │   │
│  │ 10.20.20.0/24        │            │ 10.20.21.0/24        │   │
│  │           Amazon RDS for PostgreSQL (Multi-AZ optional)  │   │
│  └──────────────────────┘            └──────────────────────┘   │
│                                                                 │
│  * When single_nat_gateway = true, one shared NAT is used       │
│  * DB route tables intentionally omit a default internet route  │
└─────────────────────────────────────────────────────────────────┘
```

### 3.2 Trust boundary diagram

```text
Internet / allowed CIDRs
        │  TCP 80 / 443
        ▼
 ┌─────────────┐
 │   ALB SG    │
 └──────┬──────┘
        │  TCP 80 (ALB SG → App SG)
        ▼
 ┌─────────────┐     egress      ┌─────────────┐
 │   App SG    │ ──────────────► │ NAT Gateway │ ──► Internet
 └──────┬──────┘                 └─────────────┘
        │  TCP 5432 (App SG → DB SG)
        ▼
 ┌─────────────┐
 │   DB SG     │
 │  (RDS)      │
 └─────────────┘
```

### 3.3 Terraform composition

```text
environments/prod (root module)
├── module.vpc
├── module.security_groups
├── module.alb
├── module.compute
├── module.rds
└── aws_cloudwatch_metric_alarm.alb_5xx
```

---

## 4. Tier responsibilities

| Tier | Responsibility | AWS components |
|---|---|---|
| **Presentation** | Terminate client HTTP traffic; distribute to healthy targets | ALB, public subnets, Internet Gateway, ALB security group |
| **Application** | Run application workloads; scale with demand | Launch Template, Auto Scaling Group, private app subnets, IAM instance profile, NAT egress |
| **Data** | Persist application data with controlled access | RDS PostgreSQL, DB subnet group, DB security group, Secrets Manager |

---

## 5. Request and data flow

### 5.1 North–south (user traffic)

1. Client resolves the ALB DNS name.  
2. Packet reaches the internet-facing ALB in public subnets.  
3. ALB security group evaluates source CIDR and ports `80`/`443`.  
4. HTTP listener forwards to the target group.  
5. Target group selects a **healthy** EC2 instance.  
6. App security group permits traffic only from the ALB security group on the application port.  
7. Instance serves the application response.

### 5.2 East–west (application → database)

1. Application connects to the private RDS endpoint on port `5432`.  
2. DB security group allows ingress only from the application security group.  
3. RDS is not publicly accessible.

### 5.3 Egress (patches / package repositories)

- Application instances in private subnets use **NAT Gateway** for outbound internet access.  
- Database subnets do **not** receive a default route to NAT/IGW.

### 5.4 Administrative access

- Public inbound SSH (`22/tcp`) is not exposed.  
- Instance access is intended via **AWS Systems Manager Session Manager**, using the instance IAM role.

---

## 6. Repository layout

```text
infra/
├── ARCHITECTURE.md                 # This specification
├── README.md                       # Deploy, cost, and cleanup guidance
├── modules/
│   ├── vpc/                        # Network foundation
│   ├── security_groups/            # Tiered firewall rules
│   ├── alb/                        # Load balancer + target group
│   ├── compute/                    # Launch template, ASG, IAM
│   └── rds/                        # PostgreSQL + secrets
└── environments/
    └── prod/                       # Production root module
        ├── main.tf
        ├── variables.tf
        ├── outputs.tf
        ├── providers.tf
        ├── versions.tf
        └── terraform.tfvars.example
```

| Path | Role |
|---|---|
| `modules/*` | Reusable building blocks |
| `environments/prod` | Environment-specific composition and defaults |
| `terraform.tfvars` | Runtime values (gitignored; do not commit secrets) |

---

## 7. Component specifications

### 7.1 VPC module (`modules/vpc`)

| Item | Detail |
|---|---|
| VPC | Custom CIDR with DNS support/hostnames enabled |
| AZ count | Minimum two |
| Public subnets | ALB and NAT placement; public IP mapping enabled |
| Private app subnets | ASG placement; egress via NAT when enabled |
| Private DB subnets | RDS placement; no default internet route |
| Internet Gateway | Required for public ingress/egress |
| NAT Gateway | Configurable single-NAT or per-AZ NAT |

### 7.2 Security groups module (`modules/security_groups`)

| Security group | Ingress | Egress |
|---|---|---|
| ALB | `80`/`443` from `alb_ingress_cidrs` | All |
| App | Application port from ALB SG only | All (for NAT-mediated updates) |
| DB | `5432` from App SG only | All (minimal managed-service baseline) |

### 7.3 ALB module (`modules/alb`)

| Item | Detail |
|---|---|
| Type | Application Load Balancer (internet-facing) |
| Listener | HTTP `:80` → target group forward |
| Health checks | HTTP path configurable (`health_check_path`) |
| Target type | Instance |
| Deletion protection | Disabled in baseline (enable after production cutover) |

### 7.4 Compute module (`modules/compute`)

| Item | Detail |
|---|---|
| AMI | Amazon Linux 2023 (latest via data source) |
| Capacity | ASG with desired/min/max controls |
| Placement | Private application subnets |
| IAM | `AmazonSSMManagedInstanceCore`, CloudWatch agent policy |
| Metadata | IMDSv2 required |
| Scaling | Target tracking on ASG average CPU (60%) |
| Bootstrap | Demo nginx `user_data` (replace for real workloads) |

### 7.5 RDS module (`modules/rds`)

| Item | Detail |
|---|---|
| Engine | PostgreSQL |
| Network | Private DB subnets; not publicly accessible |
| Credentials | Random password stored in AWS Secrets Manager |
| Storage | Encrypted gp3 with autoscaling ceiling |
| HA | Multi-AZ configurable |
| Safety | Deletion protection / final snapshot controls |

### 7.6 Observability (root module)

| Item | Detail |
|---|---|
| Alarm | ALB target `5XX` count threshold |
| Next step | Attach SNS / ChatOps notification actions |

---

## 8. Configuration reference

### 8.1 Root module variables

| Variable | Type | Default | Description |
|---|---|---|---|
| `aws_region` | `string` | `ap-south-1` | Deployment region |
| `project_name` | `string` | `three-tier` | Naming/tag prefix source |
| `vpc_cidr` | `string` | `10.20.0.0/16` | VPC IPv4 CIDR |
| `public_subnet_cidrs` | `list(string)` | `10.20.0.0/24`, `10.20.1.0/24` | Public subnet CIDRs (one per AZ) |
| `private_app_subnet_cidrs` | `list(string)` | `10.20.10.0/24`, `10.20.11.0/24` | Application subnet CIDRs |
| `private_db_subnet_cidrs` | `list(string)` | `10.20.20.0/24`, `10.20.21.0/24` | Database subnet CIDRs |
| `single_nat_gateway` | `bool` | `true` | `true`: shared NAT (lower cost). `false`: NAT per AZ (higher HA/cost) |
| `alb_ingress_cidrs` | `list(string)` | `["0.0.0.0/0"]` | CIDRs permitted to reach the ALB |
| `app_instance_type` | `string` | `t3.micro` | EC2 instance type |
| `asg_desired` | `number` | `2` | Desired ASG capacity |
| `asg_min` | `number` | `2` | Minimum ASG capacity |
| `asg_max` | `number` | `4` | Maximum ASG capacity |
| `db_instance_class` | `string` | `db.t3.micro` | RDS instance class |
| `db_multi_az` | `bool` | `true` | Enable RDS Multi-AZ |
| `db_deletion_protection` | `bool` | `true` | Prevent accidental RDS deletion |
| `db_skip_final_snapshot` | `bool` | `false` | Skip final snapshot on destroy |
| `health_check_path` | `string` | `/` | ALB target health check path |

### 8.2 Locals

| Local | Derivation |
|---|---|
| `name_prefix` | `"${var.project_name}-prod"` |
| `azs` | First two available AZs in the region |
| `common_tags` | Project and environment tags |

### 8.3 Fixed wiring values (current baseline)

| Setting | Value |
|---|---|
| Application port | `80` |
| Database port | `5432` |
| NAT enabled | `true` |

### 8.4 Recommended profiles

**Cost-aware learning / non-critical sandbox**

```hcl
single_nat_gateway       = true
db_multi_az              = false
db_deletion_protection   = false
db_skip_final_snapshot   = true
asg_desired              = 1
asg_min                  = 1
asg_max                  = 2
```

**Higher-availability production posture**

```hcl
single_nat_gateway       = false
db_multi_az              = true
db_deletion_protection   = true
db_skip_final_snapshot   = false
asg_desired              = 2
asg_min                  = 2
asg_max                  = 6
```

---

## 9. Dependency order

Terraform creates resources in dependency order approximately as follows:

```text
VPC / subnets / IGW / NAT / routes
        → Security groups
            → ALB + target group
                → Compute (ASG attaches to target group)
            → RDS (DB subnets + DB SG)
        → CloudWatch alarm (ALB ARN suffix)
```

Key cross-module references:

- ALB requires public subnet IDs and ALB security group ID  
- Compute requires private app subnet IDs, app SG ID, and target group ARN  
- RDS requires private DB subnet IDs and DB SG ID  

---

## 10. Access and authentication model

This architecture distinguishes three access planes.

### 10.1 Infrastructure control plane (Terraform / AWS APIs)

Used to create and manage resources.

```bash
aws configure --profile <profile>
export AWS_PROFILE=<profile>
export AWS_REGION=ap-south-1
aws sts get-caller-identity
```

**Production guidance**

- Prefer short-lived credentials (SSO / assumed roles)  
- Prefer GitHub Actions **OIDC** over static access keys in CI  
- Never commit access keys or secrets to Git  

### 10.2 Application data plane (end users)

```bash
terraform output alb_url
```

Clients reach only the ALB endpoint, not private instances or RDS.

### 10.3 Operations plane (instance administration)

```bash
aws ssm start-session --target <instance-id>
```

### 10.4 Database credentials

```bash
aws secretsmanager get-secret-value \
  --secret-id "$(terraform output -raw db_secret_arn)" \
  --query SecretString --output text
```

RDS remains private; direct public database connectivity is not part of this design.

---

## 11. Outputs

| Output | Purpose |
|---|---|
| `vpc_id` | VPC identifier |
| `public_subnet_ids` | Public subnet IDs |
| `private_app_subnet_ids` | Application subnet IDs |
| `private_db_subnet_ids` | Database subnet IDs |
| `alb_dns_name` / `alb_url` | External entrypoint for validation |
| `asg_name` | Auto Scaling Group name |
| `db_endpoint` | Private PostgreSQL hostname |
| `db_secret_arn` | Secrets Manager secret for DB credentials |
| `architecture_summary` | Human-readable deployment summary |

---

## 12. Known limitations & hardening roadmap

This repository provides a **strong production baseline**, not a fully hardened enterprise platform.

| Area | Current state | Recommended next step |
|---|---|---|
| TLS | HTTP listener only | ACM certificate, HTTPS listener, HTTP→HTTPS redirect |
| Edge protection | Open/CIDR-based ALB ingress | Restrict CIDRs; add WAF and/or CloudFront |
| State backend | Local by default | Remote state on S3 with locking and encryption |
| ALB safety | Deletion protection off | Enable after cutover |
| Application delivery | Demo nginx user data | Immutable AMI / CI-CD deployment pipeline |
| Database operations | Baseline Multi-AZ/backup flags | Parameter groups, enhanced monitoring, restore drills |
| CI/CD | Not included yet | `fmt`, `validate`, `plan`, gated `apply`, OIDC auth |
| Alert routing | Metric alarm only | SNS / PagerDuty / Slack actions |

---

## 13. Security controls (baseline)

**Implemented**

- Private application and database subnets  
- Security group tiering with no direct Internet→DB path  
- No public SSH exposure  
- SSM-oriented administrative access model  
- RDS encryption at rest  
- Credentials stored in Secrets Manager  
- EC2 IMDSv2 enforced  
- Database subnets without default internet route  

**Operator obligations**

- Review every `terraform plan` before apply  
- Restrict `alb_ingress_cidrs` for sensitive workloads  
- Rotate credentials and review IAM least privilege regularly  
- Enable remote state encryption and tight IAM on state buckets  

---

## 14. Cost considerations

Primary cost drivers:

| Resource | Notes |
|---|---|
| NAT Gateway | Often the largest unexpected cost (hourly + data processing) |
| Application Load Balancer | Hourly + LCU charges |
| EC2 ASG | Instance hours × capacity |
| RDS Multi-AZ | Materially higher than single-AZ |
| Supporting services | Secrets Manager, EBS, CloudWatch |

Destroy unused environments promptly. If `db_deletion_protection = true`, disable it with a controlled apply before destroy.

---

## 15. Validation checklist

Post-apply verification:

1. VPC contains six subnets (2 public, 2 app, 2 DB) across two AZs  
2. ALB state is `active`  
3. Target group shows healthy targets  
4. ASG maintains desired capacity  
5. RDS is private, encrypted, and associated with the DB subnet group  
6. Secrets Manager contains database credentials  
7. CloudWatch 5XX alarm exists  
8. `alb_url` returns a successful application response  

---

## 16. Operational FAQ

| Question | Answer |
|---|---|
| Does “private subnet” mean no internet at all? | No inbound from the internet. App-tier outbound may use NAT. |
| Do DB subnets use NAT? | No default NAT route is configured for DB subnets in this design. |
| Where does the ALB reside? | Public subnets (internet-facing). |
| Why ASG instead of a single EC2? | Availability, replace-on-failure, and elastic capacity. |
| Why Secrets Manager? | Avoid plaintext database passwords in code or Git. |
| Why SSM instead of SSH? | Removes public port 22 exposure and centralizes access control in IAM. |

---

## Document control

| Version | Summary |
|---|---|
| v1.0 | Initial professional architecture specification aligned to current `infra/` modules and `environments/prod` |

For deployment commands, cost warnings, and cleanup procedures, use [`README.md`](./README.md).
