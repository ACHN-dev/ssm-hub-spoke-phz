# AWS Hub-and-Spoke Centralized SSM & S3 Interface Endpoints with Route 53 PHZ

This Terraform project implements a **Hub-and-Spoke Centralized VPC Endpoints** architecture in `ap-southeast-1` (Singapore). Instead of provisioning costly Interface VPC Endpoints in every VPC, a single **`HUB-vpc`** hosts all four AWS PrivateLink Interface Endpoints (`ssm`, `ssmmessages`, `ec2messages`, and `s3`), and three completely isolated **Spoke VPCs** share them privately over **VPC Peering** and **Route 53 Private Hosted Zones (PHZs)** — with **no Internet Gateway, no NAT Gateway, no public IP addresses, no SSH port 22, and no SSH key pairs**.

---

## Architecture

```text
                    AWS Control Plane (SSM + S3 in ap-southeast-1)
                                          ▲
                                  AWS PrivateLink
                                          │
┌──────────────────────────────────────────────────────────────────────────────┐
│  HUB-vpc (10.0.0.0/16) — Centralized Interface Endpoints (10.0.1.0/24)       │
│    ├── com.amazonaws.ap-southeast-1.ssm          (private_dns_enabled=false) │
│    ├── com.amazonaws.ap-southeast-1.ssmmessages  (private_dns_enabled=false) │
│    ├── com.amazonaws.ap-southeast-1.ec2messages  (private_dns_enabled=false) │
│    └── com.amazonaws.ap-southeast-1.s3           (S3 Interface Endpoint)     │
│                                                                              │
│  Route 53 Private Hosted Zones (associated with HUB + Spoke 1, 2, 3):        │
│    • ssm.ap-southeast-1.amazonaws.com          -> HUB SSM ENI (10.0.1.x)     │
│    • ssmmessages.ap-southeast-1.amazonaws.com  -> HUB SSMMessages ENI        │
│    • ec2messages.ap-southeast-1.amazonaws.com  -> HUB EC2Messages ENI        │
│    • s3 & *.s3.ap-southeast-1.amazonaws.com    -> HUB S3 Interface ENI       │
└─────────────┬──────────────────────────┬──────────────────────────┬──────────┘
              │ VPC Peering              │ VPC Peering              │ VPC Peering
              ▼                          ▼                          ▼
┌─────────────────────────┐ ┌─────────────────────────┐ ┌─────────────────────────┐
│ Spoke-vpc1              │ │ Spoke-vpc2              │ │ Spoke-vpc3              │
│ 10.10.0.0/16            │ │ 172.16.0.0/16           │ │ 192.168.0.0/16          │
│ private-instance01      │ │ private-instance02      │ │ private-instance03      │
│ 10.10.1.201             │ │ 172.16.1.201            │ │ 192.168.1.201           │
│ (No IGW / No NAT / No22)│ │ (No IGW / No NAT / No22)│ │ (No IGW / No NAT / No22)│
└─────────────────────────┘ └─────────────────────────┘ └─────────────────────────┘
```

---

## How Traffic Flows (Packet-by-Packet)

1. **DNS Resolution (Route 53 PHZ)**: A Spoke instance (e.g., `10.10.1.201`) resolves `ssm.ap-southeast-1.amazonaws.com` or `<bucket>.s3.ap-southeast-1.amazonaws.com`. Because all four PHZs are associated with `HUB-vpc` and `Spoke-vpc1..3`, VPC DNS returns the private ENI IP inside `HUB-vpc` (`10.0.1.x`).
2. **Private Routing (VPC Peering)**: The Spoke private route table routes `10.0.0.0/16` (`HUB-vpc`) across the VPC peering connection directly into `HUB-vpc` without touching the public internet.
3. **Security Groups (Least Privilege)**:
   - Each Spoke EC2 security group has **zero inbound rules** and permits outbound TCP `443` **only** to `10.0.0.0/16` (`HUB-vpc`).
   - `hub_vpce_sg` permits inbound TCP `443` from `HUB-vpc` and all three Spoke VPC CIDRs.
4. **AWS PrivateLink**: The `HUB-vpc` Interface Endpoint forwards traffic over AWS PrivateLink to AWS SSM / Amazon S3 and returns responses to the Spoke instance via `HUB-vpc`'s peering routes.

---

## Key Design Decisions

- **Why `private_dns_enabled = false` + Route 53 PHZs?**
  AWS-managed private DNS (`private_dns_enabled = true`) only creates a hidden hosted zone for the VPC that owns the endpoint (`HUB-vpc`). Turning it off and managing custom Route 53 PHZs lets all Spoke VPCs resolve AWS service hostnames to `HUB-vpc`'s private ENI IPs.
- **Why S3 Interface Endpoint instead of S3 Gateway Endpoint?**
  S3 Gateway Endpoints are route-table-based and **cannot be shared** across VPC Peering or Transit Gateway. An **S3 Interface Endpoint** provides a private IP (ENI) in `HUB-vpc` that peered Spoke VPCs can route to privately.
