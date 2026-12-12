"""Extract room shapes, labels, doors and fixtures from CMU's 1st-floor map PDF.

All coordinates are PDF points with y pointing down (pdfplumber "top" space).
The page also holds a hidden 3rd-floor plan on its left half (x < PLAN_MIN_X)
and a legend box; both are ignored.
"""
from __future__ import annotations

import math
import re
from dataclasses import dataclass, field
from pathlib import Path

import pdfplumber

Pt = tuple[float, float]

PLAN_MIN_X = 420.0
LEGEND_BOX = (428.0, 428.0, 527.0, 591.0)  # x0, top, x1, bottom
BEZIER_STEPS = 12  # chord error well under 0.5 pt for the curves on this map

# Fill colors (CMYK) of room shapes -> category.
CATEGORY_BY_FILL = {
    (0.5, 0.0, 1.0, 0.0): "fitness",
    (1.0, 1.0, 0.25, 0.25): "meeting",
    (0.0, 0.35, 0.85, 0.0): "dining",
    (0.32, 0.97, 0.63, 0.0): "store",
    (0.85, 0.5, 0.0, 0.0): "restroom",
    (0.0, 0.0, 0.0, 0.3): "office",
    (0.0, 0.0, 0.0, 0.1): "service",
}
OUTLINE_STROKE = (0.0, 0.0, 0.0, 0.8)
DOOR_MARKER_FILL = (0.0, 0.0, 0.0, 0.7)
STAIR_FILL = (0.75, 0.68, 0.67, 0.9)
RING_STROKE = (0.0, 0.0, 0.0, 0.3)
PARTITION_STROKE = (0.0, 0.0, 0.0, 0.3)  # thin gray lines closing off back-of-house areas


@dataclass
class Room:
    name: str
    category: str
    polygon: list[Pt]


@dataclass
class DoorMark:
    pos: Pt
    dir_deg: float          # direction the marker points (into the room it serves); for exterior doors, the wall direction
    exterior: bool = False
    width_pt: float = 0.0   # measured gap for exterior doors, 0 when unknown


@dataclass
class Fixture:
    kind: str               # stair | elevator | ring_seat
    polygon: list[Pt]


@dataclass
class Label:
    text: str
    pos: Pt


@dataclass
class Plan:
    outline: list[Pt]
    rooms: list[Room] = field(default_factory=list)
    doors: list[DoorMark] = field(default_factory=list)
    fixtures: list[Fixture] = field(default_factory=list)
    labels: list[Label] = field(default_factory=list)
    partitions: list[tuple[Pt, Pt]] = field(default_factory=list)


# ---------------------------------------------------------------- geometry

def point_in_polygon(pt: Pt, poly: list[Pt], margin: float = 0.0) -> bool:
    """Even-odd test; with margin > 0 also accepts points within margin of an edge."""
    x, y = pt
    inside = False
    n = len(poly)
    for i in range(n):
        (x1, y1), (x2, y2) = poly[i], poly[(i + 1) % n]
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            inside = not inside
    if inside or margin <= 0:
        return inside
    return any(_dist_to_segment(pt, poly[i], poly[(i + 1) % n]) <= margin for i in range(n))


def _dist_to_segment(p: Pt, a: Pt, b: Pt) -> float:
    ax, ay = a
    dx, dy = b[0] - ax, b[1] - ay
    length2 = dx * dx + dy * dy
    t = 0.0 if length2 == 0 else max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - ay) * dy) / length2))
    return math.hypot(p[0] - (ax + t * dx), p[1] - (ay + t * dy))


def _bezier(p0: Pt, p1: Pt, p2: Pt, p3: Pt) -> list[Pt]:
    out = []
    for i in range(1, BEZIER_STEPS + 1):
        t = i / BEZIER_STEPS
        u = 1 - t
        out.append((
            u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0],
            u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1],
        ))
    return out


def flatten_path(path: list) -> list[Pt]:
    """PDF path commands (m, l, c, v, y, h) -> polyline, without a repeated closing point."""
    pts: list[Pt] = []
    for cmd, *args in path:
        if cmd == "m" or cmd == "l":
            pts.append(tuple(args[0]))
        elif cmd == "c":
            pts.extend(_bezier(pts[-1], args[0], args[1], args[2]))
        elif cmd == "v":   # first control point = current point
            pts.extend(_bezier(pts[-1], pts[-1], args[0], args[1]))
        elif cmd == "y":   # second control point = end point
            pts.extend(_bezier(pts[-1], args[0], args[1], args[1]))
    cleaned: list[Pt] = []
    for p in pts:
        if not cleaned or math.dist(p, cleaned[-1]) > 1e-6:
            cleaned.append(p)
    if len(cleaned) > 1 and math.dist(cleaned[0], cleaned[-1]) < 1e-3:
        cleaned.pop()
    return cleaned


