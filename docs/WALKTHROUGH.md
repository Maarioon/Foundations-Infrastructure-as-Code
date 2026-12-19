# Hands-on walkthrough: a Terraform foundation (remote state, three-tier VPC, hardened container host)

This is the baseline almost every AWS platform starts from. You will build it in the same order a real team does: first a safe place to keep Terraform state, then the network, then a locked-down machine that runs a container, and finally you prove each layer works. Everything is explained with the actual lines of code.

Time: about 2 hours including a cleanup. Cost while running: a NAT gateway (the main fixed cost, roughly the price of a few cents per hour) plus a small EC2 instance. Destroy it when you finish.

You need: an AWS **lab** account with admin through SSO, Terraform 1.5+, AWS CLI v2 **and the Session Manager plugin** (`aws ssm start-session` needs it), Docker Desktop, Python 3.11+.

---

## Step 1. Run the application locally first

Always prove the workload works before you build infrastructure around it.

```powershell
git clone https://github.com/Maarioon/Foundations-Infrastructure-as-Code.git
cd Foundations-Infrastructure-as-Code
python -m venv .venv; .\.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
pytest -q
docker build -t vpc-foundation-app:dev app
docker run --rm -p 8080:8080 --read-only --cap-drop ALL vpc-foundation-app:dev
```

In a second terminal: `curl http://localhost:8080/healthz` returns `{"status": "ok"}` and `curl http://localhost:8080/` returns `{"service": "vpc-foundation-app", "version": "dev", "host": "<container id>"}`.

What to notice in `app/server.py`: `build_response(path)` is a plain function from path to `(status, body)`, so `tests/test_server.py` tests the routing without starting a server; unknown paths return 404; `log_message` prints one JSON line per request, which log systems parse easily.

What to notice in `app/Dockerfile`:

| Line | Why |
|---|---|
| Two `FROM` stages (build, final) | Multi-stage: the final image carries only what it needs |
| `useradd --uid 10001 ... --shell /usr/sbin/nologin` then `USER 10001:10001` | Runs as an unprivileged user, never root |
| `HEALTHCHECK` calling `/healthz` | Docker (and orchestrators) can tell if it is alive |
| `docker run --read-only --cap-drop ALL` | The container cannot write to its filesystem or use any Linux capability; the app still runs, proving it does not need them |

---

## Step 2. Create the remote state backend (`terraform/bootstrap`)

Terraform records what it built in a **state file**. Local state is fine for one person for one afternoon; for a team it must be remote, encrypted, versioned and locked, otherwise two people can corrupt it by applying at once.

```powershell
aws sso login
aws sts get-caller-identity
cd terraform\bootstrap
terraform init
terraform apply -var "state_bucket_name=<your-unique-name>"
terraform output
```

This creates an S3 bucket (versioned so you can recover old states, encrypted, public access blocked) and a DynamoDB table used for locking. The bootstrap stack keeps its **own state locally** because it is the thing that creates the remote backend; this chicken-and-egg step is normal and done once. Note the bucket and table names from the outputs.

---

## Step 3. Understand the network module (`terraform/modules/vpc`)

Read `main.tf` top to bottom. The three lines to understand first:

```hcl
public_cidrs  = [for i, _ in local.azs : cidrsubnet(var.cidr, 8, i)]
private_cidrs = [for i, _ in local.azs : cidrsubnet(var.cidr, 8, i + 10)]
data_cidrs    = [for i, _ in local.azs : cidrsubnet(var.cidr, 8, i + 20)]
```

`cidrsubnet(prefix, 8, n)` takes the n-th /24 inside a /16. You never type a range by hand, so changing the VPC CIDR or the number of availability zones recomputes everything. For a `10.20.0.0/16` VPC and two AZs that gives public `10.20.0.0/24` and `10.20.1.0/24`, private `10.20.10.0/24` and `10.20.11.0/24`, data `10.20.20.0/24` and `10.20.21.0/24`. Offsets 0, 10 and 20 leave room to add AZs without colliding.

The three tiers differ only in their **route tables**:

| Tier | Route to the internet | Typical contents |
|---|---|---|
| Public | `aws_route.public_internet` -> internet gateway | Load balancers, NAT gateway |
| Private (app) | `aws_route.private_nat` -> NAT gateway (outbound only) | Application hosts |
| Data (isolated) | **None** | Databases: no inbound and no outbound internet path exists at all |

Also in this module: `aws_flow_log` with its CloudWatch log group and IAM role (a record of accepted and rejected traffic, essential for incident response) and `aws_default_security_group` with no rules (the default group is emptied so nothing accidentally inherits permissive rules).

