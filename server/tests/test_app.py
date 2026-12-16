from fastapi.testclient import TestClient

from crosshairiq.app import app
from tests.synth import Scenario, render, smooth

client = TestClient(app)


def test_health():
    assert client.get("/health").json() == {"ok": True}


def test_analyze_returns_engagements(tmp_path):
    sc = Scenario(
        duration=2.0,
        aim=lambda t: (90 * smooth(t, 0.8, 0.95), 0.0),
        shots=[1.2],
    )
    path = tmp_path / "clip.mp4"
    render(sc, str(path))
    with open(path, "rb") as f:
        r = client.post("/analyze", files={"file": ("clip.mp4", f, "video/mp4")})
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["version"] == 1 and body["units"] == "ref_px_1080p"
    assert len(body["engagements"]) == 1
    e = body["engagements"][0]
    assert e["flick"] is True and e["offset_x"] < -200


def test_rejects_unsupported_extension():
    r = client.post("/analyze", files={"file": ("x.txt", b"hi", "text/plain")})
    assert r.status_code == 415


def test_rejects_corrupt_video():
    r = client.post("/analyze", files={"file": ("x.mp4", b"not a video", "video/mp4")})
    assert r.status_code == 422
