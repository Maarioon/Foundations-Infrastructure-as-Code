import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "app"))

from server import build_response  # noqa: E402


def test_health():
    assert build_response("/healthz") == (200, {"status": "ok"})


def test_root_has_version_and_host():
    status, body = build_response("/")
    assert status == 200
    assert {"service", "version", "host"} <= set(body)


def test_unknown_path_is_404():
    assert build_response("/nope")[0] == 404
