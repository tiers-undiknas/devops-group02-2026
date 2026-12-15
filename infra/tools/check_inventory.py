import ipaddress
import json
import sys

expected = ipaddress.IPv4Address(sys.argv[1])
data = json.load(sys.stdin)
targets = data["target_servers"]["hosts"]
hosts = data["_meta"]["hostvars"]

if targets != ["ope"] or set(hosts) != {"ope"}:
    sys.exit("Inventaris harus berisi tepat satu host ope.")

target = hosts["ope"]
if ipaddress.IPv4Address(target["ansible_host"]) != expected:
    sys.exit("IP inventaris berbeda dari keluaran Terraform.")
if target.get("ansible_user") != "ubuntu":
    sys.exit("Periksa akun awal pada inventaris.")
if not target.get("ansible_ssh_private_key_file"):
    sys.exit("Lokasi kunci SSH belum tersedia.")
    
print("OK - satu host ope, IP sesuai, pengguna ubuntu")