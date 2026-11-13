# AWS — Production

Split into **separate state stacks** as you import (recommended):

| Stack (subdir to add) | Scope |
|----------------------|--------|
| `networking/` | VPC, subnets, NAT, TGW attachments |
| `iam/` | Roles, policies (import carefully) |
| `data/` | S3, RDS, DynamoDB, etc. |
| `compute/` | EC2, ECS, EKS, Lambda |

**Scaffold:** subdirectories are documented here only; create `networking/`, etc. when you start each import wave.

**Account ID:** _TBD_
