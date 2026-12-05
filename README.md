# Multi-Region Hub-and-Spoke: Centralized SSM & S3 Interface Endpoints

This Terraform project shows how private EC2 instances across **3 AWS Regions** (**Singapore**, **Tokyo**, and **Ireland**) can use **AWS Systems Manager (SSM) Session Manager** and **Amazon S3** through **one centralized Singapore HUB VPC** — with **no Internet Gateway, no NAT Gateway, no public IP addresses, no SSH port 22, and zero VPC endpoints in the Spoke VPCs**.

---

## Architecture

![Multi-Region Hub-and-Spoke Architecture](images/architecture.jpg)

---

## How It Works (Step-by-Step)

1. **One Centralized HUB (`ap-southeast-1`)**: Only `HUB-vpc` (`10.0.0.0/16`) contains the **4 Interface VPC Endpoints** (`ssm`, `ssmmessages`, `ec2messages`, `s3`), all with `private_dns_enabled = false`.
2. **Private DNS Across All 3 Regions (`route53.tf`)**: Four **Route 53 Private Hosted Zones** (`*.ap-southeast-1.amazonaws.com`) are associated with all 4 VPCs (`HUB`, `Spoke 1 SG`, `Spoke 2 Tokyo`, `Spoke 3 Ireland`). Whenever any Spoke looks up Singapore SSM or S3, DNS returns the private ENI IP inside `HUB-vpc` (`10.0.1.x`).
3. **Private Cross-Region Routing (VPC Peering)**:
   - `Spoke-vpc1` (Singapore `10.10.0.0/16`) connects to `HUB-vpc` via **Same-Region VPC Peering**.
   - `Spoke-vpc2` (Tokyo `172.16.0.0/16`) and `Spoke-vpc3` (Ireland `192.168.0.0/16`) connect to `HUB-vpc` via **Inter-Region VPC Peering**.
4. **Unified Management in Singapore (SSM Hybrid Activation)**:
   - `Spoke 1` (Singapore) registers natively as an EC2 node (`i-...`).
   - `Spoke 2` (Tokyo) and `Spoke 3` (Ireland) register in **Singapore** as Hybrid Managed Nodes (`mi-...`) using `aws_ssm_activation` in `user_data`. All 3 regions are managed from Singapore Fleet Manager using only the 4 HUB endpoints.

---

## Why This Design?

| Question | Answer |
| :--- | :--- |
| **Why only 1 HUB VPC?** | Avoids duplicating paid Interface Endpoints in every VPC/Region (only **4 ENIs total** instead of 12+). |
| **Why `private_dns_enabled = false` + Route 53 PHZ?** | AWS-managed private DNS only works inside `HUB-vpc`. Custom Route 53 PHZs can be shared with all Spoke VPCs across regions. |
| **Why S3 Interface Endpoint instead of S3 Gateway Endpoint?** | S3 Gateway Endpoints only work inside a single VPC and **cannot** be shared over VPC Peering. An S3 Interface Endpoint gets a private IP (`10.0.1.176`) that peered Spokes can reach. |
| **Why SSM Hybrid Activation (`mi-...`) for Tokyo & Ireland?** | Standard EC2 instances only talk to their own region's SSM service. Hybrid Activation points Tokyo and Ireland SSM agents to `ap-southeast-1`, so they share Singapore's HUB endpoints with zero local endpoints. |

---

## Project Files

| File | Purpose |
| :--- | :--- |
| `versions.tf`, `providers.tf`, `variables.tf` | Terraform `>= 1.12`, AWS `>= 6.0.0`, 3 regional providers (`ap-southeast-1`, `ap-northeast-1`, `eu-west-1`), CIDRs |
| `hub-singapore.tf` | Singapore `HUB-vpc` (`10.0.0.0/16`), 4 Interface Endpoints, `hub-vpce-sg`, and private S3 bucket (`hellocloud.txt`) |
| `spoke1-singapore.tf` | `Spoke-vpc1` (`10.10.1.201`), Same-Region VPC Peering, AL2023 EC2 (`i-...`) |
| `spoke2-tokyo.tf` | `Spoke-vpc2` (`172.16.1.201`), Inter-Region VPC Peering + Accepter, AL2023 EC2 (`mi-...` via `user_data`) |
| `spoke3-ireland.tf` | `Spoke-vpc3` (`192.168.1.201`), Inter-Region VPC Peering + Accepter, AL2023 EC2 (`mi-...` via `user_data`) |
| `route53.tf` | 4 Route 53 Private Hosted Zones associated with all 4 VPCs + Alias A records (`s3` apex & `*.s3` wildcard) |
| `iam.tf` | EC2 IAM role (Spoke 1) + SSM Hybrid role & activation (Tokyo & Ireland) |
| `outputs.tf` | VPC/Endpoint IDs, SSM check command, connect commands, and S3 presign command |

---

## Quick Start

### 1. Deploy

