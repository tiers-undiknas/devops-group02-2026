import http.client
import ipaddress
import json
import sys
import time

ip = str(ipaddress.IPv4Address(sys.argv[1]))
for attempt in range(1, 7):
    conn = http.client.HTTPConnection(ip, 80, timeout=5)
    try:
        conn.request("GET", "/healthz/ready")
        res = conn.getresponse()
        data = json.loads(res.read(65536))
        deps = data["dependencies"]
        if (res.status == 200 and data["status"] == "READY"
                and deps["database"]["status"] == "UP"
                and deps["redis"]["status"] == "UP"):
            print("HTTP 200 | READY | database UP | redis UP")
            break
    except (OSError, http.client.HTTPException, ValueError,
            KeyError, TypeError):
        pass
    finally:
        conn.close()
    print(f"Percobaan {attempt}/6 belum siap")
    if attempt < 6:
        time.sleep(5)
else:
    sys.exit("Gagal memverifikasi readiness publik.")