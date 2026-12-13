# telemetry-collector (J09 phase 3)

Cloud Scheduler calls the collector's `/collect` every 15 minutes. The collector pulls Cloudflare Access, Okta and Entra sign-in logs, the BigQuery billing views and a ServiceNow count, queues them on Pub/Sub, and a push subscription calls `/process`, which exports OTLP logs to Grafana. Failed messages go to `collector-events-dlq`.

Code: `c2pig/managed-infrastructure` `services/collector` (deployed automatically on `main` via `.github/workflows/deploy-collector.yml`).

## Before the first apply
These secrets must exist with a version in Secret Manager: `okta-api-token`, `cloudflare-api-token`, `servicenow-reader-credentials`, `grafana-otlp-auth-header`, `telemetry-pseudonym-salt`. Create new ones with `gcloud secrets create` and add the value from stdin, never on a command line. Required variables: `entra_tenant_id`, `entra_client_id`, `cloudflare_account_id` (none is a secret).

## Deploy an image
Terraform ignores the image after creation. Pushes to `main` touching `services/collector/**` deploy automatically via `.github/workflows/deploy-collector.yml` (or run `workflow_dispatch` on `deploy-collector.yml`).

## Rollback
`terraform destroy` removes everything here. Pausing only the Scheduler job (`gcloud scheduler jobs pause collector-collect`) stops collection and leaves the rest.

The collector has no stored Entra secret: it runs with `ENTRA_ASSERTION=on` and signs in to Entra with its Google ID token only.
