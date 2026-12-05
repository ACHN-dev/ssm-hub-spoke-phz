# Multi-Region Hub-and-Spoke: Centralized S3 Interface Endpoint + Regional SSM Endpoints

This `multi-region` branch implements the exact 3-region topology (`Singapore`, `Tokyo`, `Ireland`) with **no Internet Gateway, no NAT Gateway, no public IPs, and no SSH port 22**:

- **`HUB-vpc` (Singapore `ap-southeast-1`, `10.0.0.0/16`)** hosts centralized SSM Interface Endpoints (shared by Singapore `Spoke-vpc1`) and a **Cross-Region S3 Interface Endpoint** shared by **all 3 regions** via **Inter-Region VPC Peering** and a **Cross-Region Route 53 Private Hosted Zone (`s3.ap-southeast-1.amazonaws.com`)**.
- **`Spoke-vpc1` (Singapore `ap-southeast-1`, `10.10.1.201`)** uses `HUB-vpc` for both SSM and S3.
- **`Spoke-vpc2` (Japan `ap-northeast-1`, `172.16.1.201`)** & **`Spoke-vpc3` (Ireland `eu-west-1`, `192.168.1.201`)** use **local regional SSM endpoints** for Session Manager (because AWS SSM Control Plane is strictly regional) and reach Singapore's `hellocloud.txt` S3 bucket privately over **Inter-Region VPC Peering → Singapore `HUB-vpc` S3 Interface Endpoint**.
- All 3 Spoke instances run **Amazon Linux 2023** (`aws` CLI v2 + `amazon-ssm-agent` pre-installed), so `aws s3 cp` works immediately with IAM Instance Profile credentials (no `403 Forbidden`).

---

## Architecture

```text
                        Amazon S3 (ap-southeast-1: hellocloud.txt)
                                          ▲
                                  AWS PrivateLink
                                          │
┌──────────────────────────────────────────────────────────────────────────────┐
│  HUB-vpc — Singapore (ap-southeast-1, 10.0.0.0/16)                           │
│    ├── SSM Interface Endpoints (shared with Spoke-vpc1 SG via PHZ)           │
│    └── S3 Interface Endpoint   (shared with SG + Tokyo + Ireland via PHZ)    │
└─────────────┬──────────────────────────┬──────────────────────────┬──────────┘
              │ Same-Region Peering      │ Inter-Region Peering     │ Inter-Region Peering
              ▼                          ▼                          ▼
┌─────────────────────────┐ ┌─────────────────────────┐ ┌─────────────────────────┐
│ Spoke-vpc1 (Singapore)  │ │ Spoke-vpc2 (Tokyo)      │ │ Spoke-vpc3 (Ireland)    │
│ ap-southeast-1          │ │ ap-northeast-1          │ │ eu-west-1               │
│ 10.10.1.201 (AL2023)    │ │ 172.16.1.201 (AL2023)   │ │ 192.168.1.201 (AL2023)  │
│ SSM: via HUB-vpc PHZ    │ │ SSM: local Tokyo VPCEs  │ │ SSM: local Ireland VPCEs│
│ S3:  via HUB-vpc SG     │ │ S3:  via HUB-vpc SG     │ │ S3:  via HUB-vpc SG     │
└─────────────────────────┘ └─────────────────────────┘ └─────────────────────────┘
```

---

## Usage

> [!IMPORTANT]
> If you previously ran `terraform apply` on the `main` branch, run `terraform destroy` on `main` first before switching to `multi-region` so local `terraform.tfstate` does not conflict.

### 1. Deploy Across All 3 Regions

```bash
git checkout multi-region
terraform init
terraform validate
terraform plan
terraform apply
```

### 2. Connect to Tokyo or Ireland via Session Manager

```bash
terraform output session_manager_commands

# Example: connect to Spoke-vpc2 (Tokyo) or Spoke-vpc3 (Ireland)
aws ssm start-session --target <tokyo-instance-id> --region ap-northeast-1
aws ssm start-session --target <ireland-instance-id> --region eu-west-1
```

### 3. Verify Cross-Region Private S3 Download (Inside Tokyo / Ireland Instance)

```bash
# Confirm local private IP & no internet
ip addr
ping -c 2 -W 2 8.8.8.8

# Confirm Singapore S3 resolves to Singapore HUB-vpc private IP (10.0.1.x)!
nslookup <demo_s3_bucket>.s3.ap-southeast-1.amazonaws.com

# Download hellocloud.txt from Singapore S3 privately via Inter-Region Peering!
aws s3 cp s3://<demo_s3_bucket>/hellocloud.txt /tmp/hellocloud.txt --region ap-southeast-1
cat /tmp/hellocloud.txt
```

### 4. Clean Up

```bash
terraform destroy
```
