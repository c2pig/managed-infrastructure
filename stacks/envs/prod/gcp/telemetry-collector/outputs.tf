output "service_url" {
  value = google_cloud_run_v2_service.collector.uri
}

output "collector_service_account" {
  value = google_service_account.collector.email
}

output "topic" {
  value = google_pubsub_topic.events.id
}
