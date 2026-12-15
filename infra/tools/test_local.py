import io
import json
import runpy
import sys
from pathlib import Path
from unittest.mock import patch, MagicMock

here = Path(__file__).resolve().parent
ip = "192.0.2.10"
host = {"ansible_host": ip, "ansible_user": "ubuntu",
        "ansible_ssh_private_key_file": "/example/key"}
inv = {"target_servers": {"hosts": ["ope"]},
       "_meta": {"hostvars": {"ope": host}}}
ready = {"status": "READY", "dependencies": {
    "database": {"status": "UP"}, "redis": {"status": "UP"}}}

def check(name, ok, expected=ip, status=200):
    response = MagicMock(status=status)
    response.read.return_value = json.dumps(ready).encode()
    with (patch.object(sys, "argv", [name, expected]),
          patch.object(sys, "stdin", io.StringIO(json.dumps(inv))),
          patch("time.sleep"),
          patch("http.client.HTTPConnection") as http):
        http.return_value.getresponse.return_value = response
        try:
            runpy.run_path(str(here / name))
        except SystemExit as error:
            if ok or not error.code:
                raise AssertionError(name)
        else:
            if not ok:
                raise AssertionError(name)
                
check("check_inventory.py", True)
check("check_inventory.py", False, "192.0.2.99")
check("check_ready.py", True)
check("check_ready.py", False, status=503)
ready["dependencies"]["redis"]["status"] = "DOWN"
check("check_ready.py", False)
print("5 skenario lokal lulus")