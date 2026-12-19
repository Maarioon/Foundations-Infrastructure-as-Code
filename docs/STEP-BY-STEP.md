# Foundations-Infrastructure-as-Code: step-by-step guide

> Follow this document from top to bottom and you will have the whole project running on your own machine, understand every moving part, and know exactly what to change to build your own version. Commands are given for **Windows PowerShell** and for **macOS / Linux (bash)** wherever they differ.

## Contents

1. [What you are building](#what-you-are-building)
2. [Prerequisites](#prerequisites)
3. [Get the code](#get-the-code)
4. [Project map: what every file is for](#project-map-what-every-file-is-for)
5. [Set up your local environment](#set-up-your-local-environment)
6. [Build and understand it, step by step](#build-and-understand-it-step-by-step)
7. [Deploy the infrastructure](#deploy-the-infrastructure)
8. [Verify it works](#verify-it-works)
9. [How the CI pipeline protects you](#how-the-ci-pipeline-protects-you)
10. [Make it your own](#make-it-your-own)
11. [Troubleshooting](#troubleshooting)
12. [Clean up](#clean-up)
13. [Further reading](#further-reading)

## What you are building

Opinionated Terraform baseline for a small AWS platform: a remote-state backend, a three-tier VPC across two availability zones, and a hardened container host that runs a multi-stage, non-root Docker image. Everything is created by Terraform; nothing is clicked together in the console.

![Architecture](architecture.svg)

*Figure 1: the architecture you will assemble. The same diagram, with a written walkthrough of every box and arrow, is in [architecture.md](architecture.md).*

| | |
|---|---|
| Difficulty | Intermediate |
| Time to reproduce | 3 to 5 hours including cloud deployment |
| What you need | Git, Python 3.11+, Terraform 1.5+, AWS CLI v2, Docker Desktop (with Compose v2), GNU Make (optional) |
| Cloud cost | Deploying the Terraform creates billable AWS resources; see [Clean up](#clean-up). Running the tests costs nothing. |

**How much has been verified.** The unit tests pass (3 tests on the last run). `terraform validate` passes for the Terraform in this repo, but it has **not** been applied to a real AWS account by the author, so read the plan carefully before you apply. Anything not listed here is a design described in the documentation rather than something measured.

## Prerequisites

Install each tool below, then run its check command. Every check should print a version number rather than an error.

| Tool | Windows (PowerShell) | macOS (Homebrew) | Check |
|---|---|---|---|
| Git | `winget install --id Git.Git -e` | `brew install git` | `git --version` |
| Python 3.12+ | `winget install --id Python.Python.3.12 -e` | `brew install python@3.12` | `python --version` |
| Terraform 1.6.0+ | `winget install --id Hashicorp.Terraform -e` | `brew install hashicorp/tap/terraform` | `terraform version` |
| AWS CLI v2 | `winget install --id Amazon.AWSCLI -e` | `brew install awscli` | `aws --version` |
| Docker Desktop (with Compose v2) | `winget install --id Docker.DockerDesktop -e` | `brew install --cask docker` | `docker compose version` |
| GNU Make (optional) | `winget install --id GnuWin32.Make -e` | `xcode-select --install` | `make --version` |

On Linux use your package manager (`apt`, `dnf`, ...) or the vendor's download page for the same tools.

**An AWS account** is also required for the deployment steps. Create one at <https://aws.amazon.com>, then create an IAM user or SSO profile for yourself (do not use the root user for daily work), and configure it:

```bash
aws configure sso        # recommended: short-lived credentials
# or: aws configure         # access key + secret for an IAM user
aws sts get-caller-identity   # prints the account you are about to change
```
Always run that last command before `terraform apply`. It prints the account ID and ARN that Terraform will act on. **Never paste that account ID into a public repository, issue or screenshot.**

## Get the code

```bash
git clone https://github.com/Maarioon/Foundations-Infrastructure-as-Code.git
cd Foundations-Infrastructure-as-Code
```
Look around before you run anything:

```bash
ls            # macOS / Linux
dir           # Windows
```
## Project map: what every file is for

| Path | What it is |
|---|---|
| `.editorconfig` | Editor formatting rules |
| `.github/workflows/ci.yml` | GitHub Actions pipeline (lint, test, validate on every push and pull request) |
| `.gitignore` | Files Git must never track (virtualenvs, state, secrets) |
| `.tflint.hcl` | HCL configuration |
| `LICENSE` | MIT license |
| `Makefile` | Shortcut targets: docker-build, docker-run, test, fmt, validate |
| `README.md` | Project overview |
| `app/.dockerignore` | Supporting file |
| `app/Dockerfile` | Container image build |
| `app/server.py` | Minimal HTTP service used as the container workload. |
| `docs/architecture.md` | Documentation |
| `docs/architecture.svg` | Architecture diagram (vector) |
| `docs/linux-networking-notes.md` | Documentation |
| `docs/runbook.md` | Documentation |
| `docs/state-backends.md` | Documentation |
| `requirements-dev.txt` | Python dependencies |
| `terraform/bootstrap/.terraform.lock.hcl` | Pinned provider checksums (commit this file) |
| `terraform/bootstrap/main.tf` | Terraform configuration (6 resources) |
| `terraform/bootstrap/outputs.tf` | Terraform configuration (2 outputs) |
| `terraform/bootstrap/variables.tf` | Terraform configuration (3 variables) |
| `terraform/bootstrap/versions.tf` | Terraform and provider version pins |
| `terraform/envs/dev/.terraform.lock.hcl` | Pinned provider checksums (commit this file) |
| `terraform/envs/dev/backend.hcl.example` | Supporting file |
| `terraform/envs/dev/main.tf` | Terraform configuration (2 modules) |
| `terraform/envs/dev/outputs.tf` | Terraform configuration (3 outputs) |
| `terraform/envs/dev/variables.tf` | Terraform configuration (3 variables) |
| `terraform/envs/dev/versions.tf` | Terraform and provider version pins |
| `terraform/modules/container_host/main.tf` | Terraform configuration (8 resources) |
| `terraform/modules/container_host/outputs.tf` | Terraform configuration (3 outputs) |
| `terraform/modules/container_host/user_data.sh.tftpl` | Terraform template file |
| `terraform/modules/container_host/variables.tf` | Terraform configuration (7 variables) |
| `terraform/modules/vpc/main.tf` | Terraform configuration (20 resources) |
| `terraform/modules/vpc/outputs.tf` | Terraform configuration (5 outputs) |
| `terraform/modules/vpc/variables.tf` | Terraform configuration (5 variables) |
| `tests/test_server.py` | Unit tests (3 test functions) |

## Set up your local environment

**Step 1. Create an isolated Python environment** so this project's packages do not mix with anything else on your machine.

Windows PowerShell:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
```
If PowerShell refuses to run the script, run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once and retry.

macOS / Linux:

```bash
python3 -m venv .venv
source .venv/bin/activate
```
Your prompt now starts with `(.venv)`. Everything you install from here stays inside this folder.

**Step 2. Install the dependencies.**

```bash
pip install -r requirements-dev.txt
```
`requirements-dev.txt` lists exactly what is needed:

```text
pytest>=8
ruff>=0.5
```
**Step 3. Run the tests.** This is the quickest way to prove your environment is correct.

```bash
python -m pytest -v
```
What you should see: every test line ending in `PASSED`, and a final summary like:

```text
3 passed, 1 warning in 0.06s
```
## Build and understand it, step by step

This is the heart of the guide. Each step explains **what** you are building, **why** it is designed that way, and shows the real code from this repository so you can copy the approach for your own project.

### Step 1. Minimal HTTP service used as the container workload.

**What and why.** Minimal HTTP service used as the container workload.

**Files for this step:** `app/server.py`

`app/server.py` explained: Minimal HTTP service used as the container workload.

| Name | Kind | Signature | Notes |
|---|---|---|---|
| `build_response` | def | `(path: str) -> tuple[int, dict]` | see source |
| `Handler` | class | `(BaseHTTPRequestHandler)` | Methods: `do_GET`, `log_message` |
| `main` | def | `() -> None` | see source |

**Reading guide.** Read the code in this order; each entry says what the function takes, what it decides, what it calls and what it gives back, so you can follow the logic before reading the lines.

- `build_response` (line 10)
  - **Takes** `path` (`str`)
  - **Decides on** `path == '/healthz'`; `path == '/'`
  - **Calls** `gethostname`
  - **Returns** `(404, {'error': 'not found'})`; `(200, {'status': 'ok'})`; `(200, {'service': 'vpc-foundation-app', 'version': VERSION, 'host': so`
- `Handler.do_GET` (line 19)
  - **Calls** `build_response`, `encode`, `send_response`, `send_header`, `end_headers`, `write`, `dumps`
- `Handler.log_message` (line 28)
  - **Takes** `fmt`
  - **Calls** `print`, `dumps`
- `main` (line 32)
  - **Calls** `serve_forever`, `ThreadingHTTPServer`

<details>
<summary><code>app/server.py</code> (38 lines) &mdash; click to read the full file</summary>

```python
"""Minimal HTTP service used as the container workload."""
import json
import os
import socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = os.environ.get("APP_VERSION", "dev")


def build_response(path: str) -> tuple[int, dict]:
    if path == "/healthz":
        return 200, {"status": "ok"}
    if path == "/":
        return 200, {"service": "vpc-foundation-app", "version": VERSION, "host": socket.gethostname()}
    return 404, {"error": "not found"}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):  # noqa: N802 (stdlib naming)
        status, body = build_response(self.path.split("?")[0])
        payload = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, fmt, *args):  # structured-ish single line logs
        print(json.dumps({"client": self.client_address[0], "msg": fmt % args}), flush=True)


def main() -> None:
    port = int(os.environ.get("PORT", "8080"))
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()


if __name__ == "__main__":
    main()
```

</details>

**Checkpoint 1.** Run `python -m pytest -v` again; the tests that exercise these files must still pass. If a test fails, the failure message names the exact function and the expected value.

### Running the code directly

These modules have a command-line entry point. Run each with `--help` first to see its options (modules without argparse will simply run):

```bash
python -m app.server --help
```

### Shortcut commands

The `Makefile` wraps the common commands. Available targets:

```text
docker-build
docker-run
test
fmt
validate
```
Run one with `make <target>`. On Windows without `make`, open the `Makefile` and run the listed commands by hand.

### Environment variables this project reads

Set these in the same terminal before running the commands that need them. Never commit real values.

| Variable | Used in |
|---|---|
| `APP_VERSION` | `app/server.py` |
| `PORT` | `app/server.py` |

Windows PowerShell:

```powershell
$env:APP_VERSION = "your-value-here"
$env:PORT = "your-value-here"
```
macOS / Linux:

```bash
export APP_VERSION="your-value-here"
export PORT="your-value-here"
```
### Commands and notes from the project documentation

These sections come from the project's own README and cover the project-specific commands in the order the author uses them.

**Quick start**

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

**CI**

Every PR runs `terraform fmt -check`, `terraform validate` for all roots, `tflint`, unit tests, and a Docker build with a Trivy scan on the resulting image.

## Deploy the infrastructure

> **Read this first.** The commands below create real AWS resources in your account, and some of them cost money while they exist. `terraform plan` is free and changes nothing, so always run it and read it before `apply`. When you finish experimenting run `terraform destroy` (see [Clean up](#clean-up)).

### Terraform root: `terraform/bootstrap`

Files: `main.tf`, `outputs.tf`, `variables.tf`, `versions.tf`. Providers: aws.

**Variables you can set**

| Variable | Type | Default | Meaning |
|---|---|---|---|
| `region` | `string` | `"us-east-1"` | see the file |
| `state_bucket_name` | `string` | `(required)` | Globally unique S3 bucket name for Terraform state. |
| `lock_table_name` | `string` | `"terraform-locks"` | see the file |

**Resources it creates and why each exists**

| Resource | Name | Purpose |
|---|---|---|
| `aws_s3_bucket` | `state` | S3 bucket |
| `aws_s3_bucket_versioning` | `state` | Turns on object versioning for a bucket |
| `aws_s3_bucket_server_side_encryption_configuration` | `state` | Default encryption for a bucket |
| `aws_s3_bucket_public_access_block` | `state` | Blocks all public access to a bucket |
| `aws_s3_bucket_policy` | `state` | Bucket policy (who may do what) |
| `aws_dynamodb_table` | `locks` | DynamoDB table |

**Outputs printed after apply:** `state_bucket`, `lock_table`

**Step 1. Move into the folder and download the providers**

```bash
cd terraform/bootstrap
terraform init
```
`init` downloads the provider plugins and prepares the working directory. It is safe to run repeatedly.

**Step 2. Format and validate** (catches typos and wrong argument names without touching AWS)

```bash
terraform fmt -check
terraform validate
```
You should see `Success! The configuration is valid.`

**Step 3. (Optional) override variables.** Create `terraform.tfvars` next to the `.tf` files. It is git-ignored, so values stay private:

```hcl
region = "us-east-1"
state_bucket_name = "CHANGE_ME"
lock_table_name = "terraform-locks"
```
**Step 4. Preview the changes**

```bash
terraform plan -out tfplan
```
Read the list. `+` means create, `~` update in place, `-` destroy. On a first run you should see only `+` lines. If you see anything you do not understand, stop and ask before continuing.

**Step 5. Apply exactly the plan you reviewed**

```bash
terraform apply tfplan
```
**Step 6. Confirm the result**

```bash
terraform output
terraform state list
```
<details>
<summary><code>terraform/bootstrap/main.tf</code> (66 lines) &mdash; click to read the full file</summary>

```hcl
provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "vpc-foundation", ManagedBy = "terraform", Component = "state-backend" }
  }
}

resource "aws_s3_bucket" "state" {
  bucket = var.state_bucket_name
  # State is irreplaceable; make accidental destroy hard.
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "aws_iam_policy_document" "tls_only" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.tls_only.json
}

resource "aws_dynamodb_table" "locks" {
  name         = var.lock_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"
  attribute {
    name = "LockID"
    type = "S"
  }
  point_in_time_recovery { enabled = true }
}
```

</details>

<details>
<summary><code>terraform/bootstrap/outputs.tf</code> (2 lines) &mdash; click to read the full file</summary>

```hcl
output "state_bucket" { value = aws_s3_bucket.state.id }
output "lock_table" { value = aws_dynamodb_table.locks.name }
```

</details>

<details>
<summary><code>terraform/bootstrap/variables.tf</code> (14 lines) &mdash; click to read the full file</summary>

```hcl
variable "region" {
  type    = string
  default = "us-east-1"
}

variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for Terraform state."
  type        = string
}

variable "lock_table_name" {
  type    = string
  default = "terraform-locks"
}
```

</details>

<details>
<summary><code>terraform/bootstrap/versions.tf</code> (9 lines) &mdash; click to read the full file</summary>

```hcl
terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.60"
    }
  }
}
```

</details>

### Terraform root: `terraform/envs/dev`

Files: `main.tf`, `outputs.tf`, `variables.tf`, `versions.tf`. Providers: aws.

**Variables you can set**

| Variable | Type | Default | Meaning |
|---|---|---|---|
| `region` | `string` | `"us-east-1"` | see the file |
| `vpc_cidr` | `string` | `"10.20.0.0/16"` | see the file |
| `app_image` | `string` | `(required)` | Image to run on the host, e.g. <account>.dkr.ecr.us-east-1.amazonaws.com/vpcf-app:1.0.0 |

**Outputs printed after apply:** `vpc_id`, `host_instance_id`, `subnets`

**Step 1. Move into the folder and download the providers**

```bash
cd terraform/envs/dev
terraform init
```
`init` downloads the provider plugins and prepares the working directory. It is safe to run repeatedly.

**Step 2. Format and validate** (catches typos and wrong argument names without touching AWS)

```bash
terraform fmt -check
terraform validate
```
You should see `Success! The configuration is valid.`

**Step 3. (Optional) override variables.** Create `terraform.tfvars` next to the `.tf` files. It is git-ignored, so values stay private:

```hcl
region = "us-east-1"
vpc_cidr = "10.20.0.0/16"
app_image = "CHANGE_ME"
```
**Step 4. Preview the changes**

```bash
terraform plan -out tfplan
```
Read the list. `+` means create, `~` update in place, `-` destroy. On a first run you should see only `+` lines. If you see anything you do not understand, stop and ask before continuing.

**Step 5. Apply exactly the plan you reviewed**

```bash
terraform apply tfplan
```
**Step 6. Confirm the result**

```bash
terraform output
terraform state list
```
<details>
<summary><code>terraform/envs/dev/main.tf</code> (22 lines) &mdash; click to read the full file</summary>

```hcl
provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "vpc-foundation", Environment = "dev", ManagedBy = "terraform" }
  }
}

module "vpc" {
  source             = "../../modules/vpc"
  name               = "vpcf-dev"
  cidr               = var.vpc_cidr
  single_nat_gateway = true
}

module "container_host" {
  source                = "../../modules/container_host"
  name                  = "vpcf-dev"
  vpc_id                = module.vpc.vpc_id
  subnet_id             = module.vpc.private_subnet_ids[0]
  image                 = var.app_image
  allowed_ingress_cidrs = [var.vpc_cidr]
}
```

</details>

<details>
<summary><code>terraform/envs/dev/outputs.tf</code> (9 lines) &mdash; click to read the full file</summary>

```hcl
output "vpc_id" { value = module.vpc.vpc_id }
output "host_instance_id" { value = module.container_host.instance_id }
output "subnets" {
  value = {
    public  = module.vpc.public_subnet_ids
    private = module.vpc.private_subnet_ids
    data    = module.vpc.data_subnet_ids
  }
}
```

</details>

<details>
<summary><code>terraform/envs/dev/variables.tf</code> (14 lines) &mdash; click to read the full file</summary>

```hcl
variable "region" {
  type    = string
  default = "us-east-1"
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "app_image" {
  description = "Image to run on the host, e.g. <account>.dkr.ecr.us-east-1.amazonaws.com/vpcf-app:1.0.0"
  type        = string
}
```

</details>

<details>
<summary><code>terraform/envs/dev/versions.tf</code> (13 lines) &mdash; click to read the full file</summary>

```hcl
terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.60"
    }
  }
}

terraform {
  backend "s3" {}
}
```

</details>

### Terraform root: `terraform/modules/container_host`

Files: `main.tf`, `outputs.tf`, `variables.tf`. Providers: see versions.tf.

**Variables you can set**

| Variable | Type | Default | Meaning |
|---|---|---|---|
| `name` | `string` | `(required)` | see the file |
| `vpc_id` | `string` | `(required)` | see the file |
| `subnet_id` | `string` | `(required)` | Private subnet for the host. |
| `image` | `string` | `(required)` | Container image reference, including tag. |
| `container_port` | `number` | `8080` | see the file |
| `instance_type` | `string` | `"t3.micro"` | see the file |
| `allowed_ingress_cidrs` | `list(string)` | `[]` | CIDRs allowed to reach the container port (e.g. a load balancer subnet). |

**Resources it creates and why each exists**

| Resource | Name | Purpose |
|---|---|---|
| `aws_iam_role` | `host` | IAM role that a service or user assumes |
| `aws_iam_role_policy_attachment` | `ssm` | Attaches a managed policy to a role |
| `aws_iam_role_policy_attachment` | `ecr_read` | Attaches a managed policy to a role |
| `aws_iam_instance_profile` | `host` | Supporting resource; see the file |
| `aws_security_group` | `host` | Stateful firewall rules |
| `aws_vpc_security_group_ingress_rule` | `app` | Supporting resource; see the file |
| `aws_vpc_security_group_egress_rule` | `https_out` | Supporting resource; see the file |
| `aws_instance` | `host` | Supporting resource; see the file |

**Outputs printed after apply:** `instance_id`, `private_ip`, `security_group_id`

**Step 1. Move into the folder and download the providers**

```bash
cd terraform/modules/container_host
terraform init
```
`init` downloads the provider plugins and prepares the working directory. It is safe to run repeatedly.

**Step 2. Format and validate** (catches typos and wrong argument names without touching AWS)

```bash
terraform fmt -check
terraform validate
```
You should see `Success! The configuration is valid.`

**Step 3. (Optional) override variables.** Create `terraform.tfvars` next to the `.tf` files. It is git-ignored, so values stay private:

```hcl
name = "CHANGE_ME"
vpc_id = "CHANGE_ME"
subnet_id = "CHANGE_ME"
image = "CHANGE_ME"
container_port = 8080
instance_type = "t3.micro"
```
**Step 4. Preview the changes**

```bash
terraform plan -out tfplan
```
Read the list. `+` means create, `~` update in place, `-` destroy. On a first run you should see only `+` lines. If you see anything you do not understand, stop and ask before continuing.

**Step 5. Apply exactly the plan you reviewed**

```bash
terraform apply tfplan
```
**Step 6. Confirm the result**

```bash
terraform output
terraform state list
```
<details>
<summary><code>terraform/modules/container_host/main.tf</code> (88 lines) &mdash; click to read the full file</summary>

```hcl
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "host" {
  name               = "${var.name}-host"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.host.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "ecr_read" {
  role       = aws_iam_role.host.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

resource "aws_iam_instance_profile" "host" {
  name = "${var.name}-host"
  role = aws_iam_role.host.name
}

resource "aws_security_group" "host" {
  name_prefix = "${var.name}-host-"
  description = "Container host: app port from approved CIDRs only"
  vpc_id      = var.vpc_id
  lifecycle { create_before_destroy = true }
}

resource "aws_vpc_security_group_ingress_rule" "app" {
  for_each          = toset(var.allowed_ingress_cidrs)
  security_group_id = aws_security_group.host.id
  cidr_ipv4         = each.value
  from_port         = var.container_port
  to_port           = var.container_port
  ip_protocol       = "tcp"
  description       = "App traffic"
}

resource "aws_vpc_security_group_egress_rule" "https_out" {
  security_group_id = aws_security_group.host.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS to ECR, SSM, package mirrors via NAT"
}

resource "aws_instance" "host" {
  ami                    = data.aws_ssm_parameter.al2023.value
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.host.id]
  iam_instance_profile   = aws_iam_instance_profile.host.name

  associate_public_ip_address = false

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
    volume_size = 20
  }

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    image          = var.image
    container_port = var.container_port
  })
  user_data_replace_on_change = true

  tags = { Name = "${var.name}-host" }
}
```

</details>

<details>
<summary><code>terraform/modules/container_host/outputs.tf</code> (3 lines) &mdash; click to read the full file</summary>

```hcl
output "instance_id" { value = aws_instance.host.id }
output "private_ip" { value = aws_instance.host.private_ip }
output "security_group_id" { value = aws_security_group.host.id }
```

</details>

<details>
<summary><code>terraform/modules/container_host/variables.tf</code> (33 lines) &mdash; click to read the full file</summary>

```hcl
variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  description = "Private subnet for the host."
  type        = string
}

