#!/usr/bin/env bash
set -euo pipefail
umask 077
base=$(cd "$(dirname "$0")" && pwd -P)
tf_dir=$(cd "${OPE_TF_DIR:-$base/terraform}" && pwd -P)
mode=${1:-plan}
case "$mode" in
  plan|deploy|configure|verify) ;;
  *) echo "Pilih plan, deploy, configure atau verify." >&2; exit 2 ;;
esac
if [[ ! -s "$tf_dir/terraform.tfstate" ||
      ! -s "$tf_dir/terraform.tfvars" ]]; then
  echo "Gunakan direktori Terraform asli beserta state dan tfvars." >&2
  exit 2
fi
tf() {
  terraform -chdir="$tf_dir" "$@"
}
tf init -input=false -lockfile=readonly
tf validate
tf state show google_compute_instance.app >/dev/null
if [[ "$mode" == plan ]]; then
  tf plan -input=false
  exit 0
fi
if [[ "$mode" == deploy ]]; then
  tf apply
else
  tf plan -input=false -detailed-exitcode || {
    echo "Plan berubah atau gagal. Tinjau sebelum Ansible." >&2
    exit 1
  }
fi
cd "$base/ansible"
inv=$(tf output -raw ansible_inventory_path)
ip=$(tf output -raw vm_public_ip)
[[ -s "$inv" ]] || { echo "Inventaris tidak ada." >&2; exit 1; }
ansible-inventory -i "$inv" --list |
  python3 "$base/tools/check_inventory.py" "$ip"
ssh-keygen -F "$ip" >/dev/null || {
  echo "Cocokkan sidik jari host lewat GCP dan SSH dahulu." >&2
  exit 1
}
ansible -i "$inv" target_servers -m ansible.builtin.ping
if [[ "$mode" != verify ]]; then
  ansible-playbook -i "$inv" site.yml --ask-vault-pass
fi
ansible-playbook -i "$inv" verify.yml
python3 "$base/tools/check_ready.py" "$ip"