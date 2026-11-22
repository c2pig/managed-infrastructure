output "pages_project_name" {
  description = "Cloudflare Pages project name for wrangler-action deployment."
  value       = cloudflare_pages_project.lab.name
}

output "pages_subdomain" {
  description = "Default Cloudflare Pages subdomain."
  value       = "${cloudflare_pages_project.lab.name}.pages.dev"
}

output "lab_url" {
  description = "Production Model 1 custom domain URL."
  value       = "https://${cloudflare_pages_domain.lab.name}"
}
