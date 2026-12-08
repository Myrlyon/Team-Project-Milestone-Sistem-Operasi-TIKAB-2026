import json
import sys
import threading
import unittest
import urllib.error
import urllib.request
from http.server import HTTPServer
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "app"))
import app


class QuietHandler(app.Handler):
    def log_message(self, format, *args):
        pass


class HealthEndpointTests(unittest.TestCase):
    def request_health(self, db_is_up):
        server = HTTPServer(("127.0.0.1", 0), QuietHandler)
        thread = threading.Thread(target=server.serve_forever)
        thread.start()
        try:
            request = urllib.request.Request(
                f"http://127.0.0.1:{server.server_port}/health"
            )
            with patch.object(app, "db_reachable", return_value=db_is_up):
                try:
                    with urllib.request.urlopen(request, timeout=2) as response:
                        return response.status, json.loads(response.read())
                except urllib.error.HTTPError as error:
                    try:
                        return error.code, json.loads(error.read())
                    finally:
                        error.close()
        finally:
            server.shutdown()
            thread.join()
            server.server_close()

    def test_health_is_200_when_database_is_up(self):
        status, body = self.request_health(True)
        self.assertEqual(status, 200)
        self.assertEqual(body["status"], "ok")
        self.assertEqual(body["db"], "up")

    def test_health_is_503_when_database_is_down(self):
        status, body = self.request_health(False)
        self.assertEqual(status, 503)
        self.assertEqual(body["status"], "degraded")
        self.assertEqual(body["db"], "down")
