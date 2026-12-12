# Dashboards and alert rules come from ../../../../grafana/*.mjs via `node grafana/emit-json.mjs ./generated`.
# Adopt existing objects first (see README); a plan must show zero changes before the first apply.
locals {
  folders = {
    roles       = { uid = "0trust-roles", title = "0trust roles" }
    workbenches = { uid = "0trust-workbenches", title = "0trust workbenches" }
    private     = { uid = "0trust-private", title = "0trust private (admin only)" }
  }
  dashboard_files = fileset("${path.module}/generated/dashboards", "*/*.json")
  alert_files     = fileset("${path.module}/generated/alert-rules", "*.json")
}

resource "grafana_folder" "this" {
  for_each = local.folders
  uid      = each.value.uid
  title    = each.value.title
}

# Private folder: empty permission set removes default Viewer/Editor access (admins only).
resource "grafana_folder_permission" "private" {
  folder_uid  = grafana_folder.this["private"].uid
  permissions = []
}

resource "grafana_dashboard" "this" {
  for_each    = local.dashboard_files
  folder      = grafana_folder.this[split("/", each.value)[0]].uid
  config_json = file("${path.module}/generated/dashboards/${each.value}")
  overwrite   = true
}

# Alert rules are kept on the provisioning API (phase 1 script) until a rule-by-rule import is verified:
# the generator emits the provisioning-API shape, not grafana_rule_group. See README "Alert rules".
