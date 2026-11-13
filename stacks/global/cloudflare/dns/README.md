# Cloudflare — DNS records

Application DNS is **not** managed in this repository.

Zone objects and the TLS/HTTPS baseline live in [../platform](../platform). Hostname records (for example `pam.c2pig.dev` and `payments.c2pig.dev`) are owned by the application repo **iam-demo**, module `cloudflare-dns-vercel`.

See [design/cloudflare.md](../../../../design/cloudflare.md).