def _area(poly: list[Pt]) -> float:
    return abs(sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1]
                   for i in range(len(poly)))) / 2


def _color(c) -> tuple | None:
    return tuple(round(v, 2) for v in c) if isinstance(c, (list, tuple)) else None


def _in_plan(obj) -> bool:
    cx, cy = (obj["x0"] + obj["x1"]) / 2, (obj["top"] + obj["bottom"]) / 2
    lx0, ly0, lx1, ly1 = LEGEND_BOX
    return cx > PLAN_MIN_X and not (lx0 <= cx <= lx1 and ly0 <= cy <= ly1)


# ---------------------------------------------------------------- text

_LIGATURE_TOKENS = re.compile(r"ffi|ffl|ff|fi|fl|.", re.S)


def _word_text(word: dict) -> str:
    """Rotated words come out reversed; reverse them back, keeping ligature expansions intact."""
    if word["upright"]:
        return word["text"]
    return "".join(reversed(_LIGATURE_TOKENS.findall(word["text"])))


def _center(word: dict) -> Pt:
    return (word["x0"] + word["x1"]) / 2, (word["top"] + word["bottom"]) / 2


def _join_words(words: list[dict]) -> str:
    upright = [w for w in words if w["upright"]]
    rotated = [w for w in words if not w["upright"]]
    # Upright: top-to-bottom, then left-to-right. Rotated (reads bottom-to-top): larger y first.
    upright.sort(key=lambda w: (round(w["top"]), w["x0"]))
    rotated.sort(key=lambda w: -w["top"])
    return " ".join(_word_text(w) for w in upright + rotated)


def _cluster_open_labels(words: list[dict]) -> list[list[dict]]:
    """Group free-standing words into labels: same line with small gaps, then stacked lines."""
    lines: list[list[dict]] = []
    for w in sorted(words, key=lambda w: (round(w["top"]), w["x0"])):
        if lines and abs(lines[-1][-1]["top"] - w["top"]) < 2 and w["x0"] - lines[-1][-1]["x1"] < 8:
            lines[-1].append(w)
        else:
            lines.append([w])
    groups: list[list[dict]] = []
    for line in lines:
        cx = (min(w["x0"] for w in line) + max(w["x1"] for w in line)) / 2
        for g in groups:
            last = [w for w in g if w["top"] == max(v["top"] for v in g)]
            gcx = (min(w["x0"] for w in last) + max(w["x1"] for w in last)) / 2
            # Stacked lines of one label are centered on each other (centers within 10 pt).
            if 0 < line[0]["top"] - last[0]["top"] < 8 and abs(cx - gcx) < 10:
                g.extend(line)
                break
        else:
            groups.append(list(line))
    return groups


# ---------------------------------------------------------------- extraction

def _outline(page) -> list[Pt]:
    candidates = [c for c in page.curves
                  if c.get("stroke") and not c.get("fill") and _color(c.get("stroking_color")) == OUTLINE_STROKE
                  and _in_plan(c)]
    return flatten_path(max(candidates, key=lambda c: c["width"] * c["height"])["path"])


def _room_shapes(page) -> list[tuple[str, list[Pt]]]:
    shapes = []
    for obj in page.rects + page.curves:
        if not obj.get("fill") or not _in_plan(obj):
            continue
        category = CATEGORY_BY_FILL.get(_color(obj.get("non_stroking_color")))
        if category is None or obj["width"] < 4 or obj["height"] < 4:
            continue
        if "path" in obj and obj["path"]:
            poly = flatten_path(obj["path"])
        else:
            poly = [(obj["x0"], obj["top"]), (obj["x1"], obj["top"]), (obj["x1"], obj["bottom"]), (obj["x0"], obj["bottom"])]
        if len(poly) >= 3 and _area(poly) >= 30:
            shapes.append((category, poly))
    return shapes


def _door_markers(page) -> list[DoorMark]:
    doors = []
    for c in page.curves:
        if not (c.get("fill") and _in_plan(c) and _color(c.get("non_stroking_color")) == DOOR_MARKER_FILL):
            continue
        if c["width"] > 3 or c["height"] > 3:
            continue
        tri = flatten_path(c["path"])
        if len(tri) != 3:
            continue
        # The tip is the vertex farthest from the midpoint of the other two.
        best = None
        for i in range(3):
            a, b = tri[(i + 1) % 3], tri[(i + 2) % 3]
            base = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
            d = math.dist(tri[i], base)
            if best is None or d > best[0]:
                best = (d, tri[i], base)
        _, tip, base = best
        center = (sum(p[0] for p in tri) / 3, sum(p[1] for p in tri) / 3)
        doors.append(DoorMark(pos=center, dir_deg=math.degrees(math.atan2(tip[1] - base[1], tip[0] - base[0]))))
    return doors


