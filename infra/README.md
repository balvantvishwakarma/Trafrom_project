# Production 3-Tier AWS Infrastructure (Terraform)

Internet-facing **Application Load Balancer** → **private Auto Scaling EC2 app tier** → **private RDS PostgreSQL data tier**, across **2 Availability Zones**.

**Architecture + variables + AWS login deep-dive (Hinglish):** [`ARCHITECTURE.md`](./ARCHITECTURE.md)

```text
                    ┌──────────────────────────────────────────┐
                    │                 VPC 10.20.0.0/16         │
 Users/Internet     │                                          │
        │           │  Public subnets (AZ-a / AZ-b)            │
        ▼           │   ┌──────── ALB ────────┐                │
   ┌────────┐       │   │                     │                │
   │  ALB   │───────┼───┘                     │                │
   └───┬────┘       │                         │                │
       │            │  Private APP subnets                     │
       ▼            │   ┌─────────┐   ┌─────────┐              │
   Target Group     │   │ EC2/ASG │   │ EC2/ASG │  (+ NAT out) │
                    │   └────┬────┘   └────┬────┘              │
                    │        └──────┬──────┘                   │
                    │               ▼                          │
                    │  Private DB subnets                      │
                    │        ┌──────────────┐                  │
                    │        │ RDS Postgres │ (Multi-AZ opt.)  │
                    │        └──────────────┘                  │
                    └──────────────────────────────────────────┘
```

## Layout

```text
infra/
├── README.md
├── modules/
│   ├── vpc/                 # VPC, subnets, IGW, NAT, routes
│   ├── security_groups/     # ALB / App / DB layered SGs
│   ├── alb/                 # ALB + target group + HTTP listener
│   ├── compute/             # Launch template, ASG, IAM+SSM
│   └── rds/                 # Postgres, subnet group, Secrets Manager
└── environments/
    └── prod/                # Production root module
```

## What you get

| Tier | Components |
|---|---|
| **Web** | Public subnets, Internet Gateway, ALB, HTTP listener |
| **App** | Private subnets, NAT egress, Launch Template, ASG, CPU target tracking, IMDSv2, SSM |
| **Data** | Isolated DB subnets (no internet route), RDS PostgreSQL, encryption, Secrets Manager creds |
| **Ops** | CloudWatch 5XX alarm, tags, outputs |

## Cost warning (read before apply)

Billable resources typically include:

- **NAT Gateway** (+ data processing) — often the biggest surprise
- **ALB** hourly + LCU
- **EC2** ASG instances
- **RDS** (especially **Multi-AZ**)
- **Secrets Manager**, **EBS**, **CloudWatch**

Use a **non-production / sandbox account** first. Destroy when done.

Rough learning tip: set in `terraform.tfvars`:

```hcl
single_nat_gateway       = true
db_multi_az              = false
db_deletion_protection   = false
db_skip_final_snapshot   = true
asg_desired              = 1
asg_min                  = 1
```

For real production HA: `single_nat_gateway = false`, `db_multi_az = true`, `db_deletion_protection = true`.

## Prerequisites

```bash
terraform version   # >= 1.6
aws --version
aws sts get-caller-identity
```

Credentials via profile/SSO/role — **never** hardcode keys in `.tf` files.

## Deploy (prod env)

```bash
cd infra/environments/prod

cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars

terraform init
terraform fmt -recursive ../..
terraform validate
terraform plan -out=tfplan

# ONLY after reviewing the plan:
terraform apply tfplan
```

After apply:

```bash
terraform output alb_url
# Wait 3–5 minutes for ASG + health checks, then open the URL
```

DB password:

```bash
aws secretsmanager get-secret-value \
  --secret-id "$(terraform output -raw db_secret_arn)" \
  --query SecretString --output text
```

## Cleanup

```bash
# If deletion_protection=true, set it false and apply first, OR
# change db_deletion_protection=false in tfvars and apply, then:

terraform plan -destroy
terraform destroy
```

Confirm in AWS Console that NAT EIPs, ALB, RDS, ASG instances are gone.

## Production hardening still left for you

This is a **strong production baseline**, not a finished enterprise platform. Next hardening steps:

1. ACM certificate + HTTPS listener + HTTP→HTTPS redirect  
2. Restrict `alb_ingress_cidrs` to WAF/CloudFront/VPN  
3. Remote state (S3 + lock) — see commented backend in `versions.tf`  
4. WAF on ALB  
5. Private Routes53 / custom domain  
6. RDS enhanced monitoring, parameter groups, read replicas  
7. Replace sample nginx user-data with your real AMI/app deploy  
8. CI/CD (GitHub Actions OIDC) with plan + manual prod approval  
9. Enable ALB access logs to S3  
10. Set `enable_deletion_protection = true` on ALB after cutover  

## Security defaults included

- App/DB in **private** subnets  
- SG chaining: Internet → ALB → App → DB only  
- No SSH `22` from internet (use **SSM Session Manager**)  
- RDS storage encryption + Secrets Manager for password  
- EC2 **IMDSv2 required**  
- DB subnets have **no NAT route** (no direct internet)