variable "image" {
  description = "Container image reference, including tag."
  type        = string
}

variable "container_port" {
  type    = number
  default = 8080
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "allowed_ingress_cidrs" {
  description = "CIDRs allowed to reach the container port (e.g. a load balancer subnet)."
  type        = list(string)
  default     = []
}
```

</details>

### Terraform root: `terraform/modules/vpc`

Files: `main.tf`, `outputs.tf`, `variables.tf`. Providers: see versions.tf.

**Variables you can set**

| Variable | Type | Default | Meaning |
|---|---|---|---|
| `name` | `string` | `(required)` | see the file |
| `cidr` | `string` | `"10.20.0.0/16"` | see the file |
| `az_count` | `number` | `2` | see the file |
| `single_nat_gateway` | `bool` | `true` | One shared NAT (cheap, dev) or one per AZ (resilient, prod). |
| `flow_log_retention_days` | `number` | `30` | see the file |

**Resources it creates and why each exists**

| Resource | Name | Purpose |
|---|---|---|
| `aws_vpc` | `this` | Virtual private network |
| `aws_internet_gateway` | `this` | Internet gateway for a VPC |
| `aws_subnet` | `public` | Subnet inside a VPC |
| `aws_subnet` | `private` | Subnet inside a VPC |
| `aws_subnet` | `data` | Subnet inside a VPC |
| `aws_eip` | `nat` | Supporting resource; see the file |
| `aws_nat_gateway` | `this` | NAT gateway for outbound-only internet from private subnets |
| `aws_route_table` | `public` | Route table |
| `aws_route` | `public_internet` | A route inside a route table |
| `aws_route_table_association` | `public` | Associates a subnet with a route table |
| `aws_route_table` | `private` | Route table |
| `aws_route` | `private_nat` | A route inside a route table |
| `aws_route_table_association` | `private` | Associates a subnet with a route table |
| `aws_route_table` | `data` | Route table |
| `aws_route_table_association` | `data` | Associates a subnet with a route table |
| `aws_default_security_group` | `default` | Supporting resource; see the file |
| `aws_cloudwatch_log_group` | `flow` | CloudWatch log group |
| `aws_iam_role` | `flow` | IAM role that a service or user assumes |
| `aws_iam_role_policy` | `flow` | Inline permissions attached to a role |
| `aws_flow_log` | `this` | Supporting resource; see the file |

**Outputs printed after apply:** `vpc_id`, `vpc_cidr`, `public_subnet_ids`, `private_subnet_ids`, `data_subnet_ids`

**Step 1. Move into the folder and download the providers**

```bash
cd terraform/modules/vpc
terraform init
```
`init` downloads the provider plugins and prepares the working directory. It is safe to run repeatedly.

**Step 2. Format and validate** (catches typos and wrong argument names without touching AWS)

```bash
terraform fmt -check
terraform validate
```
You should see `Success! The configuration is valid.`

**Step 3. (Optional) override variables.** Create `terraform.tfvars` next to the `.tf` files. It is git-ignored, so values stay private:

```hcl
name = "CHANGE_ME"
cidr = "10.20.0.0/16"
az_count = 2
single_nat_gateway = true
flow_log_retention_days = 30
```
**Step 4. Preview the changes**

```bash
terraform plan -out tfplan
```
Read the list. `+` means create, `~` update in place, `-` destroy. On a first run you should see only `+` lines. If you see anything you do not understand, stop and ask before continuing.

**Step 5. Apply exactly the plan you reviewed**

```bash
terraform apply tfplan
```
**Step 6. Confirm the result**

```bash
terraform output
terraform state list
```
<details>
<summary><code>terraform/modules/vpc/main.tf</code> (158 lines) &mdash; click to read the full file</summary>

```hcl
data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs       = slice(data.aws_availability_zones.available.names, 0, var.az_count)
  nat_count = var.single_nat_gateway ? 1 : var.az_count
  # /16 -> /24s: public 0..n, app 10..n, data 20..n
  public_cidrs  = [for i, _ in local.azs : cidrsubnet(var.cidr, 8, i)]
  private_cidrs = [for i, _ in local.azs : cidrsubnet(var.cidr, 8, i + 10)]
  data_cidrs    = [for i, _ in local.azs : cidrsubnet(var.cidr, 8, i + 20)]
}

