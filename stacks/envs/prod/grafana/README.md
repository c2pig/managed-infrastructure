# prod/grafana

Folders and dashboards as Terraform (grafana provider). Generated JSON comes from `grafana/` (repo root):

    node grafana/emit-json.mjs stacks/envs/prod/grafana/generated
    cd stacks/envs/prod/grafana && terraform init && terraform plan

Env: `TF_VAR_grafana_url`, `TF_VAR_grafana_token` (Secret Manager `grafana-sa-token`). State: `platform/grafana`.

## Adoption (one time, before the first apply)
Existing objects were created by the provisioner. Import them so the plan is a no-op:

    terraform import 'grafana_folder.this["roles"]' 0trust-roles        # likewise workbenches, private
    terraform import 'grafana_dashboard.this["roles/0trust-role-executive.json"]' 0trust-role-executive  # one per dashboard

The workflow `grafana.yml` runs this as a nightly plan (drift). Apply stays manual until the plan reads zero changes.

## Alert rules
Still applied by the phase 1 provisioner (`grafana/provision-role-dashboards.mjs`). Moving them to `grafana_rule_group` is a follow-up.
