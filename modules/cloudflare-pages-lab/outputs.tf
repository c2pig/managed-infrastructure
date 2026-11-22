output "pages_project_name" {
  description = "Cloudflare Pages project name for wrangler-action deployment."
  value       = cloudflare_pages_project.lab.name
}

output "pages_subdomain" {
  description = "Default Cloudflare Pages subdomain."
  value       = "${cloudflare_pages_project.lab.name}.pages.dev"
}

output "lab_url" {
  description = "Production custom domain URL when enable_custom_domain is true, otherwise the default Pages subdomain URL."
  value       = var.enable_custom_domain ? "https://${cloudflare_pages_domain.lab[0].name}" : "https://${cloudflare_pages_project.lab.name}.pages.dev"
}
