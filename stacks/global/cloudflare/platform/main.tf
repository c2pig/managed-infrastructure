resource "cloudflare_zone" "this" {
  for_each = var.zones

  account = {
    id = var.account_id
  }
  name = each.key
  type = "full"

  lifecycle {
    prevent_destroy = true
  }
}

locals {
  zone_setting_pairs = {
    for pair in setproduct(keys(var.zones), keys(var.zone_settings)) :
    "${pair[0]}/${pair[1]}" => {
      zone_name  = pair[0]
      setting_id = pair[1]
      value      = var.zone_settings[pair[1]]
    }
  }
}

resource "cloudflare_zone_setting" "baseline" {
  for_each = local.zone_setting_pairs

  zone_id    = cloudflare_zone.this[each.value.zone_name].id
  setting_id = each.value.setting_id
  value      = each.value.value
}

resource "cloudflare_workers_kv_namespace" "state" {
  account_id = var.account_id
  title      = var.state_kv_title

  lifecycle {
    prevent_destroy = true
  }
}
