# 3-Tier Production Architecture — Poora Guide (Hinglish)

Ye document tumhari `infra/` design ko **zero se production mindset** tak explain karta hai:

- Architecture kaise kaam karti hai  
- Request flow  
- Har module ka role  
- Har variable ka kaam  
- AWS login kaise hota hai  
- Verify / troubleshoot / cost / security  

Related files:

- Deploy steps: [`README.md`](./README.md)  
- Prod knobs: [`environments/prod/terraform.tfvars.example`](./environments/prod/terraform.tfvars.example)  
- Wiring: [`environments/prod/main.tf`](./environments/prod/main.tf)

> **Safety:** `terraform apply` billable AWS resources banata hai (NAT, ALB, EC2, RDS). Pehle sandbox account use karo. Plan padhe bina apply mat karo.

---

## Table of Contents

1. [3-Tier Concept](#1-3-tier-concept)
2. [Real Production Use Case](#2-real-production-use-case)
3. [Architecture Diagram](#3-architecture-diagram)
4. [Request Flow (Step-by-Step)](#4-request-flow-step-by-step)
5. [Folder Structure](#5-folder-structure)
6. [Module-by-Module Explanation](#6-module-by-module-explanation)
7. [Variables — Har Dial Ka Kaam](#7-variables--har-dial-ka-kaam)
8. [Dependencies Order](#8-dependencies-order)
9. [AWS Login — 3 Alag Cheezein](#9-aws-login--3-alag-cheezein)
10. [Outputs Ka Matlab](#10-outputs-ka-matlab)
11. [AWS Console Verification](#11-aws-console-verification)
12. [Security Model](#12-security-model)
13. [Cost Notes](#13-cost-notes)
14. [Common Confusions](#14-common-confusions)
15. [Interview Questions](#15-interview-questions)
16. [Practical Assignment](#16-practical-assignment)
17. [Production Hardening Left](#17-production-hardening-left)

---

## 1) 3-Tier Concept

Application ko **3 layers** me todte hain:

| Tier | Kaam | Is project me |
|---|---|---|
| **Web / Presentation** | Bahar se traffic receive + distribute | **ALB** (public subnets) |
| **Application** | Business logic / app process | **EC2 Auto Scaling Group** (private app subnets) |
| **Data** | Persistent data | **RDS PostgreSQL** (private DB subnets) |

### Kyun aise design?

- Internet seedha database pe nahi jaata  
- App servers public IP pe expose nahi  
- Ek layer fail/hack ho to blast radius kam  
- Scale alag-alag: app scale independently, DB alag  
- Security groups se clear trust boundaries  

Agar sab ek public EC2 pe daal do → shuru me easy, production me risky + weakly scalable.

---

## 2) Real Production Use Case

Socho internal portal / customer website:

1. User browser se URL kholta hai  
2. Request pehle **Application Load Balancer** pe aati hai  
3. ALB sirf **healthy app instances** ko traffic bhejta hai  
4. App private subnet me chal rahi hai  
5. App **PostgreSQL (RDS)** se read/write karti hai  
6. DB sirf app security group se reachable hai  

Yahi pattern bahut companies ka **baseline production web architecture** hota hai.

---

## 3) Architecture Diagram

### High-level

```text
                         AWS Region (default: ap-south-1)
┌─────────────────────────────────────────────────────────────────┐
│ VPC: 10.20.0.0/16                                               │
│                                                                 │
│  AZ-a                              AZ-b                         │
│  ┌─────────────────────┐           ┌─────────────────────┐      │
│  │ PUBLIC 10.20.0.0/24 │           │ PUBLIC 10.20.1.0/24 │      │
│  │                     │           │                     │      │
│  │   ┌───────────┐     │           │                     │      │
│  │   │    ALB    │◄────┼───────────┼── multi-AZ ALB  ◄───┼──────┼── Users / Internet
│  │   └─────┬─────┘     │           │                     │      │
│  │      NAT GW (*)     │           │                     │      │
│  └─────────┼───────────┘           └─────────────────────┘      │
│            │ forward + health checks                            │
│            ▼                                                    │
│  ┌─────────────────────┐           ┌─────────────────────┐      │
│  │ APP 10.20.10.0/24   │           │ APP 10.20.11.0/24   │      │
│  │  EC2 (ASG node)     │           │  EC2 (ASG node)     │──────┼── outbound via NAT
│  └─────────┬───────────┘           └─────────┬───────────┘      │
│            │                                 │                  │
│            └────────────────┬────────────────┘                  │
│                             ▼  TCP 5432 only from App SG        │
│  ┌─────────────────────┐           ┌─────────────────────┐      │
│  │ DB 10.20.20.0/24    │           │ DB 10.20.21.0/24    │      │
│  │        RDS PostgreSQL (private; Multi-AZ optional)    │      │
│  └─────────────────────┘           └─────────────────────┘      │
│                                                                 │
│  (*) single_nat_gateway=true → usually 1 NAT in first public AZ │
│      DB subnets intentionally have NO default internet route    │
└─────────────────────────────────────────────────────────────────┘
```

### Security group chain

```text
Internet
   │  :80 / :443 (alb_ingress_cidrs)
   ▼
[ ALB SG ]
   │  :80 only from ALB SG
   ▼
[ APP SG ]  ---- outbound ----► NAT ----► Internet (patches/updates)
   │  :5432 only from APP SG
   ▼
[ DB SG ]  / RDS
```

### Logical component map

```text
environments/prod/main.tf
        │
        ├── module.vpc
        ├── module.security_groups
        ├── module.alb
        ├── module.compute  (ASG + LT + IAM/SSM)
        ├── module.rds      (Postgres + Secrets Manager)
        └── aws_cloudwatch_metric_alarm.alb_5xx
```

---

## 4) Request Flow (Step-by-Step)

1. User browser → `http://<alb_dns_name>/`  
2. DNS ALB ke public endpoint pe resolve hota hai  
3. **ALB Security Group** decide karti hai: source IP allowed hai ya nahi  
4. ALB listener (port 80) request ko **Target Group** me forward karta hai  
5. Target Group sirf **healthy** EC2 instances ko traffic deta hai  
6. **App Security Group** allow karti hai: sirf ALB se port 80  
7. EC2 pe nginx/demo app response deti hai  
8. Agar app DB use kare: App → RDS `:5432` (sirf App SG allowed)  
9. App ko yum/dnf/update ke liye internet chahiye ho to **NAT Gateway** se outbound  

### Important

- Users **seedha EC2 public IP** pe nahi aate (private subnet)  
- Users **seedha RDS** pe nahi aate  
- EC2 pe internet se **SSH 22 open nahi** — admin access **SSM Session Manager** se  

---

## 5) Folder Structure

```text
infra/
├── ARCHITECTURE.md              ← yeh document
├── README.md                    ← deploy / cost / cleanup
├── modules/                     ← reusable lego pieces
│   ├── vpc/
│   ├── security_groups/
│   ├── alb/
│   ├── compute/
│   └── rds/
└── environments/
    └── prod/                    ← production root module
        ├── main.tf              ← modules ko compose karta hai
        ├── variables.tf         ← input definitions
        ├── terraform.tfvars.example
        ├── outputs.tf
        ├── providers.tf
        └── versions.tf
```

### Rule of thumb

| Cheez | Matlab |
|---|---|
| `modules/*` | Reusable building blocks |
| `environments/prod` | Final production wiring + values |
| `variables.tf` | Kaunse knobs available hain |
| `terraform.tfvars` | Tumhari real values (gitignore; commit mat karo secrets) |
| `outputs.tf` | Apply ke baad useful IDs/URLs |

---

## 6) Module-by-Module Explanation

### 6.1 `modules/vpc`

**Kaam:** network foundation

- VPC CIDR  
- 2 AZ minimum  
- Public subnets (ALB + NAT)  
- Private app subnets (EC2/ASG)  
- Private DB subnets (RDS)  
- Internet Gateway  
- NAT Gateway(s) + EIPs  
- Route tables  

**Agar na ho:** koi isolated production network nahi; default VPC pe depend karna padega (production anti-pattern).

### 6.2 `modules/security_groups`

**Kaam:** layered firewall

- `alb` SG → 80/443 from `alb_ingress_cidrs`  
- `app` SG → app port only from ALB SG  
- `db` SG → DB port only from App SG  

**Agar na ho / galat ho:** ya traffic block, ya over-exposed attack surface.

### 6.3 `modules/alb`

**Kaam:** web tier entrypoint

- Internet-facing Application Load Balancer  
- Target Group + health checks  
- HTTP listener → forward to app  

**Note:** abhi HTTP baseline hai. Real prod me ACM + HTTPS + redirect add karna chahiye.

### 6.4 `modules/compute`

**Kaam:** application tier

- Latest Amazon Linux 2023 AMI (data source)  
- Launch Template  
- Auto Scaling Group across private app subnets  
- IAM instance profile:
  - `AmazonSSMManagedInstanceCore` (secure shell without SSH 22)
  - CloudWatch agent policy  
- CPU target-tracking scaling (~60%)  
- IMDSv2 required  
- Demo `user_data` installs nginx  

### 6.5 `modules/rds`

**Kaam:** data tier

- DB subnet group (private DB subnets)  
- PostgreSQL instance  
- Storage encryption  
- Random password → **AWS Secrets Manager**  
- Multi-AZ / deletion protection flags  

### 6.6 CloudWatch alarm (prod root)

- ALB target `5XX` count spike pe basic alarm  
- Real prod me SNS email/Slack action add karo  

---

## 7) Variables — Har Dial Ka Kaam

Ye variables `environments/prod/variables.tf` me defined hain, values usually `terraform.tfvars` se aati hain.

| Variable | Type | Default (approx) | Kaam / Effect |
|---|---|---|---|
| `aws_region` | string | `ap-south-1` | Resources kis region me banenge |
| `project_name` | string | `three-tier` | Name prefix/tags (`three-tier-prod-...`) |
| `vpc_cidr` | string | `10.20.0.0/16` | Poore VPC ka IP range |
| `public_subnet_cidrs` | list(string) | `10.20.0.0/24`, `10.20.1.0/24` | ALB/NAT subnets (1 per AZ) |
| `private_app_subnet_cidrs` | list(string) | `10.20.10.0/24`, `10.20.11.0/24` | EC2/ASG private subnets |
| `private_db_subnet_cidrs` | list(string) | `10.20.20.0/24`, `10.20.21.0/24` | RDS private subnets |
| `single_nat_gateway` | bool | `true` | `true` = 1 NAT (sasta). `false` = NAT per AZ (HA, mehnga) |
| `alb_ingress_cidrs` | list(string) | `["0.0.0.0/0"]` | Kaun ALB hit kar sake. Prod me VPN/office CIDR better |
| `app_instance_type` | string | `t3.micro` | EC2 size |
| `asg_desired` | number | `2` | Desired running instances |
| `asg_min` | number | `2` | Minimum instances |
| `asg_max` | number | `4` | Maximum scale-out |
| `db_instance_class` | string | `db.t3.micro` | RDS size |
| `db_multi_az` | bool | `true` | DB standby dusri AZ me (HA + cost ↑) |
| `db_deletion_protection` | bool | `true` | Accidental RDS delete block |
| `db_skip_final_snapshot` | bool | `false` | Destroy pe final snapshot skip? Lab me often `true` |
| `health_check_path` | string | `/` | ALB health check path |

### Locals (auto)

`environments/prod/main.tf` me:

| Local | Formula / Meaning |
|---|---|
| `name_prefix` | `"${var.project_name}-prod"` → e.g. `three-tier-prod` |
| `azs` | Region ki pehli 2 available AZs |
| `common_tags` | Project + Environment tags |

### Currently hardcoded in wiring

| Setting | Value | Where |
|---|---|---|
| App port | `80` | `main.tf` → SG/ALB/compute |
| DB port | `5432` | `main.tf` → SG |
| NAT enabled | `true` | `module.vpc` |

### Learning vs real prod suggested values

**Learning / cost control:**

```hcl
single_nat_gateway       = true
db_multi_az              = false
db_deletion_protection   = false
db_skip_final_snapshot   = true
asg_desired              = 1
asg_min                  = 1
asg_max                  = 2
```

**Stronger production HA:**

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

## 8) Dependencies Order

Terraform roughly yeh create order follow karta hai:

```text
1. VPC + subnets + IGW + NAT + routes
2. Security Groups (VPC ID chahiye)
3. ALB (public subnets + ALB SG)
4. Compute/ASG (private app subnets + App SG + Target Group ARN)
5. RDS (private DB subnets + DB SG)
6. CloudWatch alarm (ALB arn_suffix)
```

Isliye `main.tf` me references hain jaise:

- `module.alb` ← `module.vpc.public_subnet_ids`  
- `module.compute` ← `module.alb.target_group_arn`  
- `module.rds` ← `module.vpc.private_db_subnet_ids`  

Agar circular dependency ban jaye (A needs B, B needs A) → plan/apply fail.

---

## 9) AWS Login — 3 Alag Cheezein

Bahut log yahan confuse hote hain. Teen alag “login” hain:

### A) Terraform / AWS CLI API login (infrastructure control)

Terraform AWS APIs call karta hai. Uske liye credentials chahiye.

**Beginner practical way (named profile):**

```bash
aws configure --profile learning
```

Enter:

- AWS Access Key ID  
- AWS Secret Access Key  
- Default region: `ap-south-1`  
- Default output: `json`

Phir session me:

```bash
export AWS_PROFILE=learning
export AWS_REGION=ap-south-1
aws sts get-caller-identity
```

PowerShell:

```powershell
$env:AWS_PROFILE = "learning"
$env:AWS_REGION = "ap-south-1"
aws sts get-caller-identity
```

Agar Account / UserId / Arn dikhe → Terraform AWS call kar sakta hai.

**Better production patterns (baad me):**

- AWS IAM Identity Center (SSO)  
- EC2/CloudShell instance role  
- GitHub Actions **OIDC** (no long-lived keys in CI)

**Never:**

- Access keys ko `.tf` me hardcode  
- Keys ko GitHub pe commit  

### B) End-user app access (website)

Apply ke baad:

```bash
cd infra/environments/prod
terraform output alb_url
```

Browser me URL kholo. Yeh **application access** hai, AWS account login nahi.

### C) Server admin access (EC2) via SSM

Public SSH (`0.0.0.0/0:22`) intentionally nahi khola.

EC2 instance role me SSM permissions hain:

```bash
aws ssm start-session --target i-xxxxxxxxxxxxxxxxx
```

**Kyun better?**

- Port 22 internet pe expose nahi  
- IAM se control  
- Audit / permission boundary better  

### D) Database access

RDS **publicly accessible = false**.

Seedha internet se DB client se connect nahi hoga. Paths:

- App se connect  
- SSM port-forward / bastion pattern (advanced)  

Password Secrets Manager se:

```bash
aws secretsmanager get-secret-value \
  --secret-id "$(terraform output -raw db_secret_arn)" \
  --query SecretString --output text
```

---

## 10) Outputs Ka Matlab

| Output | Kaam |
|---|---|
| `vpc_id` | VPC identify / console search |
| `public_subnet_ids` | ALB/NAT subnets |
| `private_app_subnet_ids` | ASG subnets |
| `private_db_subnet_ids` | RDS subnets |
| `alb_dns_name` / `alb_url` | Browser test URL |
| `asg_name` | ASG monitoring / scaling checks |
| `db_endpoint` | App connection host (private) |
| `db_secret_arn` | Secrets Manager me DB creds |
| `architecture_summary` | Quick human-readable reminder |

---

## 11) AWS Console Verification

Apply ke baad checklist:

1. **VPC** → custom VPC + 6 subnets (2 public, 2 app, 2 db)  
2. **EC2 → Load Balancers** → ALB `active`  
3. **Target Groups** → targets `healthy` (2–5 min lag sakta hai)  
4. **Auto Scaling Groups** → desired capacity running  
5. **RDS** → private, encrypted, correct subnet group  
6. **Secrets Manager** → DB secret present  
7. **CloudWatch Alarms** → ALB 5XX alarm created  
8. Browser → `alb_url` response  

---

## 12) Security Model

### Included in this baseline

- App + DB private subnets  
- SG chaining: Internet → ALB → App → DB  
- No SSH 22 from internet  
- SSM-based instance access pattern  
- RDS storage encryption  
- DB password in Secrets Manager (not plaintext tfvars)  
- EC2 IMDSv2 required  
- DB subnet without default internet route  

### Still not “enterprise finished”

- HTTPS/ACM missing  
- WAF missing  
- Remote state backend commented (local state by default)  
- ALB deletion protection off (cutover ke baad on karo)  
- Demo nginx user-data ≠ real app deploy pipeline  

---

## 13) Cost Notes

Zyada bill usually yahan se aata hai:

| Resource | Note |
|---|---|
| NAT Gateway | Hourly + data processing (common surprise) |
| ALB | Hourly + LCU |
| EC2 ASG | Instance hours × count |
| RDS Multi-AZ | Roughly ~2x single-AZ class cost pattern |
| EIP / Secrets / CloudWatch | Usually smaller at learning scale |

Cleanup:

```bash
terraform plan -destroy
terraform destroy
```

Agar `db_deletion_protection=true` ho to pehle false karke apply, phir destroy.

---

## 14) Common Confusions

| Confusion | Reality |
|---|---|
| Private subnet = bilkul no internet? | Inbound public nahi. App tier outbound NAT se ho sakta hai |
| DB private + NAT? | Is design me DB route table me NAT route nahi hai |
| ALB kahan hota hai? | Internet-facing ALB **public subnets** me |
| ASG kya karta hai? | Capacity maintain + scale + unhealthy replace |
| Module vs variable? | Module = code block; variable = uska control dial |
| tfvars kyun gitignore? | Env values/secrets leak na hon |

---

## 15) Interview Questions

Khud jawab likho, phir mentor review lo:

1. App EC2 ko public subnet me kyun nahi rakha?  
2. NAT Gateway hata doge to kya tootega aur kya nahi?  
3. DB SG me `0.0.0.0/0:5432` allow kiya to kya risk hai?  
4. `single_nat_gateway=true` ka HA downside kya hai?  
5. ALB targets unhealthy hon to user experience kya hoga?  
6. Secrets Manager ke bajay password tfvars me rakhne ka risk?  
7. SSM kyun use kiya SSH ki jagah?  
8. Multi-AZ RDS on/off kab karoge?

---

## 16) Practical Assignment

Bina unnecessary cost ke:

1. Is architecture ko khud paper/draw.io pe redraw karo  
2. Har variable ke saamne 1 line likho: “agar ye change kiya to kya badlega”  
3. AWS profile configure karke `aws sts get-caller-identity` chalao  
4. Learning ke liye apni recommended `tfvars` values likho (cost-aware)  
5. Mentor ko bhejo: diagram screenshot + identity output + tfvars plan  

Jab ye clear ho, tab hi `terraform plan` deep-dive / optional apply.

---

## 17) Production Hardening Left

Is repo ka 3-tier stack **strong baseline** hai, finished enterprise platform claim mat karo jab tak ye na ho:

1. ACM certificate + HTTPS listener + HTTP→HTTPS redirect  
2. `alb_ingress_cidrs` ko tighten / WAF / CloudFront  
3. Remote state: S3 + locking  
4. ALB access logs  
5. Real AMI / app deployment (not demo nginx only)  
6. RDS monitoring, parameter groups, backup restore drills  
7. CI/CD with `fmt` / `validate` / `plan` + prod approval  
8. OIDC for GitHub Actions (no static cloud keys)  

---

## Quick Mental Model (1 minute revision)

> User hits **ALB (public)** → ALB forwards to **private ASG/EC2** → EC2 talks to **private RDS**.  
> Firewall chain = SG layers.  
> Admin shell = **SSM**, not public SSH.  
> DB password = **Secrets Manager**.  
> Variables = cost/HA/size/network knobs.  
> Modules = reusable parts; `environments/prod` = final assembly.

---

*Document version: v1 — aligned with current `infra/modules/*` and `infra/environments/prod`.*