resource "aws_vpc" "this" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = var.name }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-igw" }
}

resource "aws_subnet" "public" {
  count                   = var.az_count
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.public_cidrs[count.index]
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false
  tags                    = { Name = "${var.name}-public-${local.azs[count.index]}", Tier = "public" }
}

resource "aws_subnet" "private" {
  count             = var.az_count
  vpc_id            = aws_vpc.this.id
  cidr_block        = local.private_cidrs[count.index]
  availability_zone = local.azs[count.index]
  tags              = { Name = "${var.name}-app-${local.azs[count.index]}", Tier = "app" }
}

resource "aws_subnet" "data" {
  count             = var.az_count
  vpc_id            = aws_vpc.this.id
  cidr_block        = local.data_cidrs[count.index]
  availability_zone = local.azs[count.index]
  tags              = { Name = "${var.name}-data-${local.azs[count.index]}", Tier = "data" }
}

resource "aws_eip" "nat" {
  count  = local.nat_count
  domain = "vpc"
  tags   = { Name = "${var.name}-nat-${count.index}" }
}

resource "aws_nat_gateway" "this" {
  count         = local.nat_count
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  tags          = { Name = "${var.name}-nat-${count.index}" }
  depends_on    = [aws_internet_gateway.this]
}

# --- routing -------------------------------------------------------------
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-public" }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  count          = var.az_count
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  count  = var.az_count
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-app-${local.azs[count.index]}" }
}

