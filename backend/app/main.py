"""DriveAssist review API.

Run locally:
    uvicorn app.main:app --host 0.0.0.0 --port 8000

Environment:
    ANTHROPIC_API_KEY   Claude API key (or sign in with `ant auth login`)
    DRIVE_COACH_MOCK=1  canned reviews, no Claude calls
    APP_TOKEN           if set, requests must send it as X-App-Token
    CLAUDE_MODEL, CLAUDE_EFFORT, MAX_CONCURRENCY, MIN_CONFIDENCE  tuning
    ALLOWED_ORIGINS     comma-separated sites allowed to call the API from a
                        browser, e.g. https://you.github.io (the web app)
    WEB_DIR             folder with the built web app (flutter build web) to
                        serve at /, so the site and the API share one address

The server stores nothing: frames exist only in memory for one request.
"""

import hmac
import logging
import os
from typing import Optional

from pathlib import Path

from fastapi import FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from .reviewer import MODEL, ClaudeReviewer, MockReviewer, ReviewUnavailable
from .schemas import ReviewRequest, ReviewResponse

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")

MOCK = os.environ.get("DRIVE_COACH_MOCK") == "1"
APP_TOKEN = os.environ.get("APP_TOKEN", "")

app = FastAPI(title="DriveAssist review API", version="0.1.0")

ALLOWED_ORIGINS = [o.strip().rstrip("/") for o in os.environ.get("ALLOWED_ORIGINS", "").split(",") if o.strip()]
if ALLOWED_ORIGINS:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=ALLOWED_ORIGINS,
        allow_methods=["GET", "POST"],
        allow_headers=["content-type", "x-app-token"],
    )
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


# Serve the web app last, so the API routes above take precedence.
WEB_DIR = os.environ.get("WEB_DIR", "")
if WEB_DIR and Path(WEB_DIR).is_dir():
    app.mount("/", StaticFiles(directory=WEB_DIR, html=True), name="web")
