# DriveAssist (MVP)

A mobile app that records or imports a driving video and gives the driver a scored trip report with
coaching tips. Built from the product spec: hybrid analysis, with motion-sensor detection on the phone
and Claude reviewing still frames of flagged moments.

```
app/       Flutter app (Android and iOS)
backend/   FastAPI review server that calls the Claude API
```

## Web version

The same Flutter app builds for the web (`flutter build web` in `app/`). In a browser, trips are kept in
IndexedDB instead of files (`app/lib/services/blob_store_web.dart`), videos are imported from the computer
or recorded with the browser camera (WebM), and phone browsers add motion sensors and GPS where allowed.

- Serve it from the review server: `WEB_DIR=../app/build/web uvicorn app.main:app` serves the site at `/`
  next to the API, so no other setup is needed.
- Or host it elsewhere (the `driveassist-web` repo deploys it to GitHub Pages) and build with
  `--dart-define=REVIEW_SERVER=https://your-server`. The server must use https and list the site in
  `ALLOWED_ORIGINS`.

## Design

Karwahi design language with a violet brand and a sharp identity: square corners on every card, button,
chip, tab, field and sheet. Tokens and widgets live in `app/lib/ui/theme.dart` and `app/lib/ui/kit.dart`
(brand `#6E44FF`, dark `#4F2BD1`, tint `#F1EDFF`, Lexend, Lucide icons, popups as bottom sheets, toasts at
the top, dates DD-MM-YYYY). App icon source: `app/assets/brand/app_icon.svg`.

## How it works

1. **Get a video.** Record with the phone (camera, accelerometer, gyroscope and GPS together), or import
   a clip from a camera or dashcam. Dashcam files are joined in name order into one trip.
2. **Detect on the phone.** `SensorEventDetector` finds harsh braking, acceleration and cornering from
   sensor data, whatever angle the phone is mounted at.
3. **Extract keyframes.** Five frames around each sensor event, plus a 3-frame sample every 30 seconds
   (at most 30 per trip) so the review can spot following distance, lane drift and traffic lights.
4. **Review in the cloud (opt-in).** The app sends only those JPEG frames and the measured numbers.
   The backend asks Claude (`claude-opus-5-5`) to confirm or dismiss each event, find issues in the
   samples, and write a summary. Full videos never leave the phone.
5. **Score and report.** 0–100 trip score, 5 category scores, the top things to work on, and a detail
   screen per moment with the clip, keyframes, what happened, why it matters and a tip.

Without cloud review, or if the server can't be reached, the app falls back to on-device feedback.

## Run it

### Backend

Needs Python 3.11 or newer (the Anthropic SDK 2.x needs 3.10+, current FastAPI needs 3.11+).

```bash
cd backend
python3.12 -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt

# Try the app end to end without Claude:
DRIVE_COACH_MOCK=1 uvicorn app.main:app --host 0.0.0.0 --port 8000

# Real reviews:
ant auth login        # or: export ANTHROPIC_API_KEY=...
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

Or with Docker: `docker build -t driveassist-api backend && docker run -p 8000:8000 -e ANTHROPIC_API_KEY driveassist-api`.

| Variable | Default | Purpose |
| --- | --- | --- |
| `ANTHROPIC_API_KEY` | none | Claude API key (or sign in with `ant auth login`) |
| `DRIVE_COACH_MOCK` | off | `1` returns canned reviews, no Claude calls |
| `APP_TOKEN` | none | If set, the app must send the same value (Settings → App token) |
| `CLAUDE_MODEL` | `claude-opus-5-5` | Review model |
| `CLAUDE_EFFORT` | `medium` | `low` to `max`; raise if reviews miss context |
| `MAX_CONCURRENCY` | `6` | Parallel Claude calls per trip |
| `MIN_CONFIDENCE` | `medium` | Drop findings Claude rates below this |

Each request turns on the server-side refusal fallback (`fallbacks: "default"`), so a request a safety
classifier declines is retried on another model automatically.

Tests: `cd backend && python -m pytest`.

### App

```bash
cd app
flutter pub get
flutter test
flutter run            # with an Android emulator or phone connected
```

In the app, open **Settings → Review server**:
- Android emulator: `http://10.0.2.2:8000` (the default)
- Real phone on the same Wi-Fi: `http://<your computer's LAN IP>:8000`

Debug builds allow plain HTTP; release builds need the backend behind HTTPS.

**iOS:** the code and `Info.plist` permissions are in place, but building needs full Xcode and CocoaPods
installed on the Mac.

## What's in the MVP and what isn't

| Spec item | Status |
| --- | --- |
| Phone recording with sensors and GPS, landscape, auto-stop after 3 min parked, touch lock while moving | Done |
| Import from camera or gallery; dashcam files joined into one trip | Done (file import; no dashcam Wi-Fi transfer yet) |
| Harsh braking, acceleration, cornering from sensors | Done, thresholds from the spec |
| Tailgating, lane drift, red lights, stop signs, speeding past visible signs | Done through cloud review of sampled frames |
| On-device vision models (YOLO detector, lane segmentation) | Not yet: sampled cloud review stands in. This is Phase 0 of the roadmap |
| Face and number-plate blur before upload | **Not yet.** The consent screen says so. Needed before any public release |
| Trip report, moment detail, thumbs up/down, trip history | Done |
| Progress charts, sharing with instructors or parents, accounts, push notifications | Not yet |
| Reading embedded dashcam or GoPro GPS | Not yet |

## Before real users

- Add on-device blurring of faces and plates, and pick a privacy policy and retention period.
- Put the backend behind HTTPS with real authentication (per-user accounts, not the shared token).
- Measure Claude cost per trip on pilot drives; the Message Batches API halves it when instant reports
  aren't needed.
- Tune detector thresholds and scoring against instructor-reviewed trips.
