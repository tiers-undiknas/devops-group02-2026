# ==========================================
# DEVOPS GROUP 02 - NETWORK SECURITY
# Default-Deny Firewall Policy
# ==========================================

# ==========================================
# SSH Access - Administrator Only
# ==========================================

resource "google_compute_firewall" "ssh" {
  name      = "${local.prefix}-allow-ssh"
  network   = google_compute_network.app.self_link
  direction = "INGRESS"
  priority  = 1000

  description = "Allow SSH access from administrator IP only"

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = [var.admin_cidr]
  target_tags   = [local.vm_tag]
}

# ==========================================
# Public Web Access - HTTP and HTTPS
# ==========================================

resource "google_compute_firewall" "web" {
  name      = "${local.prefix}-allow-web"
  network   = google_compute_network.app.self_link
  direction = "INGRESS"
  priority  = 1000

  description = "Allow public HTTP and HTTPS traffic"

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = [local.vm_tag]
}

# ==========================================
# Internal Services Protection
# ==========================================

# Google Cloud implied deny ingress policy
# protects all ports without explicit allow rules.
#
# TCP 3000 - Backend REST API
# TCP 5432 - PostgreSQL
# TCP 6379 - Redis
#
# These services communicate through the
# internal Docker network.