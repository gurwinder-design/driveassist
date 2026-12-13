"""API tests. They use mock mode and a fake Claude client, so no API key is needed.

    DRIVE_COACH_MOCK=1 python -m pytest
"""

import asyncio
import json
import os
from types import SimpleNamespace

os.environ.setdefault("DRIVE_COACH_MOCK", "1")

from fastapi.testclient import TestClient  # noqa: E402

from app import main, prompts  # noqa: E402
from app.reviewer import ClaudeReviewer  # noqa: E402
from app.schemas import ReviewRequest  # noqa: E402

client = TestClient(main.app)

FRAME = {"t_ms": 10000, "jpeg_b64": "aGVsbG8="}


def body(events=1, segments=2):
    return {
        "trip": {"id": "t1", "source": "phone", "duration_ms": 600000, "distance_km": 8.2, "has_sensors": True},
        "events": [
            {"id": "e%d" % i, "type": "harsh_braking", "t_ms": 10000, "metrics": {"peak_g": 0.5}, "frames": [FRAME]}
            for i in range(events)
        ],
        "segments": [{"id": "seg%d" % (i + 1), "frames": [FRAME, FRAME, FRAME]} for i in range(segments)],
    }


def test_health():
    assert client.get("/health").json()["status"] == "ok"


def test_mock_review_shape():
    res = client.post("/v1/trips/review", json=body())
    assert res.status_code == 200, res.text
    data = res.json()
    assert data["events"][0]["id"] == "e0"
    assert data["findings"][0]["segment_id"] == "seg2"
    assert data["summary"]["headline"]


def test_empty_request_rejected():
    assert client.post("/v1/trips/review", json=body(events=0, segments=0)).status_code == 422


def test_app_token(monkeypatch):
    monkeypatch.setattr(main, "APP_TOKEN", "secret")
    assert client.post("/v1/trips/review", json=body()).status_code == 401
    ok = client.post("/v1/trips/review", json=body(), headers={"x-app-token": "secret"})
    assert ok.status_code == 200


class FakeMessages:
    """Stands in for client.beta.messages and records each request."""

    def __init__(self, replies):
        self.replies = replies
        self.calls = []

    async def create(self, **kwargs):
        self.calls.append(kwargs)
        schema = kwargs["output_config"]["format"]["schema"]
        if schema is prompts.EVENT_SCHEMA:
            payload = self.replies["event"]
        elif schema is prompts.SEGMENT_SCHEMA:
            payload = self.replies["segment"]
        else:
            payload = self.replies["summary"]
        if payload == "REFUSE":
            return SimpleNamespace(stop_reason="refusal", content=[], _request_id="req_x")
        return SimpleNamespace(
            stop_reason="end_turn",
            _request_id="req_x",
            content=[SimpleNamespace(type="thinking"), SimpleNamespace(type="text", text=json.dumps(payload))],
        )


def fake_reviewer(replies):
    messages = FakeMessages(replies)
    return ClaudeReviewer(client=SimpleNamespace(beta=SimpleNamespace(messages=messages))), messages


REPLIES = {
    "event": {
        "verdict": "false_alarm",
        "severity": "low",
        "what_happened": "Speed bump.",
        "why_it_matters": "-",
        "tip": "-",
    },
    "segment": {
        "findings": [
            {"type": "tailgating", "frame_index": 7, "confidence": "high", "severity": "high",
             "what_happened": "Close.", "why_it_matters": "Risk.", "tip": "Back off."},
            {"type": "lane_drift", "frame_index": 0, "confidence": "low", "severity": "low",
             "what_happened": "Maybe.", "why_it_matters": "-", "tip": "-"},
        ],
        "positives": ["Steady speed"],
    },
    "summary": {"headline": "Good.", "focus": ["a", "b", "c", "d"], "went_well": ["Steady speed"]},
}


def test_claude_reviewer_requests_and_parsing():
    reviewer, messages = fake_reviewer(REPLIES)
    result = asyncio.run(reviewer.review(ReviewRequest(**body(events=1, segments=1))))

    first = messages.calls[0]
    assert first["model"] == "claude-opus-5-5"
    assert first["fallbacks"] == "default"
    assert first["betas"] == ["server-side-fallback-2026-07-01"]
    assert first["output_config"]["effort"] == "medium"
    assert first["messages"][0]["content"][0]["type"] == "image"
    assert "temperature" not in first

    assert result.events[0].verdict == "false_alarm"
    # Low-confidence finding dropped; frame_index clamped to the segment.
    assert [f.type for f in result.findings] == ["tailgating"]
    assert result.findings[0].frame_index == 2
    assert result.summary.focus == ["a", "b", "c"]
    # The summary prompt lists the finding but not the false alarm.
    summary_text = messages.calls[-1]["messages"][0]["content"][0]["text"]
    assert "tailgating" in summary_text and "Speed bump" not in summary_text


def test_refused_event_is_left_out():
    replies = dict(REPLIES, event="REFUSE")
    reviewer, _ = fake_reviewer(replies)
    result = asyncio.run(reviewer.review(ReviewRequest(**body(events=1, segments=1))))
    assert result.events == []
    assert result.findings
