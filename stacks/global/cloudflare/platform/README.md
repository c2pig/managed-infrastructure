# Cloudflare platform

Zones, shared Workers KV (`0trust-dev-state-kv`), and the security baseline for the Cloudflare account. Design: [design/cloudflare.md](../../../../design/cloudflare.md).

## Owns

- `cloudflare_zone` for `c2pig.dev` and `0trust.dev` (imported)
- Zone settings: `ssl=strict`, `min_tls_version=1.2`, `always_use_https=on`
- Shared `cloudflare_workers_kv_namespace.state_kv` (`0trust-dev-state-kv`)

## Does not own

DNS records, Access applications, identity providers, Workers. Those stay in application repositories (`0trust.dev`, `0trust-lab-*`, `iam-demo`).

## Auth

```bash
export CLOUDFLARE_API_TOKEN=...   # Zone read/edit + Zone Settings edit + Workers KV edit
cp terraform.tfvars.example terraform.tfvars
```

`terraform.tfvars` is gitignored — never commit tokens or live account/zone IDs.

## State Backend

Remote state is stored in GCS (`bucket = "0trust-dev-tfstate"`, `prefix = "platform/cloudflare"`). See [`docs/state-backends.md`](../../../../docs/state-backends.md) for migration steps from local state.

## Commands

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

## Historical One-Time Import Reference

The initial adoption of existing zones and baseline settings used one-time `import` blocks (now removed after initial import into state). If re-importing into a fresh state, use `terraform import` with your live IDs:

| Address | Import ID format |
|---------|------------------|
| `cloudflare_zone.this["c2pig.dev"]` | `<C2PIG_DEV_ZONE_ID>` |
| `cloudflare_zone.this["0trust.dev"]` | `<0TRUST_DEV_ZONE_ID>` |
| `cloudflare_zone_setting.baseline["<zone>/ssl"]` | `<zone_id>/ssl` |
| `cloudflare_zone_setting.baseline["<zone>/min_tls_version"]` | `<zone_id>/min_tls_version` |
| `cloudflare_zone_setting.baseline["<zone>/always_use_https"]` | `<zone_id>/always_use_https` |

## Outputs for Downstream Repos

Use `zone_ids["0trust.dev"]`, `zone_ids["c2pig.dev"]`, `account_id`, and `state_kv_namespace_id`.
