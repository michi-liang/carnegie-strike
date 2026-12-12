"""Build map/cuc_1f/layout.json from CMU's floor plan, the OSM outline and overrides.json.

Usage: .venv/bin/python -m tools.cuc_layout.build_layout [--out map/cuc_1f/layout.json]
"""
from __future__ import annotations

import argparse
import json
import math
import re
import sys
from pathlib import Path

from . import sources
from .extract import extract_plan, point_in_polygon as plan_point_in_polygon
from .fit import Fit, fit_outline
from .walls import Door, Space, cut_walls, merge_lines, point_in_polygon, snap_doors

ROOT = Path(__file__).resolve().parents[2]
OVERRIDES = ROOT / "map" / "cuc_1f" / "overrides.json"
DEFAULT_OUT = ROOT / "map" / "cuc_1f" / "layout.json"
MAX_FIT_MEAN_M = 2.0
MAX_FIT_MEDIAN_M = 2.0
DOOR_PROBE_M = 1.0


def snake(name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", name.lower().replace("’", "").replace("'", "")).strip("_")


def _centroid(poly):
    return (sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly))


def _r(v: float) -> float:
    return round(float(v), 3)


def _rp(p) -> list[float]:
    return [_r(p[0]), _r(p[1])]


def _circle(center, radius, segments):
    return [(center[0] + radius * math.cos(2 * math.pi * i / segments),
             center[1] + radius * math.sin(2 * math.pi * i / segments)) for i in range(segments)]


def _space_at(pt, spaces: list[dict], outline_m=None) -> str:
    if outline_m is not None and not point_in_polygon(pt, outline_m):
        return "outside"
    for s in spaces:
        if s["enclosed"] and point_in_polygon(pt, s["polygon"]):
            return s["id"]
    return "corridor"


