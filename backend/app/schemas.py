"""Request and response shapes shared with the Flutter app (lib/services/review_client.dart)."""

from typing import Dict, List, Optional

from pydantic import BaseModel, Field

# Behaviours Claude may report from video frames. Must match EventType.wire in
# app/lib/models/driving_event.dart.
VISION_TYPES = [
    "tailgating",
    "lane_drift",
    "unsafe_lane_change",
    "late_reaction",
    "pedestrian_yield",
    "red_light",
    "stop_sign",
    "speeding",
    "other",
]

SENSOR_TYPES = ["harsh_braking", "harsh_acceleration", "sharp_cornering", "harsh_motion"]

SEVERITIES = ["low", "medium", "high"]


class Frame(BaseModel):
    t_ms: int
    jpeg_b64: str = Field(max_length=2_000_000)


class TripIn(BaseModel):
    id: str
    source: str
    duration_ms: int
    distance_km: Optional[float] = None
    has_sensors: bool = False


class EventIn(BaseModel):
    id: str
    type: str
    t_ms: int
    duration_ms: int = 0
    metrics: Dict[str, float] = Field(default_factory=dict)
    frames: List[Frame] = Field(default_factory=list, max_length=8)


class SegmentIn(BaseModel):
    id: str
    frames: List[Frame] = Field(min_length=1, max_length=8)


class ReviewRequest(BaseModel):
    trip: TripIn
    events: List[EventIn] = Field(default_factory=list, max_length=60)
    segments: List[SegmentIn] = Field(default_factory=list, max_length=40)


class EventReview(BaseModel):
    id: str
    verdict: str
    severity: str
    what_happened: str
    why_it_matters: str
    tip: str


class Finding(BaseModel):
    segment_id: str
    frame_index: int
    type: str
    severity: str
    what_happened: str
    why_it_matters: str
    tip: str


class Summary(BaseModel):
    headline: str
    focus: List[str]
    went_well: List[str]


class ReviewResponse(BaseModel):
    events: List[EventReview]
    findings: List[Finding]
    summary: Optional[Summary]
    model: str
