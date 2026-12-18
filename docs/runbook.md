# Runbook

## Roll a new image
1. Build and push `app` to your registry with a new immutable tag.
2. Change `app_image` in `terraform/envs/dev` and `terraform apply`. `user_data_replace_on_change` replaces the host; a load balancer in front (see `3-Tier-Web-Application-Architecture`) makes that zero-downtime with two hosts.

## Get a shell
`aws ssm start-session --target <instance-id>`; there is no SSH port and no key pair. Session start/stop is logged in CloudTrail.

## Container will not start
`sudo systemctl status app` then `sudo journalctl -u app -n 100`. `docker ps -a` shows the exit code; read-only root filesystems commonly fail when an app writes to `/tmp`, so mount a tmpfs if needed.

## Cannot reach the internet from the host
Check the private route table has `0.0.0.0/0` -> NAT, the NAT sits in a public subnet whose route table has the IGW, and the SG egress allows 443. VPC flow logs in `/vpc/<name>/flow-logs` show `REJECT` records.

## Destroying
The state bucket has `prevent_destroy`. Destroy the env first, then remove that lifecycle rule deliberately if you really mean to remove state.
