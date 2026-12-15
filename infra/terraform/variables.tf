variable "project_id" {
  description = "Google Cloud Project ID"
  type        = string
  nullable    = false
}

variable "region" {
  description = "Google Cloud region"
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Google Cloud availability zone"
  type        = string
  default     = "us-central1-f"
}

variable "environment" {
  description = "Target deployment environment"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment harus dev, staging, atau prod."
  }
}

variable "machine_type" {
  description = "Compute Engine machine type"
  type        = string
  default     = "e2-medium"
}

variable "boot_disk_size_gb" {
  description = "Boot disk capacity in GB"
  type        = number
  default     = 20
}

variable "postgres_disk_size_gb" {
  description = "Persistent disk capacity for PostgreSQL"
  type        = number
  default     = 10
}

variable "subnet_cidr" {
  description = "Private subnet CIDR"
  type        = string
  default     = "10.20.0.0/24"
}

variable "admin_cidr" {
  description = "Administrator IPv4 address for SSH access"
  type        = string
  nullable    = false

  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32")
    error_message = "Gunakan alamat IPv4 administrator dengan akhiran /32."
  }
}

variable "ssh_user" {
  description = "Initial SSH username"
  type        = string
  default     = "ubuntu"
}

variable "ssh_public_key_path" {
  description = "Path to SSH public key"
  type        = string
  default     = "~/.ssh/mk40_iac_key.pub"
}