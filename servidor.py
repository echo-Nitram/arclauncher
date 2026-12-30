"""Vista previa local de Mi Launcher.

Sirve la carpeta web/ y reenvia los pedidos de las luces al hub de esta misma
PC. Escucha solo en 127.0.0.1: no se ve desde otros equipos de la red.
"""
import http.client
import http.server
import re
import sys
import threading
import webbrowser
from pathlib import Path

PORT = 8430
HUB = ("127.0.0.1", 8420)
WEB = Path(__file__).resolve().parent / "web"
# Lo unico que necesita la vista previa: leer los aparatos y manejarlos.
ALLOWED = {
    "GET": re.compile(r"/api/devices|/api/scenes|/api/panel(\?refresh=[\w%,-]+)?"),
    "POST": re.compile(r"/api/devices/[\w-]+/(power|brightness|call)|/api/devices/locate|/api/panel/[\w%-]+/\w+|/api/scenes/[\w-]+/run"),
}


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".js": "text/javascript",
        ".mjs": "text/javascript",
        ".wasm": "application/wasm",
    }

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(WEB), **kwargs)

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def _same_origin(self):
        """Evita que otra pagina abierta en el navegador maneje las luces."""
        own = {f"127.0.0.1:{PORT}", f"localhost:{PORT}"}
        origin = self.headers.get("Origin")
        return self.headers.get("Host") in own and (origin is None or origin.removeprefix("http://") in own)

    def _hub(self):
        path = self.path[len("/hub"):]
        if not self._same_origin() or not ALLOWED[self.command].fullmatch(path):
            self.send_error(403)
            return
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0)) or None
        try:
            connection = http.client.HTTPConnection(*HUB, timeout=25)
            connection.request(self.command, path, body, {"Content-Type": "application/json"} if body else {})
            response = connection.getresponse()
            data = response.read()
            status = response.status
            connection.close()
        except OSError:
            self.send_error(502, "El hub no responde")
            return
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        self._hub() if self.path.startswith("/hub/") else super().do_GET()

    def do_POST(self):
        self._hub() if self.path.startswith("/hub/") else self.send_error(404)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    server = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    print(f"Mi Launcher en http://localhost:{PORT}  (cerra esta ventana para terminar)")
    if "--sin-navegador" not in sys.argv:
        threading.Timer(1, webbrowser.open, [f"http://localhost:{PORT}"]).start()
    server.serve_forever()
