# Cloudflare platform

Zones and the security baseline for the Cloudflare account. Design: [design/cloudflare.md](../../../../design/cloudflare.md).

## Owns

- `cloudflare_zone` for `c2pig.dev` and `0trust.dev` (imported)
- Zone settings: `ssl=full`, `min_tls_version=1.2`, `always_use_https=on`

## Does not own

DNS records, Access applications, identity providers, Workers. Those stay in the application repo (iam-demo).

## Auth

```bash
export CLOUDFLARE_API_TOKEN=...   # Zone read/edit + Zone Settings edit
cp terraform.tfvars.example terraform.tfvars
```

`terraform.tfvars` is gitignored via `*.auto.tfvars` only. This directory’s `terraform.tfvars` is also local — do not commit tokens. The example file has no secrets.

## Commands

```bash
terraform init
terraform validate
terraform plan    # imports both zones and six settings; expect TLS/HTTPS updates
terraform apply   # changes edge TLS for every hostname on both zones
```

State is local (`terraform.tfstate`, gitignored).

## Expected first plan

Imports (no recreate) for:

| Address | Import ID |
|---------|-----------|
| `cloudflare_zone.this["c2pig.dev"]` | `25d17474fc353975980861e5feaede6a` |
| `cloudflare_zone.this["0trust.dev"]` | `887eb432b70c1fe1324f0b03aba1f23c` |
| `cloudflare_zone_setting.baseline["<zone>/ssl"]` | `<zone_id>/ssl` |
| `.../min_tls_version` | `<zone_id>/min_tls_version` |
| `.../always_use_https` | `<zone_id>/always_use_https` |

In-place updates: `min_tls_version` `1.0` → `1.2`, `always_use_https` `off` → `on`. `ssl` stays `full`.

## Outputs for iam-demo

Use `zone_ids["c2pig.dev"]` as `cloudflare_zone_id` and `c2pig.dev` as `cloudflare_zone_name` until iam-demo reads remote state.