- **Wildcard S3 Alias & `trimprefix`**:
  Virtual-hosted-style S3 URLs (`<bucket>.s3.ap-southeast-1.amazonaws.com`) require a `*.s3.ap-southeast-1.amazonaws.com` Alias record. Because S3 Interface Endpoint `dns_entry[0].dns_name` begins with `*.`, `trimprefix(..., "*.")` is used so Route 53 accepts the Alias target.
- **VPC Peering vs Transit Gateway**:
  VPC Peering is used here to avoid Transit Gateway attachment hourly fees during lab testing while demonstrating the exact same centralized DNS and endpoint sharing pattern.

---

## Project Structure

| File | Description |
| :--- | :--- |
| `versions.tf` | Terraform (`>= 1.12`) and AWS provider (`>= 6.0.0`) constraints |
| `providers.tf` | AWS provider configuration (`var.region`) |
| `variables.tf` | HUB/Spoke non-overlapping CIDRs, static private IPs, and `t3.micro` defaults |
| `vpcs.tf` | `HUB-vpc` (`10.0.0.0/16`) + 3 isolated Spoke VPCs, private subnets, and route tables |
| `vpc-peering.tf` | 3 Hub↔Spoke VPC peering connections (`auto_accept = true`) + bidirectional routes |
| `vpc-endpoints.tf` | 4 centralized Interface Endpoints (`ssm`, `ssmmessages`, `ec2messages`, `s3`) + `hub_vpce_sg` |
| `route53-phz.tf` | 4 Route 53 PHZs associated with all 4 VPCs + Alias A records (`s3` apex & wildcard) |
| `s3-bucket.tf` | Private demo S3 bucket (`block_public_* = true`) containing `hellocloud.txt` |
| `spoke-instances.tf` | IAM role (`AmazonSSMManagedInstanceCore` + S3 read), Spoke SGs, and 3 Ubuntu 24.04 EC2 instances |
| `outputs.tf` | VPC IDs, endpoint IDs, Spoke instance IDs/IPs, `start-session` and S3 test commands |

---

## Prerequisites

- **Terraform** `>= 1.12`
- **AWS CLI v2** configured with valid credentials
- **AWS Session Manager Plugin** installed locally

### Install Session Manager Plugin (macOS Apple Silicon)

```bash
curl "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/mac_arm64/session-manager-plugin.pkg" -o "session-manager-plugin.pkg"
sudo installer -pkg session-manager-plugin.pkg -target /
sudo ln -sf /usr/local/sessionmanagerplugin/bin/session-manager-plugin /usr/local/bin/session-manager-plugin
rm -f session-manager-plugin.pkg
session-manager-plugin --version
```

---

## Usage

### 1. Deploy Infrastructure

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

### 2. Verify SSM Agent Registration

Wait 2–3 minutes for instances to boot and register via `HUB-vpc` endpoints (`PingStatus: Online`):

```bash
aws ssm describe-instance-information --region ap-southeast-1 --output table
```

### 3. Connect to a Spoke Instance

```bash
terraform output session_manager_commands
terraform output -raw demo_s3_bucket
aws ssm start-session --target <spoke-instance-id> --region ap-southeast-1
```

### 4. Verify Private DNS, Air-Gapped Network & S3 Interface Endpoint

Run inside any Spoke instance:

```bash
ip addr
ping -c 2 -W 2 8.8.8.8
nslookup ssm.ap-southeast-1.amazonaws.com
nslookup s3.ap-southeast-1.amazonaws.com
nslookup <demo_s3_bucket>.s3.ap-southeast-1.amazonaws.com
curl -I --max-time 5 https://<demo_s3_bucket>.s3.ap-southeast-1.amazonaws.com/hellocloud.txt
```

---

## Verified Test Results (Spoke-vpc1)

| Check | Command | Observed Result |
| :--- | :--- | :--- |
| Private IP only | `ip addr` | `10.10.1.201/24` (no public IP) |
| Air-gapped network | `ping -c 2 -W 2 8.8.8.8` | `100% packet loss` (no internet route) |
| SSM PHZ resolution | `nslookup ssm.ap-southeast-1.amazonaws.com` | `10.0.1.168` (`HUB-vpc` private ENI IP) |
| S3 apex PHZ resolution | `nslookup s3.ap-southeast-1.amazonaws.com` | `10.0.1.84` (`HUB-vpc` private ENI IP) |
| S3 wildcard PHZ resolution | `nslookup <bucket>.s3.ap-southeast-1.amazonaws.com` | `10.0.1.84` (`HUB-vpc` private ENI IP) |
| Private S3 connectivity | `curl -I https://<bucket>.s3.ap-southeast-1.amazonaws.com/hellocloud.txt` | `HTTP/1.1 403 Forbidden` with `Server: AmazonS3` & `x-amz-request-id` (confirms TLS reached S3 privately via `HUB-vpc` S3 Interface Endpoint) |

---

## Clean Up

Destroy all resources after testing to avoid ongoing Interface Endpoint, EC2, and Route 53 Hosted Zone charges:

```bash
terraform destroy
```