resource "aws_route" "private_nat" {
  count                  = var.az_count
  route_table_id         = aws_route_table.private[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[var.single_nat_gateway ? 0 : count.index].id
}

resource "aws_route_table_association" "private" {
  count          = var.az_count
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

# Data tier: local routes only. No IGW, no NAT.
resource "aws_route_table" "data" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-data" }
}

resource "aws_route_table_association" "data" {
  count          = var.az_count
  subnet_id      = aws_subnet.data[count.index].id
  route_table_id = aws_route_table.data.id
}

# --- hardening -----------------------------------------------------------
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.this.id
  # no ingress / egress rules: the default SG is unusable on purpose
  tags = { Name = "${var.name}-default-deny" }
}

resource "aws_cloudwatch_log_group" "flow" {
  name              = "/vpc/${var.name}/flow-logs"
  retention_in_days = var.flow_log_retention_days
}

data "aws_iam_policy_document" "flow_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "flow" {
  name               = "${var.name}-flow-logs"
  assume_role_policy = data.aws_iam_policy_document.flow_assume.json
}

data "aws_iam_policy_document" "flow_write" {
  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${aws_cloudwatch_log_group.flow.arn}:*"]
  }
}

resource "aws_iam_role_policy" "flow" {
  role   = aws_iam_role.flow.id
  policy = data.aws_iam_policy_document.flow_write.json
}

