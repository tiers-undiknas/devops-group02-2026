# ==========================================
# DEVOPS GROUP 02 - TERRAFORM OUTPUTS
# ==========================================

locals {
  vm_public_ip = google_compute_instance.app.network_interface[0].access_config[0].nat_ip

  ssh_private_key_path = trimsuffix(
    pathexpand(var.ssh_public_key_path),
    ".pub"
  )
}

# ==========================================
# Compute Engine Outputs
# ==========================================

output "vm_name" {
  description = "Compute Engine instance name"
  value       = google_compute_instance.app.name
}

output "vm_public_ip" {
  description = "Public IP address of the VM"
  value       = local.vm_public_ip
}

output "vm_private_ip" {
  description = "Private IP address of the VM"
  value       = google_compute_instance.app.network_interface[0].network_ip
}

# ==========================================
# PostgreSQL Storage Output
# ==========================================

output "postgres_disk_name" {
  description = "PostgreSQL persistent disk name"
  value       = google_compute_disk.postgres.name
}

# ==========================================
# Automatic Ansible Inventory
# ==========================================

resource "local_file" "ansible_inventory" {
  filename        = "${path.module}/../ansible/inventory.ini"
  file_permission = "0600"

  content = templatefile(
    "${path.module}/../ansible/inventory.ini.tftpl",
    {
      vm_public_ip         = local.vm_public_ip
      ssh_user             = var.ssh_user
      ssh_private_key_path = local.ssh_private_key_path
    }
  )
}

output "ansible_inventory_path" {
  description = "Generated Ansible inventory location"
  value       = abspath(local_file.ansible_inventory.filename)
}