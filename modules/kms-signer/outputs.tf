output "key_ring_id" {
  value       = google_kms_key_ring.this.id
  description = "Full resource ID of the Cloud KMS key ring."
}

output "key_ids" {
  value       = { for k, v in google_kms_crypto_key.this : k => v.id }
  description = "Map of logical key ID => Cloud KMS crypto key resource ID."
}

output "key_version_ids" {
  value       = { for k, v in google_kms_crypto_key.this : k => "${v.id}/cryptoKeyVersions/1" }
  description = "Map of logical key ID => version 1 resource ID for signing/verifying."
}
