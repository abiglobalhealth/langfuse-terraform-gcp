output "cluster_name" {
  description = "GKE Cluster Name to use for a Kubernetes terraform provider"
  value       = google_container_cluster.this.name
}

output "cluster_host" {
  description = "GKE Cluster host to use for a Kubernetes terraform provider"
  value       = "https://${google_container_cluster.this.endpoint}"
}

output "cluster_ca_certificate" {
  description = "GKE Cluster CA certificate to use for a Kubernetes terraform provider"
  value       = base64decode(google_container_cluster.this.master_auth[0].cluster_ca_certificate)
  sensitive   = true
}

output "cluster_token" {
  description = "GKE Cluster Token to use for a Kubernetes terraform provider"
  value       = data.google_client_config.current.access_token
  sensitive   = true
}

output "ingress_ip" {
  description = "The static IP address of the Ingress or the regional Gateway"
  value       = var.regional_gateway ? google_compute_address.gateway[0].address : (var.provision_static_ip ? google_compute_global_address.ingress[0].address : null)
}

output "certificate_dns_authorization" {
  description = "DNS record that authorizes the regional Gateway certificate"
  value       = var.regional_gateway ? google_certificate_manager_dns_authorization.this[0].dns_resource_record[0] : null
}
