"""Prompts and output schemas for the Claude review calls."""

from typing import List

from .schemas import SEVERITIES, VISION_TYPES

SYSTEM_PROMPT = """You are an experienced, encouraging driving instructor reviewing footage from a \
forward-facing camera in the driver's car. Your feedback goes to the driver after the trip, inside a \
coaching app.

How to review:
- Base every statement on what the frames and measurements show. If the frames do not show enough to \
judge, say so and use the "uncertain" verdict rather than guessing.
- Do not assume which side of the road traffic drives on or which country this is; infer it from the \
frames (road markings, signs, other traffic) when it matters.
- Estimate following distance in seconds from how far ahead the lead vehicle is, using lane markings and \
vehicle size; 2 seconds or more is a safe gap in good conditions.
- Weather, light and road surface change what is safe. Mention them when they matter.

How to write:
- Plain, friendly language for a learner or everyday driver. No jargon, no blame.
- what_happened: one sentence describing the moment.
- why_it_matters: one sentence on the risk.
- tip: one concrete action the driver can take next time (a technique, not "be careful").
- Severity: low = minor habit to polish; medium = clearly raises crash risk; high = a near miss or a \
traffic-law violation that could cause a crash."""

EVENT_SCHEMA = {
    "type": "object",
    "properties": {
        "verdict": {"type": "string", "enum": ["confirmed", "false_alarm", "uncertain"]},
        "severity": {"type": "string", "enum": SEVERITIES},
        "what_happened": {"type": "string"},
        "why_it_matters": {"type": "string"},
        "tip": {"type": "string"},
    },
    "required": ["verdict", "severity", "what_happened", "why_it_matters", "tip"],
    "additionalProperties": False,
}

SEGMENT_SCHEMA = {
    "type": "object",
    "properties": {
        "findings": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "type": {"type": "string", "enum": VISION_TYPES},
                    "frame_index": {"type": "integer"},
                    "confidence": {"type": "string", "enum": ["low", "medium", "high"]},
                    "severity": {"type": "string", "enum": SEVERITIES},
                    "what_happened": {"type": "string"},
                    "why_it_matters": {"type": "string"},
                    "tip": {"type": "string"},
                },
                "required": [
                    "type",
                    "frame_index",
                    "confidence",
                    "severity",
                    "what_happened",
                    "why_it_matters",
                    "tip",
                ],
                "additionalProperties": False,
            },
        },
        "positives": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["findings", "positives"],
    "additionalProperties": False,
}

SUMMARY_SCHEMA = {
    "type": "object",
    "properties": {
        "headline": {"type": "string"},
        "focus": {"type": "array", "items": {"type": "string"}},
        "went_well": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["headline", "focus", "went_well"],
    "additionalProperties": False,
}

SENSOR_LABELS = {
    "harsh_braking": "harsh braking",
    "harsh_acceleration": "harsh acceleration",
    "sharp_cornering": "sharp cornering",
    "harsh_motion": "a sudden change of speed (direction unknown, no GPS)",
}


def fmt_time(ms: int) -> str:
    s = ms // 1000
    return "%d:%02d" % (s // 60, s % 60)


def event_prompt(event_type: str, t_ms: int, metrics: dict, frame_times: List[int]) -> str:
    label = SENSOR_LABELS.get(event_type, event_type.replace("_", " "))
    measurements = []
    if "peak_g" in metrics:
        measurements.append("peak force %.2f g" % metrics["peak_g"])
    if "speed_kmh" in metrics:
        measurements.append("speed about %d km/h" % round(metrics["speed_kmh"]))
    offsets = ", ".join("%+.1f s" % ((t - t_ms) / 1000) for t in frame_times)
    return f"""The phone's motion sensors flagged possible {label} at {fmt_time(t_ms)} into the trip \
({"; ".join(measurements) or "no measurements"}).

The {len(frame_times)} frames above are in time order, at these offsets from the flagged moment: {offsets}.

Decide what happened:
- "confirmed": the driver did something worth coaching, including a hard reaction to a hazard they \
could have anticipated earlier.
- "false_alarm": nothing to coach, for example a pothole or speed bump, the phone moving in its mount, \
or an emergency stop nobody could have foreseen. Still fill in what_happened; why_it_matters and tip \
may be brief.
- "uncertain": the frames do not show enough to judge.

Use the measured force for severity: about 0.4 g is mildly harsh, 0.6 g is strong, above 0.7 g is an \
emergency stop."""


def segment_prompt(t_ms: int, n_frames: int, speed_known: bool) -> str:
    return f"""These {n_frames} frames are 1.5 seconds apart, starting {fmt_time(t_ms)} into the trip. \
They were sampled at regular intervals, not because anything happened.

Report only clear, visible driving issues by the camera car's driver: following too closely, drifting \
in or out of the lane, an unsafe lane change, running a red light or stop sign, not yielding to a \
pedestrian or cyclist, a late reaction to traffic ahead{", or speeding past a visible limit sign" if speed_known else ""}. \
Set frame_index (0 to {n_frames - 1}) to the frame where the issue shows best.

Most samples show normal driving: then return an empty findings list. Do not report other road users' \
mistakes as the driver's. Put good habits you can see (a safe gap, steady lane position, stopping \
properly) in positives, in a few words each."""


def summary_prompt(trip: dict, moments: List[dict], positives: List[str]) -> str:
    lines = [
        "- %s at %s (%s): %s" % (m["type"].replace("_", " "), fmt_time(m["t_ms"]), m["severity"], m["what_happened"])
        for m in moments
    ]
    minutes = trip["duration_ms"] / 60000
    distance = " over %.1f km" % trip["distance_km"] if trip.get("distance_km") else ""
    return f"""Write the summary for a {minutes:.0f}-minute trip{distance}.

Moments found:
{chr(10).join(lines) if lines else "- none"}

Good habits seen in sampled frames:
{chr(10).join("- " + p for p in positives[:20]) if positives else "- none recorded"}

Return:
- headline: one encouraging sentence on how the trip went overall.
- focus: up to 3 things to work on, most important first, each one short sentence with a technique. \
Empty if there were no moments.
- went_well: up to 3 specific things the driver did well."""
