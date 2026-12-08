# Trafrom Project — Terraform Learning to Production

Hands-on Terraform learning path for DevOps engineers: **fundamentals → AWS production patterns → modules → CI/CD → real projects**.

**GitHub:** [balvantvishwakarma/Trafrom_project](https://github.com/balvantvishwakarma/Trafrom_project)

---

## Who this is for

- ~2 years DevOps experience (AWS/Azure, Docker, K8s, CI/CD)
- Zero or beginner Terraform
- Goal: independently design, review, deploy, and troubleshoot production Terraform on AWS

---

## What’s in this repo

| File / area | Purpose |
|---|---|
| [`TERRAFORM_PRODUCTION_GUIDE.md`](./TERRAFORM_PRODUCTION_GUIDE.md) | Production-level handbook: IaC, Terraform concepts, full command reference, state, security, cost, roadmap |
| [`infra/`](./infra/) | **Production 3-tier AWS stack** (VPC, ALB, ASG, RDS) — start at [`infra/README.md`](./infra/README.md) |
| `README.md` | Project overview and how to use this repo |

---

## Learning roadmap

1. **Phase 1 — Fundamentals** — IaC, providers, resources, variables, state, `init/plan/apply/destroy`
2. **Phase 2 — Terraform + AWS** — VPC, subnets, IGW/NAT, SG, EC2, IAM, ALB, ASG, S3, RDS, ECR, ECS, CloudWatch
3. **Phase 3 — Advanced** — modules, `for_each`/`count`, remote state, import, workspaces, lifecycle
4. **Phase 4 — Production practices** — multi-env, least privilege, drift, cost, reviews, DR
5. **Phase 5 — CI/CD** — GitHub Actions / Jenkins, OIDC, plan + gated apply
6. **Phase 6 — Projects** — full AWS platform, ECS app, multi-env, import, incident drills

Details: see the handbook.

---

## Prerequisites

- Ubuntu / Linux (or WSL on Windows)
- Terraform CLI (currently supported 1.x)
- AWS CLI + **sandbox / non-production** AWS account
- Git + GitHub account

```bash
terraform version
aws --version
aws sts get-caller-identity
```

---

## Safety rules

- Never commit AWS keys, `.tfvars` with secrets, or `*.tfstate`
- Always read `terraform plan` before `apply`
- Prefer a dedicated learning AWS account
- Destroy practice resources after labs (`terraform destroy`) — watch NAT Gateway / ALB costs
- Learning labs are **not automatically production-ready** without security, monitoring, and change-control discussion

---

## Quick start (after Lesson setup)

```bash
git clone https://github.com/balvantvishwakarma/Trafrom_project.git
cd Trafrom_project

# Later, inside a lesson folder:
# terraform init
# terraform fmt
# terraform validate
# terraform plan
# terraform apply    # only after reviewing the plan
```

---

## Core Terraform commands (cheat sheet)

| Command | Use |
|---|---|
| `terraform init` | Download providers/modules; configure backend |
| `terraform fmt` | Format HCL |
| `terraform validate` | Validate configuration |
| `terraform plan` | Preview create/update/destroy |
| `terraform apply` | Apply changes (billable / mutating) |
| `terraform destroy` | Destroy managed resources |
| `terraform output` | Show outputs |
| `terraform state list` | List resources in state |

Full reference: [`TERRAFORM_PRODUCTION_GUIDE.md`](./TERRAFORM_PRODUCTION_GUIDE.md)

---

## Suggested repo growth

```text
Trafrom_project/
├── README.md
├── TERRAFORM_PRODUCTION_GUIDE.md
├── .gitignore
├── lessons/                 # phase-wise practice
├── modules/                 # reusable modules (Phase 3+)
├── envs/dev|staging|prod/   # environment roots (Phase 3–4)
└── .github/workflows/       # CI/CD (Phase 5)
```

---

## Current status

- [x] Production handbook (v1)
- [x] Gitignore for Terraform / secrets
- [x] Production 3-tier infra modules + `environments/prod`
- [ ] Remote state bootstrap (S3 + lock)
- [ ] HTTPS/ACM + WAF hardening
- [ ] GitHub Actions OIDC pipeline
- [ ] Capstone ECS / multi-env projects

---

## Author

**Balvant Vishwakarma** — [@balvantvishwakarma](https://github.com/balvantvishwakarma)

Learning with a production DevOps mentoring approach (best practices, reviews, interview + troubleshooting drills).
