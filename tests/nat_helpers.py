"""Pretend internet for tests/nat.sh: a STUN server, or a router that opens ports (UPnP)."""
import re, socket, struct, subprocess, sys, threading
from http.server import BaseHTTPRequestHandler
from socketserver import TCPServer # HTTPServer looks its own name up first, and hangs

def stun(ip):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.bind((ip, 3478))
    while True:
        q, (a, p) = s.recvfrom(2048)
        if len(q) < 20 or q[:2] != b"\0\1": continue
        x = struct.pack(">H", p ^ 0x2112) + bytes(m ^ n for m, n in zip(socket.inet_aton(a), b"\x21\x12\xa4\x42"))
        s.sendto(b"\1\1\0\x0c" + q[4:20] + b"\0\x20\0\x08\0\1" + x, (a, p))

TYPE = "urn:schemas-upnp-org:service:WANIPConnection:1"
DESC = f"""<?xml version="1.0"?><root xmlns="urn:schemas-upnp-org:device-1-0"><specVersion><major>1</major><minor>0</minor></specVersion>
<device><deviceType>urn:schemas-upnp-org:device:InternetGatewayDevice:1</deviceType><friendlyName>Pretend</friendlyName><UDN>uuid:1</UDN>
<deviceList><device><deviceType>urn:schemas-upnp-org:device:WANDevice:1</deviceType><UDN>uuid:2</UDN>
<serviceList><service><serviceType>urn:schemas-upnp-org:service:WANCommonInterfaceConfig:1</serviceType><serviceId>urn:upnp-org:serviceId:WANCommonIFC1</serviceId><controlURL>/c</controlURL><eventSubURL>/e</eventSubURL><SCPDURL>/s</SCPDURL></service></serviceList>
<deviceList><device><deviceType>urn:schemas-upnp-org:device:WANConnectionDevice:1</deviceType><UDN>uuid:3</UDN>
<serviceList><service><serviceType>{TYPE}</serviceType><serviceId>urn:upnp-org:serviceId:WANIPConn1</serviceId><controlURL>/c</controlURL><eventSubURL>/e</eventSubURL><SCPDURL>/s</SCPDURL></service></serviceList>
</device></deviceList></device></deviceList></device></root>"""

def router(lan, wan):
    class H(BaseHTTPRequestHandler):
        def log_message(self, *a): pass
        def reply(self, body, code=200):
            b = body.encode(); self.send_response(code); self.send_header("Content-Type", "text/xml"); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
        def do_GET(self): self.reply(DESC)
        def do_POST(self):
            body = self.rfile.read(int(self.headers["Content-Length"])).decode()
            act = self.headers["SOAPAction"].strip('"').split("#")[1]
            get = lambda k: (re.search(f"<{k}[^>]*>([^<]*)<", body) or [0, ""])[1]
            out = ""
            if act == "GetExternalIPAddress": out = f"<NewExternalIPAddress>{wan}</NewExternalIPAddress>"
            elif act == "GetStatusInfo": out = "<NewConnectionStatus>Connected</NewConnectionStatus><NewLastConnectionError>x</NewLastConnectionError><NewUptime>1</NewUptime>"
            elif act == "AddPortMapping":
                e, i, c = get("NewExternalPort"), get("NewInternalPort"), get("NewInternalClient")
                subprocess.run(["nft", "add", "rule", "ip", "nat", "pre", "iifname", "wan", "udp", "dport", e, "dnat", "to", f"{c}:{i}"], check=True)
                print("MAPPED", e, "for", get("NewLeaseDuration"), flush=True)
            elif act == "DeletePortMapping":
                subprocess.run(["nft", "flush", "chain", "ip", "nat", "pre"], check=True); print("UNMAPPED", get("NewExternalPort"), flush=True)
            self.reply(f'<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body><u:{act}Response xmlns:u="{TYPE}">{out}</u:{act}Response></s:Body></s:Envelope>')
    threading.Thread(target=TCPServer((lan, 5000), H).serve_forever, daemon=True).start()
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("", 1900))
    s.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, socket.inet_aton("239.255.255.250") + socket.inet_aton(lan))
    while True:
        q, who = s.recvfrom(2048)
        st = re.search(rb"\nST: *(\S+)", q, re.I)
        if b"M-SEARCH" in q and st and b"InternetGatewayDevice:1" in st[1]:
            s.sendto(f"HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=120\r\nST: {st[1].decode()}\r\nUSN: uuid:1::{st[1].decode()}\r\nEXT:\r\nSERVER: x UPnP/1.1 x\r\nLOCATION: http://{lan}:5000/d.xml\r\n\r\n".encode(), who)

{"stun": stun, "router": router}[sys.argv[1]](*sys.argv[2:])
