# Cloudflare — Zero Trust Access (Platform Foundation)

Manages the account-wide Cloudflare Zero Trust organization (`cloudflare_zero_trust_organization`) in GCS remote state (`bucket = "0trust-dev-tfstate"`, `prefix = "platform/cloudflare-access"`).

Application-specific Access applications, policies, tunnels, and identity providers remain in their respective application/lab repositories (for example `0trust-lab-sase-tunnel` and `iam-demo`).

## Usage

```bash
terraform init
terraform plan -var="account_id=<CLOUDFLARE_ACCOUNT_ID>"
```

See [design/cloudflare.md](../../../../design/cloudflare.md) and [docs/state-backends.md](../../../../docs/state-backends.md).