resource "aws_flow_log" "this" {
  vpc_id          = aws_vpc.this.id
  traffic_type    = "ALL"
  log_destination = aws_cloudwatch_log_group.flow.arn
  iam_role_arn    = aws_iam_role.flow.arn
}
```

</details>

<details>
<summary><code>terraform/modules/vpc/outputs.tf</code> (5 lines) &mdash; click to read the full file</summary>

```hcl
output "vpc_id" { value = aws_vpc.this.id }
output "vpc_cidr" { value = aws_vpc.this.cidr_block }
output "public_subnet_ids" { value = aws_subnet.public[*].id }
output "private_subnet_ids" { value = aws_subnet.private[*].id }
output "data_subnet_ids" { value = aws_subnet.data[*].id }
```

</details>

<details>
<summary><code>terraform/modules/vpc/variables.tf</code> (32 lines) &mdash; click to read the full file</summary>

```hcl
variable "name" {
  type = string
}

variable "cidr" {
  type    = string
  default = "10.20.0.0/16"
  validation {
    condition     = can(cidrhost(var.cidr, 0))
    error_message = "cidr must be a valid IPv4 CIDR block."
  }
}

variable "az_count" {
  type    = number
  default = 2
  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "Use 2 or 3 availability zones."
  }
}

variable "single_nat_gateway" {
  description = "One shared NAT (cheap, dev) or one per AZ (resilient, prod)."
  type        = bool
  default     = true
}