`single_nat_gateway` is the cost knob: one NAT in dev, one per AZ in prod so an AZ failure does not cut every private subnet's outbound access.

---

## Step 4. Understand the container host (`terraform/modules/container_host`)

| Hardening choice | Where | Effect |
|---|---|---|
| Private subnet, no public IP | `aws_instance.host` | Not reachable from the internet |
| No SSH, no key pair | IAM profile with `AmazonSSMManagedInstanceCore` | You get a shell through SSM Session Manager, logged and IAM-controlled |
| `http_tokens = "required"`, hop limit 1 | `metadata_options` | IMDSv2 only: stops SSRF bugs stealing instance credentials, and containers cannot reach the metadata service |
| Encrypted root volume | `aws_instance.host` | Data at rest encrypted |
| Security group: one ingress rule for the app port, egress only HTTPS | `aws_vpc_security_group_*_rule` | Minimal network surface |
| Read-only ECR access | `aws_iam_role_policy_attachment.ecr_read` | Can pull the image, nothing else |

`user_data.sh.tftpl` runs at first boot: installs Docker, then writes a **systemd unit** (`app.service`) that runs `docker run --read-only --cap-drop ALL --security-opt no-new-privileges -p <port>:<port> <image>` with `Restart=always`. The host reboots or the container dies and systemd brings it back. Terraform fills `${container_port}` and `${image}` with `templatefile`.

---

## Step 5. Deploy the environment (`terraform/envs/dev`)

`envs/dev/main.tf` is the **composition root**: it calls the two modules and passes values between them (VPC outputs become host inputs). Environments differ only by this small file and its variables, which is how you later add `stage` and `prod` without copying modules.

```powershell
cd ..\envs\dev
Copy-Item backend.hcl.example backend.hcl
notepad backend.hcl                 # bucket and table from Step 2, plus the region
terraform init -backend-config=backend.hcl
terraform fmt -check -recursive ..\..
terraform validate
terraform plan -out dev.tfplan
```

Read the plan: VPC, subnets, route tables, NAT, flow logs, the instance, its role and profile. Then:

```powershell
terraform apply dev.tfplan
terraform output
```

`backend.hcl` is git-ignored because it names your bucket; the `.example` file is committed.

The image the host runs comes from a variable. Push your image to ECR (create a repo, `docker tag`, `aws ecr get-login-password | docker login ...`, `docker push`), set the image variable to that URI, and apply again. To roll out a new version, change the tag and re-apply: the host is replaced or restarted with the new image.

---

## Step 6. Prove each layer

1. **No SSH, but a shell:**

   ```powershell
   aws ssm start-session --target (terraform output -raw host_instance_id)
   ```

   Inside: `sudo systemctl status app`, `sudo docker ps`, `curl -s localhost:8080/healthz`.
2. **IMDSv2 is enforced:** from that shell, `curl -s http://169.254.169.254/latest/meta-data/` without a token returns HTTP 401; with a token header it works. The hop limit of 1 means a container on the host cannot reach it.
3. **Isolation of the data tier:** in the VPC console open the data subnets' route table; it has only the local route.
4. **Flow logs:** in CloudWatch Logs open the flow log group and see ACCEPT and REJECT records.
5. **State is remote:** `terraform state list` works from any machine with the backend config; the S3 bucket shows the state object with versions.

---

## Step 7. CI that guards the repository

`.github/workflows/ci.yml` on every pull request: `terraform fmt -check`, `terraform validate` for each root, `tflint` (rules in `.tflint.hcl`), `pytest`, and a Docker build followed by a Trivy vulnerability scan. A change that breaks formatting, uses a deprecated argument, or introduces a vulnerable base image fails before review.

## Step 8. Destroy in reverse order

```powershell
cd terraform\envs\dev ; terraform destroy
cd ..\..\bootstrap   ; terraform destroy        # empty the versioned state bucket first
```

If `destroy` of the bootstrap stack fails because the bucket is not empty, delete all object versions and delete markers first.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `aws ssm start-session` says target not connected | Instance has no route to SSM endpoints yet, or role missing | Wait 3 to 5 minutes; confirm NAT route and the `AmazonSSMManagedInstanceCore` attachment |
| `SessionManagerPlugin is not found` | Plugin not installed | Install the Session Manager plugin for your OS |
| `Error acquiring the state lock` | Interrupted run | Verify nobody is applying, then `terraform force-unlock <ID>` |
| Instance cannot pull the image | ECR policy or image URI wrong | Check the instance profile and the exact repository URI and tag |
| Plan wants to replace the instance after editing user data | User data change forces replacement | Expected; plan to roll instances rather than hand-edit them |
