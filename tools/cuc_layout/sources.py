"""Download and cache the two source documents for the CUC layout.

- CMU's official 1st-floor wayfinding map (vector PDF).
- The OpenStreetMap footprint of the Cohon University Center (way 27574394, ODbL).

Neither file is committed: both are cached under tools/cuc_layout/.cache/.
"""
from __future__ import annotations

import json
import ssl
import urllib.request
from pathlib import Path

import certifi

CACHE = Path(__file__).resolve().parent / ".cache"
PDF_URL = "https://www.cmu.edu/cohon-university-center/images/floor-plans/cohon-center-building-map-1st-floor.pdf"
OSM_WAY = 27574394
OSM_URL = f"https://api.openstreetmap.org/api/0.6/way/{OSM_WAY}/full.json"
USER_AGENT = "cuc-layout-tool/0.1"


def _fetch(url: str, dest: Path) -> Path:
    if not dest.exists():
        CACHE.mkdir(parents=True, exist_ok=True)
        request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(
            request, timeout=60, context=ssl.create_default_context(cafile=certifi.where())
        ) as response:
            data = response.read()
        tmp = dest.with_suffix(dest.suffix + ".part")
        tmp.write_bytes(data)
        tmp.replace(dest)
    return dest


def pdf_path() -> Path:
    return _fetch(PDF_URL, CACHE / "cuc-1st-floor.pdf")


def osm_outline_latlon() -> list[tuple[float, float]]:
    """The building's outer ring as (lat, lon) pairs; first point repeated at the end."""
    data = json.loads(_fetch(OSM_URL, CACHE / f"osm-way-{OSM_WAY}.json").read_text())
    nodes = {e["id"]: e for e in data["elements"] if e["type"] == "node"}
    way = next(e for e in data["elements"] if e["type"] == "way" and e["id"] == OSM_WAY)
    return [(nodes[n]["lat"], nodes[n]["lon"]) for n in way["nodes"]]