variable "flow_log_retention_days" {
  type    = number
  default = 30
}
```

</details>

## Verify it works

The tests are the executable specification of the behaviour. Run them all, then one file or one test while you work:

```bash
python -m pytest -v
python -m pytest tests/ -k <word-in-test-name> -v
```
| Test file | Test | What it proves |
|---|---|---|
| `tests/test_server.py` | `test_health` | Health. |
| `tests/test_server.py` | `test_root_has_version_and_host` | Root has version and host. |
| `tests/test_server.py` | `test_unknown_path_is_404` | Unknown path is 404. |

To see that a test genuinely protects behaviour, break the code on purpose (for example change a threshold constant), run the tests, watch the matching test fail with a clear message, then undo the change.

## How the CI pipeline protects you

`.github/workflows/ci.yml` runs automatically on every push and pull request on GitHub, so nobody can merge code that breaks the checks. Its steps, in order:

1. **validate**: `|`

Open the **Actions** tab of your fork to watch it run. A red cross means a step failed; click it to read the log, fix the cause locally with the same command, and push again.

<details>
<summary><code>.github/workflows/ci.yml</code> (47 lines) &mdash; click to read the full file</summary>

```yaml
name: ci
on:
  pull_request:
  push:
    branches: [main]

permissions:
  contents: read