def build_layout() -> dict:
    overrides = json.loads(OVERRIDES.read_text())
    applied: list[dict] = []

    def use(target, value, source, reason=""):
        applied.append({"target": target, "value": value, "reason": reason, "source": source})
        return value

    plan = extract_plan(sources.pdf_path())
    fit: Fit = fit_outline(plan.outline, sources.osm_outline_latlon())
    if fit.mean_error_m > MAX_FIT_MEAN_M or fit.median_error_m > MAX_FIT_MEDIAN_M:
        raise SystemExit(f"fit too poor: mean {fit.mean_error_m:.2f} m, median {fit.median_error_m:.2f} m")
    to_m = fit.to_meters

    corridor_h = use("corridor_ceiling_h", overrides["corridor_ceiling_h"]["value"], overrides["corridor_ceiling_h"]["source"])
    default_h = overrides["default_ceiling_h"]
    door_widths = overrides["door_width_by_category"]
    playable_ids = set(overrides["playable"]["value"])
    space_overrides = overrides["spaces"]

    # ---- spaces from the PDF, with stable ids
    spaces: list[dict] = []
    seen: dict[str, int] = {}
    rooms = sorted(plan.rooms, key=lambda r: (_centroid(r.polygon)[0], _centroid(r.polygon)[1]))
    # Drop shapes drawn outside the building (the loading docks are an outdoor yard).
    rooms = [r for r in rooms
             if sum(plan_point_in_polygon(p, plan.outline, margin=2.0) for p in r.polygon) >= len(r.polygon) * 0.5]
    for room in rooms:
        cx, cy = _centroid(room.polygon)
        base = snake(room.name) if room.name else f"{room.category}_{round(cx)}_{round(cy)}"
        seen[base] = seen.get(base, 0) + 1
        sid = base if seen[base] == 1 else f"{base}_{seen[base]}"
        spaces.append({"id": sid, "name": room.name, "category": room.category,
                       "polygon": [to_m(p) for p in room.polygon], "floor_y": 0.0,
                       "ceiling_h": default_h["value"], "enclosed": True, "source": "pdf; " + default_h["source"]})

    # ---- override-only spaces (open areas missing from the PDF)
    by_id = {s["id"]: s for s in spaces}
    for sid, ov in space_overrides.items():
        if sid in by_id:
            continue
        if "circle" in ov:
            c = ov["circle"]
            poly_pt = _circle(c["center"], c["radius"], c["segments"])
        else:
            poly_pt = [tuple(p) for p in ov["polygon"]]
        space = {"id": sid, "name": ov["name"], "category": ov["category"], "polygon": [to_m(p) for p in poly_pt],
                 "floor_y": 0.0, "ceiling_h": default_h["value"], "enclosed": True, "source": ov["source"]}
        spaces.append(space)
        by_id[sid] = space
        use(f"spaces.{sid}", "added", ov["source"])

    # ---- per-space overrides
    for sid, ov in space_overrides.items():
        if sid not in by_id:
            raise SystemExit(f"override for unknown space {sid!r}; known: {sorted(by_id)}")
        space = by_id[sid]
        for key in ("ceiling_h", "enclosed", "floor_y", "name", "category"):
            if key in ov:
                space[key] = use(f"spaces.{sid}.{key}", ov[key], ov["source"])
        if "ceiling_h" in ov:
            space["source"] = ov["source"]
    missing = playable_ids - set(by_id)
    if missing:
        raise SystemExit(f"playable list names unknown spaces: {sorted(missing)}")
    for space in spaces:
        space["playable"] = space["id"] in playable_ids
        if not space["playable"]:
            space["locked_reason"] = overrides["playable"]["reason_locked"]
    use("playable", sorted(playable_ids), overrides["playable"]["source"], overrides["playable"]["reason_locked"])

    # ---- doors: snap every marker onto its wall first (marker triangles don't give a reliable
    # direction), then read the two sides, width and lock state from the snapped position.
    outline_m = [to_m(p) for p in plan.outline]
    wall_spaces = [Space(s["id"], s["category"], s["polygon"], s["ceiling_h"], s["enclosed"], s["floor_y"]) for s in spaces]
    partitions = [(to_m(a), to_m(b)) for a, b in plan.partitions]
    lines = merge_lines(outline_m, wall_spaces, partitions)

    doors: list[Door] = []
    for mark in sorted(plan.doors, key=lambda d: (d.pos[1], d.pos[0])):
        if not mark.exterior and not plan_point_in_polygon(mark.pos, plan.outline):
            continue  # entrance arrows outside the building duplicate the exterior jamb doors
        width = mark.width_pt * fit.scale_m_per_pt if mark.exterior else 0.0
        source = "pdf: exterior door jambs" if mark.exterior else "pdf: door marker; " + door_widths["source"]
        doors.append(Door("", to_m(mark.pos), 0.0, width, [], mark.exterior, True, source))
    for extra in overrides.get("extra_doors", []):
        doors.append(Door("", to_m(tuple(extra["pos_pt"])), 0.0, extra["width"], [], False, True, extra["source"]))
        use(f"extra_doors.{extra['id']}", extra["pos_pt"], extra["source"])
    snap_doors(doors, lines)

    kept: list[Door] = []
    for door in doors:
        rad = math.radians(door.axis_deg)
        n = (-math.sin(rad), math.cos(rad))
        a = _space_at((door.pos[0] + n[0] * DOOR_PROBE_M, door.pos[1] + n[1] * DOOR_PROBE_M), spaces, outline_m)
        b = _space_at((door.pos[0] - n[0] * DOOR_PROBE_M, door.pos[1] - n[1] * DOOR_PROBE_M), spaces, outline_m)
        if getattr(door, "_line", None) is None or a == b:
            continue  # no wall within reach (e.g. a curved wall made of short facets): nothing to cut
        door.spaces = [a, b]
        if door.exterior:
            door.locked = True
        else:
            if door.width == 0.0:
                served = [by_id[s] for s in (a, b) if s in by_id]
                door.width = door_widths["value"].get(served[0]["category"] if served else "corridor", 0.9)
            door.locked = any(s not in ("corridor", "outside") and not by_id[s]["playable"] for s in (a, b))
        door.id = f"d{len(kept):03d}"
        kept.append(door)
    doors = kept
    walls = cut_walls(lines, doors, wall_spaces, corridor_ceiling_h=corridor_h)

    fixtures = [{"kind": f.kind, "polygon": [_rp(to_m(p)) for p in f.polygon], "source": "pdf"} for f in plan.fixtures]
    labels = [{"text": l.text, "pos": _rp(to_m(l.pos))} for l in plan.labels]

    return {
        "version": 1,
        "units": "m",
        "frame": "x = plan right, z = plan down, y up; origin = outline bbox center",
        "north_dir": _rp(fit.north_dir),
        "fit": {"scale_m_per_pt": round(fit.scale_m_per_pt, 6), "rotation_deg": _r(fit.rotation_deg),
                "mirrored": fit.mirrored, "mean_error_m": _r(fit.mean_error_m),
                "median_error_m": _r(fit.median_error_m), "max_error_m": _r(fit.max_error_m),
                "scale_check": "regulation squash/racquetball court widths (tools/cuc_layout/tests/test_fit.py)"},
        "corridor_ceiling_h": corridor_h,
        "outline": [_rp(p) for p in outline_m],
        "spaces": [{**s, "polygon": [_rp(p) for p in s["polygon"]]} for s in spaces],
        "doors": [{"id": d.id, "pos": _rp(d.pos), "axis_deg": _r(d.axis_deg), "width": _r(d.width), "spaces": d.spaces,
                   "exterior": d.exterior, "locked": d.locked, "source": d.source} for d in doors],
        "walls": [{"a": _rp(w.a), "b": _rp(w.b), "thickness": w.thickness, "height": _r(w.height),
                   "bottom": _r(w.bottom), "exterior": w.exterior}
                  for w in walls],
        "fixtures": fixtures,
        "labels": labels,
        "overrides_applied": applied,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = parser.parse_args(argv)
    layout = build_layout()
    fit = layout["fit"]
    print(f"fit mean error {fit['mean_error_m']:.2f} m, median {fit['median_error_m']:.2f} m, max {fit['max_error_m']:.2f} m")
    args.out.write_text(json.dumps(layout, indent=1, ensure_ascii=False) + "\n")
    print(f"wrote {len(layout['spaces'])} spaces, {len(layout['doors'])} doors, {len(layout['walls'])} walls -> {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
