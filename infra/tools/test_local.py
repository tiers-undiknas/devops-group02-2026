import io
import json
import runpy
import sys
from pathlib import Path
from unittest.mock import MagicMock, patch

here = Path(__file__).resolve().parent
ip = "192.0.2.10"
host = {"ansible_host": ip, "ansible_user": "ubuntu",
        "ansible_ssh_private_key_file": "/example/key"}
inv = {"target_servers": {"hosts": ["ope"]}, "_meta": {"hostvars": {"ope": host}}}
ready = {"status": "READY", "dependencies": {
    "database": {"status": "UP"}, "redis": {"status": "UP"}}}


def check(name, ok, expected=ip, status=200, payload=None):
    response = MagicMock(status=status, code=status)
    response.__enter__.return_value = response
    response.read.return_value = json.dumps(ready).encode() if payload is None else payload
    if status == 302:
        response.info.return_value = {"location": f"http://{ip}/elsewhere"}
    with (patch.object(sys, "argv", [name, expected]),
          patch.object(sys, "stdin", io.StringIO(json.dumps(inv))),
          patch("time.sleep"),
          patch("http.client.HTTPConnection") as http):
        http.return_value.getresponse.return_value = response
        try:
            runpy.run_path(str(here / name))
        except SystemExit as error:
            if ok or not error.code:
                raise AssertionError(name) from error
        else:
            if not ok:
                raise AssertionError(name)
        if name == "check_ready.py":
            calls = http.return_value.request.call_args_list
            assert len(calls) == (1 if ok else 6)
            assert all(call.args[1].endswith("/healthz/ready") for call in calls)


check("check_inventory.py", True)
check("check_inventory.py", False, "192.0.2.99")
check("check_ready.py", True)
check("check_ready.py", False, status=503)
check("check_ready.py", False, status=302)
check("check_ready.py", False, payload=b"invalid JSON")
ready["dependencies"]["redis"]["status"] = "DOWN"
check("check_ready.py", False)
ready["dependencies"]["redis"]["status"] = "UP"
ready["dependencies"]["database"]["status"] = "DOWN"
check("check_ready.py", False)
print("8 skenario lokal lulus")