def _exterior_doors(page) -> list[DoorMark]:
    """Exterior openings are drawn as pairs of short parallel jamb lines across the outline."""
    jambs = [l for l in page.lines
             if _in_plan(l) and _color(l.get("stroking_color")) == OUTLINE_STROKE
             and 3 <= math.dist((l["x0"], l["top"]), (l["x1"], l["bottom"])) <= 6]
    used: set[int] = set()
    doors = []
    for i, a in enumerate(jambs):
        if i in used:
            continue
        a_mid = ((a["x0"] + a["x1"]) / 2, (a["top"] + a["bottom"]) / 2)
        a_horizontal = abs(a["x1"] - a["x0"]) > abs(a["bottom"] - a["top"])
        for j in range(i + 1, len(jambs)):
            b = jambs[j]
            if j in used or (abs(b["x1"] - b["x0"]) > abs(b["bottom"] - b["top"])) != a_horizontal:
                continue
            b_mid = ((b["x0"] + b["x1"]) / 2, (b["top"] + b["bottom"]) / 2)
            along = abs(b_mid[1] - a_mid[1]) if a_horizontal else abs(b_mid[0] - a_mid[0])
            across = abs(b_mid[0] - a_mid[0]) if a_horizontal else abs(b_mid[1] - a_mid[1])
            if 8 <= along <= 14 and across < 1.5:
                used.update((i, j))
                # Jambs are horizontal -> the wall (and the opening) runs vertically.
                doors.append(DoorMark(pos=((a_mid[0] + b_mid[0]) / 2, (a_mid[1] + b_mid[1]) / 2),
                                      dir_deg=90.0 if a_horizontal else 0.0, exterior=True, width_pt=along))
                break
    return doors


def _fixtures(page, words: list[dict]) -> list[Fixture]:
    fixtures = []
    for c in page.curves:
        if not _in_plan(c):
            continue
        color_fill = _color(c.get("non_stroking_color")) if c.get("fill") else None
        color_stroke = _color(c.get("stroking_color")) if c.get("stroke") else None
        if color_fill == STAIR_FILL and c["width"] < 20:
            fixtures.append(Fixture("stair", flatten_path(c["path"])))
        elif color_stroke == RING_STROKE and not c.get("fill") and c["linewidth"] > 5:
            fixtures.append(Fixture("ring_seat", _stroke_band(flatten_path(c["path"]), c["linewidth"])))
    for w in words:
        if w["text"] == "E" and w["x0"] > PLAN_MIN_X:
            x, y = _center(w)
            fixtures.append(Fixture("elevator", [(x - 2, y - 2), (x + 2, y - 2), (x + 2, y + 2), (x - 2, y + 2)]))
    return fixtures


def _stroke_band(line: list[Pt], width: float) -> list[Pt]:
    """Outline polygon of a thick stroked polyline (offset both sides, joined)."""
    half = width / 2
    left, right = [], []
    for i, p in enumerate(line):
        a = line[max(i - 1, 0)]
        b = line[min(i + 1, len(line) - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        n = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / n * half, dx / n * half
        left.append((p[0] + nx, p[1] + ny))
        right.append((p[0] - nx, p[1] - ny))
    return left + right[::-1]


def extract_plan(pdf: Path) -> Plan:
    page = pdfplumber.open(pdf).pages[0]
    plan = Plan(outline=_outline(page))
    words = [w for w in page.extract_words() if _in_plan(w) and w["text"] != "E"]
    all_words = page.extract_words()

    shapes = _room_shapes(page)
    # Assign each word to the smallest room shape that contains its center.
    by_shape: dict[int, list[dict]] = {}
    free_words = []
    for w in words:
        c = _center(w)
        containing = [i for i, (_, poly) in enumerate(shapes) if point_in_polygon(c, poly)]
        if containing:
            by_shape.setdefault(min(containing, key=lambda i: _area(shapes[i][1])), []).append(w)
        elif point_in_polygon(c, plan.outline, margin=2.0):
            free_words.append(w)
    for i, (category, poly) in enumerate(shapes):
        plan.rooms.append(Room(name=_join_words(by_shape.get(i, [])), category=category, polygon=poly))

    for group in _cluster_open_labels(free_words):
        xs = [_center(w)[0] for w in group]
        ys = [_center(w)[1] for w in group]
        plan.labels.append(Label(_join_words(group), (sum(xs) / len(xs), sum(ys) / len(ys))))
    for room in plan.rooms:
        if room.name:
            xs = [p[0] for p in room.polygon]
            ys = [p[1] for p in room.polygon]
            plan.labels.append(Label(room.name, (sum(xs) / len(xs), sum(ys) / len(ys))))

    plan.doors = _door_markers(page) + _exterior_doors(page)
    plan.fixtures = _fixtures(page, all_words)
    plan.partitions = [((l["x0"], l["top"]), (l["x1"], l["bottom"])) for l in page.lines
                       if _in_plan(l) and _color(l.get("stroking_color")) == PARTITION_STROKE and l["linewidth"] > 0.5]
    return plan
