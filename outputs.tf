output "phpmyadmin_url" {
  value = var.enable ? "https://${var.subdomain}.${var.cloudflare_domain}" : ""
}