```bash
git checkout multi-region
terraform init
terraform validate
terraform plan
terraform apply
```

> [!NOTE]
> If you previously deployed the `main` branch, run `git checkout main && terraform destroy` first to avoid local state conflicts.

### 2. Verify All 3 Nodes Online in Singapore (Wait 3–5 Minutes)

```bash
eval "$(terraform output -raw check_ssm_nodes)"
```

Expected: 3 `Online` nodes in `ap-southeast-1` — `i-...` (`10.10.1.201`), `mi-...` (`172.16.1.201`), and `mi-...` (`192.168.1.201`).

### 3. Connect & Test Inside Any Spoke

```bash
# Connect (always use --region ap-southeast-1 for all 3 spokes)
aws ssm start-session --target <i-... or mi-...> --region ap-southeast-1
```

Run inside the session:

```bash
hostname -I                               # 10.10.1.201 / 172.16.1.201 / 192.168.1.201
ping -c 2 -W 2 8.8.8.8                    # 100% packet loss (no internet)
nslookup ssm.ap-southeast-1.amazonaws.com # 10.0.1.x (Singapore HUB ENI)
nslookup s3.ap-southeast-1.amazonaws.com  # 10.0.1.x (Singapore HUB ENI)
```

Download `hellocloud.txt` from Singapore S3 privately:
- **Spoke 1 (Singapore)**:
  ```bash
  aws s3 cp s3://<demo_s3_bucket>/hellocloud.txt /tmp/hellocloud.txt --region ap-southeast-1 && cat /tmp/hellocloud.txt
  ```
- **Spoke 2 (Tokyo) & Spoke 3 (Ireland)**:
  ```bash
  # Generate a 15-minute presigned URL on your laptop:
  eval "$(terraform output -raw s3_presign_command)"

  # Download privately inside the Tokyo / Ireland session:
  curl -f -o /tmp/hellocloud.txt "<paste-presigned-url>" && cat /tmp/hellocloud.txt
  ```

---

## Verification Evidence

| Check | Spoke 1 (Singapore) | Spoke 2 (Tokyo) | Spoke 3 (Ireland) |
| :--- | :--- | :--- | :--- |
| Private IP (`hostname -I`) | `10.10.1.201` | `172.16.1.201` | `192.168.1.201` |
| Managed Node (in `ap-southeast-1`) | `i-...` (`EC2Instance`) | `mi-...` (`ManagedInstance`) | `mi-...` (`ManagedInstance`) |
| `ping -c 2 -W 2 8.8.8.8` | `100% packet loss` | `100% packet loss` | `100% packet loss` |
| `nslookup ssm.ap-southeast-1.amazonaws.com` | `10.0.1.95` (HUB ENI) | `10.0.1.95` (HUB ENI) | `10.0.1.95` (HUB ENI) |
| `nslookup s3.ap-southeast-1.amazonaws.com` | `10.0.1.176` (HUB ENI) | `10.0.1.176` (HUB ENI) | `10.0.1.176` (HUB ENI) |
| Private S3 `hellocloud.txt` download | Passed (`aws s3 cp`) | Passed (`curl` presigned) | Passed (`curl` presigned) |

### 1. AWS Systems Manager Fleet Manager (All 3 Regions Online in Singapore)
![SSM Fleet Manager — 3 Managed Nodes Online](images/01-ssm-fleet-manager.png)

### 2. Centralized Interface VPC Endpoints (Only 4 Endpoints in Singapore HUB VPC)
![Singapore HUB VPC Endpoints](images/02-hub-vpc-endpoints.png)

### 3. VPC Peering Connections (Same-Region + Inter-Region Active)
![VPC Peering Connections](images/03-vpc-peering-connections.png)

### 4. Route 53 Private Hosted Zones (4 Zones Shared Across 3 Regions)
![Route 53 Private Hosted Zones](images/04-route53-private-hosted-zones.png)

### 5. Spoke 1 — Singapore (`10.10.1.201`) Verification
![Spoke 1 Singapore Verification](images/05-spoke1-singapore-verification.png)

### 6. Spoke 2 — Tokyo (`172.16.1.201`) Verification
![Spoke 2 Tokyo Verification](images/06-spoke2-tokyo-verification.png)

### 7. Spoke 3 — Ireland (`192.168.1.201`) Verification
![Spoke 3 Ireland Verification](images/07-spoke3-ireland-verification.png)

---

## Clean Up

1. Destroy all Terraform resources:
   ```bash
   terraform destroy
   ```
2. Deregister the leftover `mi-...` hybrid managed instances from Singapore Fleet Manager:
   ```bash
   for id in $(aws ssm describe-instance-information --region ap-southeast-1 \
     --query "InstanceInformationList[?starts_with(InstanceId,'mi-')].InstanceId" --output text); do
     aws ssm deregister-managed-instance --instance-id "$id" --region ap-southeast-1
   done
   ```
