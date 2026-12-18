# State backends

`envs/dev` uses `backend "s3" {}` with partial config in `backend.hcl`, so no account-specific values live in the repo.

Locking options:

```hcl
# classic: DynamoDB
dynamodb_table = "terraform-locks"

# Terraform >= 1.10: native S3 lock file, no DynamoDB table needed
use_lockfile = true
```

The bootstrap stack still creates the table so older Terraform versions on CI runners keep working.
