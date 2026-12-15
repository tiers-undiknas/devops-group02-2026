import http.client
import ipaddress
import json
import sys
import time
import urllib.request


class NoRedirects(urllib.request.HTTPErrorProcessor):
    """Nilai respons pertama dari host OPE tanpa mengikuti pengalihan."""

    def http_response(self, request, response):
        return response


ip = str(ipaddress.IPv4Address(sys.argv[1]))
url = f"http://{ip}/healthz/ready"
# Gunakan pengaturan proksi sistem dan pengecualian NO_PROXY bila tersedia.
opener = urllib.request.build_opener(NoRedirects)
for attempt in range(1, 7):
    try:
        with opener.open(url, timeout=10) as res:
            if res.status == 200:
                data = json.loads(res.read(65536))
                deps = data["dependencies"]
                if (data["status"] == "READY"
                        and deps["database"]["status"] == "UP"
                        and deps["redis"]["status"] == "UP"):
                    print("HTTP 200 | READY | database UP | redis UP")
                    break
    except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError):
        pass
    print(f"Percobaan {attempt}/6 belum siap")
    if attempt < 6:
        time.sleep(5)
else:
    sys.exit("Gagal memverifikasi readiness publik.")
