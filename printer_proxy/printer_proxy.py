"""printer_proxy.py - lokalny proxy na webove rozhranie tlaciarne, ktore sa v Edge/Chrome neotvori.

Prehliadac sa pripoji na tento proxy (localhost), proxy sa s tlaciarnou dohodne cez TLS 1.2
z Pythonu (maly ClientHello, povolene aj stare sifry TLS_RSA_*). Navod: printer_proxy_readme_how_to.md

Pouzitie:
  python printer_proxy.py <IP_tlaciarne>                 -> http://localhost:8444/
  python printer_proxy.py <IP_tlaciarne> --https         -> https://localhost/   (port 443)
  python printer_proxy.py <IP_tlaciarne> --https --port 8443 --cert c.pem --key k.pem
"""
import argparse, http.client, http.server, os, re, shutil, socketserver, ssl, subprocess, sys

p = argparse.ArgumentParser(description="HTTP(S) proxy na webove rozhranie tlaciarne")
p.add_argument("target", help="IP adresa alebo meno tlaciarne")
p.add_argument("--https", action="store_true", help="proxy bezi na HTTPS (nutne, ak tlaciaren vynucuje SSL pri prihlaseni)")
p.add_argument("--port", type=int, help="lokalny port (predvolene 443 pri --https, inak 8444)")
p.add_argument("--target-port", type=int, default=443, help="HTTPS port tlaciarne (predvolene 443)")
p.add_argument("--cert", help="certifikat pre localhost (PEM); pri --https bez neho sa vygeneruje cez openssl")
p.add_argument("--key", help="privatny kluc k --cert (PEM)")
args = p.parse_args()

TARGET = args.target
SCHEME = "https" if args.https else "http"
PORT = args.port or (443 if args.https else 8444)
LOCAL = f"{SCHEME}://localhost" + ("" if (SCHEME, PORT) in (("https", 443), ("http", 80)) else f":{PORT}")

# Spojenie k tlaciarni: self-signed certifikat sa neoveruje (tlaciarne ho maju takmer vzdy),
# TLS 1.2 kvoli malemu ClientHello, povolene aj stare TLS_RSA sifry (stary firmver).
UP = ssl.create_default_context()
UP.check_hostname = False
UP.verify_mode = ssl.CERT_NONE
UP.minimum_version = ssl.TLSVersion.TLSv1_2
UP.maximum_version = ssl.TLSVersion.TLSv1_2
UP.set_ciphers("DEFAULT:AES256-SHA256:AES128-SHA256:AES256-SHA:AES128-SHA:@SECLEVEL=1")

HOP = {"connection", "keep-alive", "proxy-connection", "transfer-encoding", "upgrade", "te", "trailer"}
ABS = re.compile(rb"https?://" + re.escape(TARGET.encode()) + rb"(:\d+)?")


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *a):
        sys.stderr.write("%s %s\n" % (self.command, self.path))

    def _go(self):
        n = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(n) if n else None
        hdr = {k: v for k, v in self.headers.items() if k.lower() not in HOP | {"host", "accept-encoding"}}
        hdr["Host"] = TARGET
        for k in ("Origin", "Referer"):
            if k in hdr:
                hdr[k] = hdr[k].replace(LOCAL, f"https://{TARGET}")
        # dlhy timeout - nahravanie firmveru cez web moze trvat minuty
        c = http.client.HTTPSConnection(TARGET, args.target_port, context=UP, timeout=900)
        try:
            c.request(self.command, self.path, body=body, headers=hdr)
            r = c.getresponse()
            data = r.read()
        except Exception as e:
            self.send_error(502, str(e))
            return
        finally:
            c.close()
        ctype = (r.getheader("Content-Type") or "").lower()
        if any(t in ctype for t in ("html", "javascript", "json", "css", "xml")):
            data = ABS.sub(LOCAL.encode(), data)
        self.send_response(r.status, r.reason)
        for k, v in r.getheaders():
            kl = k.lower()
            if kl in HOP or kl in ("content-length", "strict-transport-security", "content-security-policy"):
                continue
            if kl == "location":
                v = ABS.sub(LOCAL.encode(), v.encode("latin-1")).decode("latin-1")
            if kl == "set-cookie" and SCHEME == "http":
                v = re.sub(r";\s*secure", "", v, flags=re.I)
                v = re.sub(r";\s*samesite=none", "", v, flags=re.I)
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    do_GET = do_POST = do_PUT = do_DELETE = do_HEAD = do_PATCH = do_OPTIONS = _go


class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True


def make_cert(folder):
    """Vygeneruje self-signed certifikat pre localhost cez openssl (napr. z Git for Windows)."""
    cert, key = os.path.join(folder, "localhost_cert.pem"), os.path.join(folder, "localhost_key.pem")
    if os.path.exists(cert) and os.path.exists(key):
        return cert, key
    openssl = shutil.which("openssl") or next(
        (x for x in (r"C:\Program Files\Git\usr\bin\openssl.exe", r"C:\Program Files\Git\mingw64\bin\openssl.exe") if os.path.exists(x)), None)
    if not openssl:
        sys.exit("Chyba: --https potrebuje certifikat. Zadaj --cert/--key alebo nainstaluj Git for Windows (obsahuje openssl).")
    subprocess.run([openssl, "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "825",
                    "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost,IP:127.0.0.1",
                    "-keyout", key, "-out", cert], check=True, capture_output=True)
    print(f"Vygenerovany certifikat: {cert}")
    return cert, key


if __name__ == "__main__":
    srv = Server(("127.0.0.1", PORT), Handler)
    if args.https:
        cert, key = (args.cert, args.key) if args.cert else make_cert(os.path.dirname(os.path.abspath(__file__)))
        sctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        sctx.load_cert_chain(cert, key)
        srv.socket = sctx.wrap_socket(srv.socket, server_side=True)
    print(f"Proxy {LOCAL}/  ->  https://{TARGET}:{args.target_port}/   (Ctrl+C = koniec)", flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
