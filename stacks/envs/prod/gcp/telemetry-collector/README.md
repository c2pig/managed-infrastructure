# telemetry-collector (J09 phase 3)

Cloud Scheduler calls the collector's `/collect` every 15 minutes. The collector pulls Cloudflare Access, Okta and Entra sign-in logs, the BigQuery billing views and a ServiceNow count, queues them on Pub/Sub, and a push subscription calls `/process`, which exports OTLP logs to Grafana. Failed messages go to `collector-events-dlq`.

Code: `c2pig/0trust.dev` `services/collector`.

## Before the first apply
These secrets must exist with a version in Secret Manager: `okta-api-token`, `cloudflare-api-token`, `cloudflare-account-id`, `entra-signin-reader-secret`, `servicenow-reader-credentials`, `grafana-otlp-auth-header`, `telemetry-pseudonym-salt`. Create new ones with `gcloud secrets create` and add the value from stdin, never on a command line. Required variables: `entra_tenant_id`, `entra_client_id` (neither is a secret).

## Deploy an image
Terraform ignores the image after creation. Build and deploy with:

    gcloud builds submit --tag us-central1-docker.pkg.dev/<project>/zerotrust-labs/collector:<tag> --project <project> .   # from a 0trust.dev checkout, with a cloudbuild config that uses services/collector/Dockerfile
    gcloud run services update zerotrust-collector --region us-central1 --image <that image>

## Rollback
`terraform destroy` removes everything here. Pausing only the Scheduler job (`gcloud scheduler jobs pause collector-collect`) stops collection and leaves the rest.
