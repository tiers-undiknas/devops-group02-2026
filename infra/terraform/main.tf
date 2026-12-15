# ==========================================
# DEVOPS GROUP 02 - ORDER PROCESSING ENGINE
# Google Cloud Infrastructure
# ==========================================

locals {
  prefix         = "group02-ope-${var.environment}"
  vm_tag         = "${local.prefix}-server"
  ssh_public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))

  common_labels = {
    environment = var.environment
    project     = "order-processing-engine"
    group       = "group02"
    managed_by  = "terraform"
  }
}

# ==========================================
# VPC Network
# ==========================================

resource "google_compute_network" "app" {
  name                    = "${local.prefix}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

# ==========================================
# Private Subnet
# ==========================================

resource "google_compute_subnetwork" "app" {
  name          = "${local.prefix}-subnet"
  ip_cidr_range = var.subnet_cidr
  region        = var.region
  network       = google_compute_network.app.id
}

# ==========================================
# PostgreSQL Persistent Disk
# ==========================================

resource "google_compute_disk" "postgres" {
  name   = "${local.prefix}-postgres-data"
  type   = "pd-balanced"
  zone   = var.zone
  size   = var.postgres_disk_size_gb
  labels = local.common_labels

  lifecycle {
    prevent_destroy = true
  }
}

# ==========================================
# Compute Engine Instance
# ==========================================

resource "google_compute_instance" "app" {
  name         = "${local.prefix}-vm"
  machine_type = var.machine_type
  zone         = var.zone

  tags   = [local.vm_tag]
  labels = local.common_labels

  allow_stopping_for_update = true

  # Operating System Disk
  boot_disk {
    auto_delete = true

    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
      size  = var.boot_disk_size_gb
      type  = "pd-balanced"
    }
  }

  # PostgreSQL Data Disk
  attached_disk {
    source      = google_compute_disk.postgres.self_link
    device_name = "postgres-data"
    mode        = "READ_WRITE"
  }

  # Network Configuration
  network_interface {
    subnetwork = google_compute_subnetwork.app.id

    access_config {
      # Ephemeral Public IP
    }
  }

  # SSH Authentication
  metadata = {
    ssh-keys               = "${var.ssh_user}:${local.ssh_public_key}"
    block-project-ssh-keys = "TRUE"
  }
}