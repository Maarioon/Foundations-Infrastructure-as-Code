# Linux & networking notes

Short notes behind choices in this repo.

**File permissions / users.** The container runs as UID 10001 with `--cap-drop ALL`, `no-new-privileges` and a read-only root filesystem. A compromised process cannot write to the image or bind privileged ports, which is why the app listens on 8080.

**systemd.** The container is supervised by a unit (`Restart=always`) instead of `docker run -d`, so it restarts after crashes and reboots and its logs land in the journal.

**DNS in a VPC.** `enable_dns_support` and `enable_dns_hostnames` are on so instances resolve AWS service endpoints through the VPC resolver (`.2` of the VPC CIDR).

**Routing.** Each subnet is associated with exactly one route table. "Public" simply means that table has a route to an internet gateway; the data tier has only the implicit local route.

**SSH tunnelling alternative.** With SSM you can still forward a port: `aws ssm start-session --document-name AWS-StartPortForwardingSession --parameters portNumber=8080,localPortNumber=8080 --target <id>`.
