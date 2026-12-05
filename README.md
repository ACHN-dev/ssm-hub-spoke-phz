# AWS Hub-and-Spoke Centralized SSM & S3 Interface Endpoints with Route 53 PHZ

This Terraform lab demonstrates **Centralized VPC Interface Endpoints** in a **Hub-and-Spoke** architecture (`ap-southeast-1`):
- **1 HUB VPC (`10.0.0.0/16`)** hosts 4 Interface Endpoints (`ssm`, `ssmmessages`, `ec2messages`, and **`s3`**) with **`private_dns_enabled = false`**.
- **3 Isolated Spoke VPCs** (`10.10.0.0/16`, `172.16.0.0/16`, `192.168.0.0/16`) have **no Internet Gateway, no NAT Gateway, no public IPs, and no local VPC endpoints** — they share the HUB endpoints over **VPC Peering** (zero TGW hourly cost) and **Route 53 Private Hosted Zones (PHZs)** associated with all 4 VPCs.

## Architecture

```text
                    AWS Control Plane (SSM + S3 in ap-southeast-1)
                                          ▲
                                  AWS PrivateLink
                                          │
┌────────────────────────────────────────────────────────────────────────────┐
│  HUB-vpc (10.0.0.0/16) — Centralized Interface Endpoints                   │
│    ├── com.amazonaws.ap-southeast-1.ssm          (private_dns_enabled=false)
│    ├── com.amazonaws.ap-southeast-1.ssmmessages  (private_dns_enabled=false)
│    ├── com.amazonaws.ap-southeast-1.ec2messages  (private_dns_enabled=false)
│    └── com.amazonaws.ap-southeast-1.s3           (S3 Interface Endpoint)   │
│                                                                            │
│  Route 53 PHZs (associated with HUB + Spoke 1, 2, 3):                      │
│    ssm / ssmmessages / ec2messages / s3 & *.s3 .ap-southeast-1.amazonaws.com
└─────────────┬──────────────────────────┬──────────────────────────┬────────┘
              │ VPC Peering              │ VPC Peering              │ VPC Peering
              ▼                          ▼                          ▼
┌─────────────────────────┐ ┌─────────────────────────┐ ┌─────────────────────────┐
│ Spoke-vpc1              │ │ Spoke-vpc2              │ │ Spoke-vpc3              │
│ 10.10.0.0/16            │ │ 172.16.0.0/16           │ │ 192.168.0.0/16          │
│ private-instance01      │ │ private-instance02      │ │ private-instance03      │
│ 10.10.1.201             │ │ 172.16.1.201            │ │ 192.168.1.201           │
└─────────────────────────┘ └─────────────────────────┘ └─────────────────────────┘
```

## Why S3 Interface Endpoint + Route 53 PHZ?

1. **Why S3 Interface Endpoint instead of S3 Gateway Endpoint?**
   - An S3 Gateway Endpoint is local to a single VPC's route tables and **cannot** be shared across VPC Peering or Transit Gateway.
   - An **S3 Interface Endpoint** gets a private IP (ENI) in `HUB-vpc`, so peered Spoke VPCs can reach S3 privately through the HUB.
2. **Why `private_dns_enabled = false` + Route 53 PHZs?**
   - AWS-managed private DNS (`private_dns_enabled = true`) only applies to the VPC containing the endpoint (`HUB-vpc`).
   - Creating custom Route 53 Private Hosted Zones and associating them with `HUB-vpc` and `Spoke-vpc1..3` lets every Spoke instance resolve `ssm.*`, `ssmmessages.*`, `ec2messages.*`, and `s3.*` to `HUB-vpc`'s private endpoint IPs (`10.0.1.x`).

## Project Structure

| File | Description |
| :--- | :--- |
| `versions.tf`, `providers.tf`, `variables.tf` | Terraform `>= 1.12`, AWS `>= 6.0.0`, HUB/Spoke CIDRs & static private IPs |
| `vpcs.tf` | `HUB-vpc` + 3 `Spoke-vpc`s with private subnets & route tables |
| `vpc-peering.tf` | 3 Hub↔Spoke VPC peering connections + bidirectional private routes |
| `vpc-endpoints.tf` | 4 centralized Interface Endpoints (`ssm`, `ssmmessages`, `ec2messages`, `s3`) + `hub_vpce_sg` |
| `route53-phz.tf` | 4 Route 53 PHZs associated with all 4 VPCs + Alias A records (`s3` apex & wildcard) |
| `s3-bucket.tf` | Private demo S3 bucket containing `hellocloud.txt` |
| `spoke-instances.tf` | IAM role (SSM + S3 read), Spoke SGs (443 → HUB CIDR only), 3 Ubuntu 24.04 EC2 instances |
| `outputs.tf` | VPC IDs, endpoint IDs, instance IDs/IPs, `start-session` and S3 test commands |

## Usage

### 1. Deploy

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

### 2. Connect & Verify from Any Spoke Instance

Wait 2–3 minutes for SSM registration (`PingStatus: Online`), then connect:

```bash
aws ssm describe-instance-information --region ap-southeast-1 --output table
terraform output session_manager_commands
aws ssm start-session --target <spoke-instance-id> --region ap-southeast-1
```

Inside a Spoke instance, verify DNS resolves to `HUB-vpc` (`10.0.1.x`) and test private S3 access:

```bash
ip addr                                   # 10.10.1.201 / 172.16.1.201 / 192.168.1.201
nslookup ssm.ap-southeast-1.amazonaws.com # Resolves to HUB-vpc private IP (10.0.1.x)
nslookup s3.ap-southeast-1.amazonaws.com  # Resolves to HUB-vpc private IP (10.0.1.x)
curl -s https://<demo-s3-bucket>.s3.ap-southeast-1.amazonaws.com/hellocloud.txt # 403 without SigV4, proves TLS reaches S3 privately
```

*(If AWS CLI is installed on the instance, run `terraform output -raw s3_test_command` to read `hellocloud.txt` via IAM instance profile.)*

### 3. Clean Up

```bash
terraform destroy
```
