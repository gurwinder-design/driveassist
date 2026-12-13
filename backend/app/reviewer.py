"""Reviews flagged moments and sampled video frames with Claude.

One call per sensor event, one per scan segment, then one text-only call for
the trip summary. Calls run concurrently, up to MAX_CONCURRENCY at a time.
A failed event or segment is left out of the response; the app then shows its
on-device feedback for that moment instead.
"""

import asyncio
import json
import logging
import os
from typing import List, Optional, Tuple

from . import prompts
from .schemas import (
    EventIn,
    EventReview,
    Finding,
    ReviewRequest,
    ReviewResponse,
    SegmentIn,
    Summary,
)

log = logging.getLogger("drive_coach.reviewer")

MODEL = os.environ.get("CLAUDE_MODEL", "claude-opus-5-5")
# Opus 5.5 defaults to medium effort; set it explicitly so behaviour does not
# shift if the default changes. Raise to "high" if reviews miss context.
EFFORT = os.environ.get("CLAUDE_EFFORT", "medium")
MAX_CONCURRENCY = int(os.environ.get("MAX_CONCURRENCY", "6"))
# Findings Claude itself marks as low confidence are dropped.
MIN_CONFIDENCE = {"low": 0, "medium": 1, "high": 2}[os.environ.get("MIN_CONFIDENCE", "medium")]
FALLBACK_BETA = "server-side-fallback-2026-07-01"


class ReviewUnavailable(Exception):
    """The review service cannot work at all (for example, bad credentials)."""


class ClaudeReviewer:
    def __init__(self, client=None):
        if client is None:
            import anthropic  # imported here so mock mode needs no SDK

            # Resolves ANTHROPIC_API_KEY or an `ant auth login` profile.
            client = anthropic.AsyncAnthropic()
        self._client = client
        self._sem: Optional[asyncio.Semaphore] = None  # created inside the running event loop

    async def _call(self, content: list, schema: dict, max_tokens: int = 8000) -> Optional[dict]:
        import anthropic

        if self._sem is None:
            self._sem = asyncio.Semaphore(MAX_CONCURRENCY)
        async with self._sem:
            try:
                response = await self._client.beta.messages.create(
                    model=MODEL,
                    max_tokens=max_tokens,
                    system=prompts.SYSTEM_PROMPT,
                    messages=[{"role": "user", "content": content}],
                    output_config={
                        "effort": EFFORT,
                        "format": {"type": "json_schema", "schema": schema},
                    },
                    # If a safety classifier declines, the API re-runs the
                    # request on a fallback model chosen for that category.
                    betas=[FALLBACK_BETA],
                    fallbacks="default",
                )
            except anthropic.AuthenticationError as e:
                raise ReviewUnavailable("The server's Anthropic credentials are invalid.") from e
            except anthropic.PermissionDeniedError as e:
                raise ReviewUnavailable("The server's Anthropic credentials lack access to %s." % MODEL) from e
            except anthropic.RateLimitError:
                log.warning("Rate limited after retries; skipping one review")
                return None
            except anthropic.APIStatusError as e:
                log.warning("Claude API error %s: %s", e.status_code, e.message)
                return None
            except anthropic.APIConnectionError:
                log.warning("Cannot reach the Claude API; skipping one review")
                return None

        if response.stop_reason == "refusal":
            log.info("Review declined (request %s)", response._request_id)
            return None
        if response.stop_reason == "max_tokens":
            log.warning("Review hit max_tokens (request %s)", response._request_id)
            return None
        text = next((b.text for b in response.content if b.type == "text"), None)
        if text is None:
            return None
        try:
            return json.loads(text)
        except json.JSONDecodeError:
            log.warning("Unparseable review output (request %s)", response._request_id)
            return None

    @staticmethod
    def _images(frames) -> list:
        return [
            {"type": "image", "source": {"type": "base64", "media_type": "image/jpeg", "data": f.jpeg_b64}}
            for f in frames
        ]

    async def review_event(self, event: EventIn) -> Optional[EventReview]:
        if not event.frames:
            return None
        content = self._images(event.frames) + [
            {
                "type": "text",
                "text": prompts.event_prompt(event.type, event.t_ms, event.metrics, [f.t_ms for f in event.frames]),
            }
        ]
        out = await self._call(content, prompts.EVENT_SCHEMA)
        return EventReview(id=event.id, **out) if out else None

    async def review_segment(self, segment: SegmentIn, speed_known: bool) -> Tuple[List[Finding], List[str]]:
        content = self._images(segment.frames) + [
            {
                "type": "text",
                "text": prompts.segment_prompt(segment.frames[0].t_ms, len(segment.frames), speed_known),
            }
        ]
        out = await self._call(content, prompts.SEGMENT_SCHEMA)
        if not out:
            return [], []
        findings = []
        for f in out.get("findings", []):
            if {"low": 0, "medium": 1, "high": 2}.get(f.get("confidence"), 0) < MIN_CONFIDENCE:
                continue
            index = min(max(int(f.get("frame_index", 0)), 0), len(segment.frames) - 1)
            findings.append(
                Finding(
                    segment_id=segment.id,
                    frame_index=index,
                    type=f["type"],
                    severity=f["severity"],
                    what_happened=f["what_happened"],
                    why_it_matters=f["why_it_matters"],
                    tip=f["tip"],
                )
            )
        return findings, list(out.get("positives", []))

    async def summarise(self, request: ReviewRequest, moments: List[dict], positives: List[str]) -> Optional[Summary]:
        content = [{"type": "text", "text": prompts.summary_prompt(request.trip.model_dump(), moments, positives)}]
        out = await self._call(content, prompts.SUMMARY_SCHEMA, max_tokens=4000)
        if not out:
            return None
        return Summary(headline=out["headline"], focus=out["focus"][:3], went_well=out["went_well"][:3])

    async def review(self, request: ReviewRequest) -> ReviewResponse:
        speed_known = request.trip.has_sensors
        event_results, segment_results = await asyncio.gather(
            asyncio.gather(*(self.review_event(e) for e in request.events)),
            asyncio.gather(*(self.review_segment(s, speed_known) for s in request.segments)),
        )
        reviews = [r for r in event_results if r is not None]
        findings = [f for fs, _ in segment_results for f in fs]
        positives = [p for _, ps in segment_results for p in ps]

        t_by_event = {e.id: e.t_ms for e in request.events}
        t_by_frame = {(s.id, i): fr.t_ms for s in request.segments for i, fr in enumerate(s.frames)}
        types_by_event = {e.id: e.type for e in request.events}
        moments = [
            {"type": types_by_event[r.id], "t_ms": t_by_event[r.id], "severity": r.severity, "what_happened": r.what_happened}
            for r in reviews
            if r.verdict != "false_alarm"
        ] + [
            {"type": f.type, "t_ms": t_by_frame[(f.segment_id, f.frame_index)], "severity": f.severity, "what_happened": f.what_happened}
            for f in findings
        ]
        moments.sort(key=lambda m: m["t_ms"])

        reviewed_anything = bool(reviews) or any(fs or ps for fs, ps in segment_results)
        if (request.events or request.segments) and not reviewed_anything:
            raise ReviewUnavailable("No review could be completed. Check the server logs.")

        summary = await self.summarise(request, moments, positives)
        return ReviewResponse(events=reviews, findings=findings, summary=summary, model=MODEL)


