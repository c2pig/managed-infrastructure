import {
  for_each = var.zones
  to       = cloudflare_zone.this[each.key]
  id       = each.value.zone_id
}

import {
  for_each = local.zone_setting_pairs
  to       = cloudflare_zone_setting.baseline[each.key]
  id       = "${var.zones[each.value.zone_name].zone_id}/${each.value.setting_id}"
}
