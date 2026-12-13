"""DriveAssist review API.

Run locally:
    uvicorn app.main:app --host 0.0.0.0 --port 8000

Environment:
    ANTHROPIC_API_KEY   Claude API key (or sign in with `ant auth login`)
    DRIVE_COACH_MOCK=1  canned reviews, no Claude calls
    APP_TOKEN           if set, requests must send it as X-App-Token
    CLAUDE_MODEL, CLAUDE_EFFORT, MAX_CONCURRENCY, MIN_CONFIDENCE  tuning

The server stores nothing: frames exist only in memory for one request.
"""

import hmac
import logging
import os
from typing import Optional

from fastapi import FastAPI, Header, HTTPException

from .reviewer import MODEL, ClaudeReviewer, MockReviewer, ReviewUnavailable
from .schemas import ReviewRequest, ReviewResponse

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")

MOCK = os.environ.get("DRIVE_COACH_MOCK") == "1"
APP_TOKEN = os.environ.get("APP_TOKEN", "")

app = FastAPI(title="DriveAssist review API", version="0.1.0")
_reviewer = None


def get_reviewer():
    global _reviewer
    if _reviewer is None:
        _reviewer = MockReviewer() if MOCK else ClaudeReviewer()
    return _reviewer


@app.get("/health")
async def health():
    return {"status": "ok", "mock": MOCK, "model": "mock" if MOCK else MODEL}


@app.post("/v1/trips/review", response_model=ReviewResponse)
async def review_trip(request: ReviewRequest, x_app_token: Optional[str] = Header(default=None)):
    if APP_TOKEN and not hmac.compare_digest(x_app_token or "", APP_TOKEN):
        raise HTTPException(status_code=401, detail="Missing or wrong app token.")
    if not request.events and not request.segments:
        raise HTTPException(status_code=422, detail="Nothing to review: send events or segments.")
    try:
        return await get_reviewer().review(request)
    except ReviewUnavailable as e:
        raise HTTPException(status_code=502, detail=str(e)) from e