class MockReviewer:
    """Canned reviews for testing the app end to end without Claude (DRIVE_COACH_MOCK=1)."""

    async def review(self, request: ReviewRequest) -> ReviewResponse:
        reviews = [
            EventReview(
                id=e.id,
                verdict="confirmed",
                severity="medium",
                what_happened="[Mock review] %s at %s." % (e.type.replace("_", " ").capitalize(), prompts.fmt_time(e.t_ms)),
                why_it_matters="[Mock review] Sudden speed changes leave less margin for the drivers around you.",
                tip="[Mock review] Look further ahead so you can slow down earlier and more gently.",
            )
            for e in request.events
        ]
        findings = []
        if len(request.segments) >= 2:
            findings.append(
                Finding(
                    segment_id=request.segments[1].id,
                    frame_index=0,
                    type="tailgating",
                    severity="medium",
                    what_happened="[Mock review] You were about 1 second behind the car ahead.",
                    why_it_matters="[Mock review] At that gap you could not stop in time if it braked hard.",
                    tip="[Mock review] Drop back until you can count two seconds after it passes a fixed point.",
                )
            )
        summary = Summary(
            headline="[Mock review] A steady trip with a couple of things to polish.",
            focus=["[Mock review] Keep a two-second gap.", "[Mock review] Brake earlier and more gently."][
                : len(reviews) + len(findings)
            ],
            went_well=["[Mock review] Steady lane position."],
        )
        return ReviewResponse(events=reviews, findings=findings, summary=summary, model="mock")
