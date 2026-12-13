output "service_url" {
  value = google_cloud_run_v2_service.collector.uri
}

output "collector_service_account" {
  value = google_service_account.collector.email
}

output "topic" {
  value = google_pubsub_topic.events.id
}

output "okta_collector_kms_key_version" {
  value = module.kms.key_version_ids["okta_collector_jwt"]
}

output "okta_collector_public_key_pem" {
  value = data.google_kms_crypto_key_version.okta_collector_jwt.public_key[0].pem
}
