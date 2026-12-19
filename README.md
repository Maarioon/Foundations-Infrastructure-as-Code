# Foundations-Infrastructure-as-Code

> **New here? Start with the [step-by-step guide](docs/STEP-BY-STEP.md)** and the **[hands-on walkthrough](docs/WALKTHROUGH.md).** The guide walks through prerequisites, setup, building each component, deploying, verifying, troubleshooting and adapting the project to your own.

Opinionated Terraform baseline for a small AWS platform: a remote-state backend, a three-tier VPC across two availability zones, and a hardened container host that runs a multi-stage, non-root Docker image. Everything is created by Terraform; nothing is clicked together in the console.

![Architecture](docs/architecture.svg)

## What it builds

| Layer | Resources |
|---|---|
| State (`terraform/bootstrap`) | Versioned, encrypted S3 bucket for state, DynamoDB lock table, public access blocked |
| Network (`modules/vpc`) | VPC, public / private-app / isolated-data subnets in 2 AZs, IGW, NAT gateway(s), per-tier route tables, flow logs to CloudWatch, default SG locked down |
| Compute (`modules/container_host`) | EC2 in a private subnet, no SSH and no public IP, access via SSM Session Manager, IMDSv2 only, encrypted root volume, Docker pulls and runs the app image |
| App (`app/`) | Tiny Python HTTP service, multi-stage `Dockerfile`, runs as UID 10001 with a read-only root filesystem |

Subnets are carved from the VPC CIDR with `cidrsubnet`, so adding an AZ or changing the CIDR does not require hand-written ranges. The isolated data tier has **no route to the internet at all** (no IGW, no NAT) which is what you want for databases.

## Quick start

```bash
# 1. one-time: create the remote state backend
cd terraform/bootstrap
terraform init && terraform apply -var 'state_bucket_name=<globally-unique-name>'

# 2. platform
cd ../envs/dev
cp backend.hcl.example backend.hcl      # fill in bucket + table from step 1
terraform init -backend-config=backend.hcl
terraform plan -out dev.tfplan
terraform apply dev.tfplan

# 3. get a shell on the host (no SSH keys involved)
aws ssm start-session --target $(terraform output -raw host_instance_id)
```

Run the container locally first if you like:

```bash
make docker-build && make docker-run   # http://localhost:8080/healthz
```

## Design notes

- **One NAT gateway in dev, one per AZ in prod** (`single_nat_gateway`). NAT is the largest fixed cost in this stack, so the trade-off is explicit and one variable.
- **State locking** uses DynamoDB. Terraform 1.10+ can use `use_lockfile` on S3 instead; both are shown in `docs/state-backends.md`.
- **No static credentials anywhere.** The instance profile only grants `AmazonSSMManagedInstanceCore` and read access to ECR.
- **The container is the unit of delivery.** The host only runs `docker run`; replacing the image tag and re-applying rolls the service.

See [`docs/runbook.md`](docs/runbook.md) for day-2 operations and [`docs/linux-networking-notes.md`](docs/linux-networking-notes.md) for the Linux/VPC fundamentals this stack relies on (permissions, systemd, DNS resolution, routing).

## Layout

```
terraform/
  bootstrap/            S3 + DynamoDB state backend
  modules/vpc/          three-tier network
  modules/container_host/
  envs/dev/             composition root
app/                    Python service + Dockerfile
tests/                  pytest for the service
docs/                   diagram, runbook, notes
.github/workflows/      fmt / validate / tflint / tests / docker build
```

## CI

Every PR runs `terraform fmt -check`, `terraform validate` for all roots, `tflint`, unit tests, and a Docker build with a Trivy scan on the resulting image.

## License

MIT
