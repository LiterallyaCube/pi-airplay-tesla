#!/usr/bin/env python3
from http.server import HTTPServer, BaseHTTPRequestHandler


class ConnectivityHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if "204" in self.path:
            self.send_response(204)
            self.end_headers()
        else:
            self.send_response(200)
            self.send_header("Content-Type", "text/html")
            self.end_headers()
            self.wfile.write(
                b"<HTML><HEAD><TITLE>Success</TITLE></HEAD><BODY>Success</BODY></HTML>"
            )

    do_HEAD = do_GET


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 80), ConnectivityHandler).serve_forever()
