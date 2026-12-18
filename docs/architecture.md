# Architecture

![Architecture](architecture.svg)

- State lives in S3 with DynamoDB locking; `bootstrap/` creates both once.
- The VPC has three subnet tiers per AZ. Only the public tier routes to the internet gateway; the private tier egresses through NAT; the data tier has no default route.
- The container host has no public IP and no SSH. Operators use SSM Session Manager.
- The container runs non-root with a read-only filesystem and no Linux capabilities.
