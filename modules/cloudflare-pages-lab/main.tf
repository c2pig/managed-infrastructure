locals {
  fqdn = "${var.subdomain_prefix}.${var.domain_name}"

  plain_bindings = {
    for k, v in merge({ ENVIRONMENT = "production" }, var.plain_env_vars) :
    k => {
      type  = "plain_text"
      value = v
    } if v != ""
  }

  secret_bindings = {
    for k, v in var.secret_env_vars :
    k => {
      type  = "secret_text"
      value = v
    } if v != ""
  }

  production_kv_namespaces = var.state_kv_namespace_id != "" ? {
    STATE_KV = {
      namespace_id = var.state_kv_namespace_id
    }
  } : null

  preview_kv_namespaces = var.preview_state_kv_namespace_id != "" ? {
    STATE_KV = {
      namespace_id = var.preview_state_kv_namespace_id
    }
  } : null
}

resource "cloudflare_pages_project" "lab" {
  account_id        = var.cloudflare_account_id
  name              = var.pages_project_name
  production_branch = "main"

  build_config = {
    build_command   = "npm run build"
    destination_dir = "dist"
  }

  deployment_configs = {
    production = {
      kv_namespaces = local.production_kv_namespaces
      env_vars      = merge(local.plain_bindings, local.secret_bindings)
    }
    preview = {
      kv_namespaces = local.preview_kv_namespaces
      env_vars = {
        ENVIRONMENT = {
          type  = "plain_text"
          value = "preview"
        }
      }
    }
  }
}

resource "cloudflare_pages_domain" "lab" {
  count = var.enable_custom_domain ? 1 : 0

  account_id   = var.cloudflare_account_id
  project_name = cloudflare_pages_project.lab.name
  name         = local.fqdn

  lifecycle {
    precondition {
      condition     = var.subdomain_prefix != "" && var.cloudflare_zone_id != ""
      error_message = "subdomain_prefix and cloudflare_zone_id must be non-empty when enable_custom_domain is true."
    }
  }
}

resource "cloudflare_dns_record" "lab" {
  count = var.enable_custom_domain ? 1 : 0

  zone_id = var.cloudflare_zone_id
  name    = var.subdomain_prefix
  type    = "CNAME"
  content = "${cloudflare_pages_project.lab.name}.pages.dev"
  proxied = true
  ttl     = 1
  comment = "Model 1 lab origin (${var.pages_project_name})"
}