jobs:
  terraform:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
        with: { terraform_version: 1.9.8 }
      - run: terraform fmt -check -recursive terraform
      - name: validate
        run: |
          for d in terraform/bootstrap terraform/envs/dev; do
            (cd "$d" && terraform init -backend=false -input=false && terraform validate)
          done
      - uses: terraform-linters/setup-tflint@v4
      - run: tflint --recursive

  app:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with: { python-version: "3.12" }
      - run: pip install -r requirements-dev.txt
      - run: ruff check app tests
      - run: python -m pytest -q

  image:
    runs-on: ubuntu-latest
    needs: app
    steps:
      - uses: actions/checkout@v4
      - run: docker build -t app:ci app
      - uses: aquasecurity/trivy-action@0.28.0
        with:
          image-ref: app:ci
          severity: HIGH,CRITICAL
          exit-code: "1"
          ignore-unfixed: true
```

</details>

## Make it your own

Follow this checklist to turn the project into your own, not a copy of mine:

1. **Fork or copy.** Click *Fork* on GitHub (or `git clone` then delete `.git` and run `git init`) so history starts clean.
2. **Rename identifiers.** Search for the project's resource and package names and replace them with yours: `git grep -n "<old-name>"`.
3. **Set your own values.** Put your region, domain names and sizing in `terraform.tfvars`; nothing account-specific is committed. Never commit state files or credentials.
4. **Change one resource at a time.** Edit a `.tf` file, run `terraform plan`, read the diff, apply, and commit. Small steps are easy to roll back.
5. **Keep the tests green.** They are your safety net when you change thresholds, schemas or rules.
6. **Update the diagram** in `docs/architecture.svg` and the notes in `docs/architecture.md` whenever the design changes, so the documentation stays true.
7. **Never commit secrets or account IDs.** Use environment variables or a secret manager; `.gitignore` already excludes common secret files.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `python` is not recognized | Python not on PATH | Reinstall and tick *Add python.exe to PATH*; or use `py` on Windows |
| `ModuleNotFoundError` when running tests | Virtual environment not active or dependencies not installed | Activate `.venv`, then re-run the install command |
| PowerShell: *running scripts is disabled* | Execution policy | `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| `pytest` collects 0 tests | Wrong directory | Run it from the repository root, where `conftest.py` lives |
| `Error: No valid credential sources found` | AWS credentials missing or expired | `aws sso login` or `aws configure`, then `aws sts get-caller-identity` |
| `AccessDenied` during apply | The IAM identity lacks permission | Attach the permissions the failing service needs; the message names the action |
| `BucketAlreadyExists` / name taken | S3 and some other names are global | Add a unique suffix variable to the name |
| `Error acquiring the state lock` | A previous run was interrupted | Confirm nobody else is running, then `terraform force-unlock <ID>` |
| Plan wants to destroy something unexpectedly | Resource renamed or moved | Use `terraform state mv` or a `moved` block instead of recreating |
| Provider download fails (`PROTOCOL_ERROR`, timeout) | Flaky network | Re-run `terraform init`; set `TF_PLUGIN_CACHE_DIR` to cache providers |
| `Cannot connect to the Docker daemon` | Docker Desktop not running | Start it and wait for the whale icon to settle |
| Port already allocated | Another program uses the port | Stop it or change the left side of the port mapping |
| Container keeps restarting | Dependency not ready or bad config | `docker compose logs <service>` |

## Clean up

Destroy cloud resources as soon as you finish so they stop costing money:

```bash
terraform destroy
```
Review the list, type `yes`, and wait. Afterwards check the AWS console (or `terraform state list`, which should be empty). Some resources such as KMS keys are scheduled for deletion after a waiting period; that is normal.

Leave the Python environment with `deactivate` and delete the `.venv` folder when you no longer need it.

## Further reading

- [Terraform AWS provider docs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [pytest documentation](https://docs.pytest.org/)
- [AWS documentation](https://docs.aws.amazon.com/)
- [GitHub Actions documentation](https://docs.github.com/actions)

- Architecture write-up for this repo: [architecture.md](architecture.md)

