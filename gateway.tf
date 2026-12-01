# Regional external Gateway: TLS terminates in the cluster's region instead of
# Google's global edge.

resource "google_compute_subnetwork" "proxy_only" {
  count         = var.regional_gateway ? 1 : 0
  name          = "${var.name}-proxy-only"
  ip_cidr_range = var.proxy_only_subnetwork_cidr
  region        = data.google_client_config.current.region
  network       = google_compute_network.this.id
  purpose       = "REGIONAL_MANAGED_PROXY"
  role          = "ACTIVE"
}

resource "google_compute_address" "gateway" {
  count  = var.regional_gateway ? 1 : 0
  name   = "${var.name}-gateway-ip"
  region = data.google_client_config.current.region
}

resource "google_compute_firewall" "gateway" {
  count   = var.regional_gateway ? 1 : 0
  name    = "${var.name}-gateway"
  network = google_compute_network.this.name

  allow {
    protocol = "tcp"
    ports    = ["3000"]
  }

  # Proxy-only subnet and Google health check ranges
  source_ranges = [var.proxy_only_subnetwork_cidr, "35.191.0.0/16", "130.211.0.0/22"]
}

resource "google_certificate_manager_dns_authorization" "this" {
  count    = var.regional_gateway ? 1 : 0
  name     = var.name
  location = data.google_client_config.current.region
  domain   = var.domain
  type     = "PER_PROJECT_RECORD"
}

resource "google_certificate_manager_certificate" "this" {
  count    = var.regional_gateway ? 1 : 0
  name     = var.name
  location = data.google_client_config.current.region

  managed {
    domains            = [var.domain]
    dns_authorizations = [google_certificate_manager_dns_authorization.this[0].id]
  }
}

locals {
  # Rendered through the chart's extraManifests so the Gateway API CRDs are
  # only needed at apply time.
  gateway_values = !var.regional_gateway ? "" : yamlencode({
    langfuse = { ingress = { enabled = false } }
    extraManifests = [
      {
        apiVersion = "gateway.networking.k8s.io/v1"
        kind       = "Gateway"
        metadata   = { name = "langfuse" }
        spec = {
          gatewayClassName = "gke-l7-regional-external-managed"
          addresses        = [{ type = "NamedAddress", value = google_compute_address.gateway[0].name }]
          listeners = [
            {
              name     = "https"
              protocol = "HTTPS"
              port     = 443
              hostname = var.domain
              tls = {
                mode    = "Terminate"
                options = { "networking.gke.io/cert-manager-certs" = google_certificate_manager_certificate.this[0].name }
              }
            },
            {
              name     = "http"
              protocol = "HTTP"
              port     = 80
              hostname = var.domain
            },
          ]
        }
      },
      {
        apiVersion = "gateway.networking.k8s.io/v1"
        kind       = "HTTPRoute"
        metadata   = { name = "langfuse" }
        spec = {
          parentRefs = [{ name = "langfuse", sectionName = "https" }]
          hostnames  = [var.domain]
          rules      = [{ backendRefs = [{ name = "langfuse-web", port = 3000 }] }]
        }
      },
      {
        apiVersion = "gateway.networking.k8s.io/v1"
        kind       = "HTTPRoute"
        metadata   = { name = "langfuse-https-redirect" }
        spec = {
          parentRefs = [{ name = "langfuse", sectionName = "http" }]
          hostnames  = [var.domain]
          rules = [{
            filters = [{
              type            = "RequestRedirect"
              requestRedirect = { scheme = "https", statusCode = 301 }
            }]
          }]
        }
      },
      {
        # The default health check probes "/", which redirects to sign-in.
        apiVersion = "networking.gke.io/v1"
        kind       = "HealthCheckPolicy"
        metadata   = { name = "langfuse-web" }
        spec = {
          default = {
            config = {
              type            = "HTTP"
              httpHealthCheck = { requestPath = "/api/public/health" }
            }
          }
          targetRef = { group = "", kind = "Service", name = "langfuse-web" }
        }
      },
    ]
  })
}
