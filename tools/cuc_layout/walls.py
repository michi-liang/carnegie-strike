"""Turn space polygons and the building outline (meters) into merged wall segments with door gaps.

The PDF draws every room as a separate filled shape, with a small white gap where the real
wall is. So two neighbouring rooms give two parallel edges ~0.3 m apart. Edges that are
parallel, within MERGE_TOLERANCE_M of each other and overlapping become one wall on their
averaged line. Edges along the outline snap onto the exterior wall.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field

Pt = tuple[float, float]

MERGE_TOLERANCE_M = 0.45      # PDF wall gaps are ~1 pt ≈ 0.3 m
PARALLEL_TOLERANCE_DEG = 3.0
TOUCH_GAP_M = 0.45          # bridges the gap a dividing wall leaves between collinear room edges
INTERIOR_THICKNESS_M = 0.2
EXTERIOR_THICKNESS_M = 0.3
DOOR_SNAP_M = 1.0
MIN_WALL_M = 0.05


@dataclass
class Space:
    id: str
    category: str
    polygon: list[Pt]
    ceiling_h: float
    enclosed: bool = True
    floor_y: float = 0.0


@dataclass
class Door:
    id: str
    pos: Pt
    axis_deg: float              # direction of the wall the door sits in
    width: float
    spaces: list[str]
    exterior: bool
    locked: bool
    source: str


@dataclass
class Wall:
    a: Pt
    b: Pt
    thickness: float
    height: float
    exterior: bool
    bottom: float = 0.0          # lowest floor on either side (sunken spaces pull walls down)


@dataclass
class _Line:
    direction: Pt                # unit, canonical sign
    offset: float                # n · p for points on the line
    t0: float
    t1: float
    exterior: bool
    weight: float
    gaps: list[tuple[float, float]] = field(default_factory=list)

    @property
    def normal(self) -> Pt:
        return (-self.direction[1], self.direction[0])

    def point(self, t: float) -> Pt:
        n = self.normal
        return (self.direction[0] * t + n[0] * self.offset, self.direction[1] * t + n[1] * self.offset)


def _edge_line(a: Pt, b: Pt, exterior: bool) -> _Line | None:
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    if length < MIN_WALL_M:
        return None
    d = (dx / length, dy / length)
    if d[0] < -1e-9 or (abs(d[0]) <= 1e-9 and d[1] < 0):
        d = (-d[0], -d[1])
    n = (-d[1], d[0])
    ta, tb = a[0] * d[0] + a[1] * d[1], b[0] * d[0] + b[1] * d[1]
    return _Line(d, a[0] * n[0] + a[1] * n[1], min(ta, tb), max(ta, tb), exterior, length)


def _mergeable(p: _Line, q: _Line) -> bool:
    cross = p.direction[0] * q.direction[1] - p.direction[1] * q.direction[0]
    if abs(math.degrees(math.asin(max(-1.0, min(1.0, cross))))) > PARALLEL_TOLERANCE_DEG:
        return False
    if abs(p.offset - q.offset) > MERGE_TOLERANCE_M:
        return False
    return q.t0 <= p.t1 + TOUCH_GAP_M and p.t0 <= q.t1 + TOUCH_GAP_M


def _merge(p: _Line, q: _Line) -> _Line:
    if p.exterior != q.exterior:
        keep = p if p.exterior else q
        offset = keep.offset
    else:
        offset = (p.offset * p.weight + q.offset * q.weight) / (p.weight + q.weight)
    return _Line(p.direction, offset, min(p.t0, q.t0), max(p.t1, q.t1), p.exterior or q.exterior, p.weight + q.weight)


def _merge_all(lines: list[_Line]) -> list[_Line]:
    merged = list(lines)
    changed = True
    while changed:
        changed = False
        out: list[_Line] = []
        for line in merged:
            for i, existing in enumerate(out):
                if _mergeable(existing, line):
                    out[i] = _merge(existing, line)
                    changed = True
                    break
            else:
                out.append(line)
        merged = out
    return merged


def point_in_polygon(pt: Pt, poly: list[Pt]) -> bool:
    x, y = pt
    inside = False
    for i in range(len(poly)):
        (x1, y1), (x2, y2) = poly[i], poly[(i + 1) % len(poly)]
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            inside = not inside
    return inside


def floor_at(pt: Pt, spaces: list[Space]) -> float:
    for space in spaces:
        if point_in_polygon(pt, space.polygon):
            return space.floor_y
    return 0.0


def _wall_bottom(line: _Line, t0: float, t1: float, spaces: list[Space]) -> float:
    n = line.normal
    lowest = 0.0
    steps = max(2, int((t1 - t0) / 2.0) + 2)
    for i in range(steps):
        p = line.point(t0 + (t1 - t0) * (i + 0.5) / steps)
        for side in (-0.5, 0.5):
            lowest = min(lowest, floor_at((p[0] + n[0] * side, p[1] + n[1] * side), spaces))
    return lowest


def ceiling_at(pt: Pt, spaces: list[Space], corridor_ceiling_h: float) -> float:
    for space in spaces:
        if point_in_polygon(pt, space.polygon):
            return space.ceiling_h
    return corridor_ceiling_h


def _wall_height(line: _Line, t0: float, t1: float, spaces: list[Space], corridor_ceiling_h: float) -> float:
    n = line.normal
    best = 0.0
    steps = max(2, int((t1 - t0) / 2.0) + 2)
    for i in range(steps):
        t = t0 + (t1 - t0) * (i + 0.5) / steps
        p = line.point(t)
        for side in (-0.5, 0.5):
            q = (p[0] + n[0] * side, p[1] + n[1] * side)
            best = max(best, ceiling_at(q, spaces, corridor_ceiling_h))
    return best


JOINT_SNAP_M = 0.6
MIN_DOOR_WALL_M = 1.5


def merge_lines(outline_m: list[Pt], spaces: list[Space], partitions: list[tuple[Pt, Pt]] | None = None) -> list[_Line]:
    lines: list[_Line] = []
    for a, b in partitions or []:
        line = _edge_line(a, b, exterior=False)
        if line:
            lines.append(line)
    for i in range(len(outline_m)):
        line = _edge_line(outline_m[i], outline_m[(i + 1) % len(outline_m)], exterior=True)
        if line:
            lines.append(line)
    for space in spaces:
        if not space.enclosed:
            continue
        poly = space.polygon
        for i in range(len(poly)):
            line = _edge_line(poly[i], poly[(i + 1) % len(poly)], exterior=False)
            if line:
                lines.append(line)
    merged = _merge_all(lines)
    _close_joints(merged)
    return merged


def _thickness(line: _Line) -> float:
    return EXTERIOR_THICKNESS_M if line.exterior else INTERIOR_THICKNESS_M


def _close_joints(lines: list[_Line]) -> None:
    """Averaging merged lines leaves perpendicular walls ending short of each other (the PDF draws
    each room's own edge). Extend or trim every line end that is near a crossing wall so it
    reaches that wall's far face."""
    updates = []
    ends = [(line, line.point(line.t0)) for line in lines] + [(line, line.point(line.t1)) for line in lines]
    for line in lines:
        n = line.normal
        for which in ("t0", "t1"):
            t_end = getattr(line, which)
            end = line.point(t_end)
            # Connected to another wall's end (a polyline vertex): only a real corner (not the next
            # facet of a curve) is considered, so curves stay intact.
            connected = [other for other, p in ends if other is not line and math.dist(end, p) < 0.02]
            best = None
            for other in (connected or lines):
                if other is line:
                    continue
                on = other.normal
                denom = on[0] * line.direction[0] + on[1] * line.direction[1]
                if abs(denom) < 0.5:  # roughly parallel: not a joint
                    continue
                dist = abs(end[0] * on[0] + end[1] * on[1] - other.offset)
                along = end[0] * other.direction[0] + end[1] * other.direction[1]
                if dist > JOINT_SNAP_M or not (other.t0 - JOINT_SNAP_M <= along <= other.t1 + JOINT_SNAP_M):
                    continue
                t_hit = (other.offset - line.offset * (on[0] * n[0] + on[1] * n[1])) / denom
                reach = _thickness(other) * 0.5 / abs(denom)
                new_t = t_hit + reach if which == "t1" else t_hit - reach
                if connected:
                    if best is None or dist < best[0]:
                        best = (dist, new_t)
                else:
                    # Free end: only extend, and reach the farthest wall in range so doubled
                    # walls (two drawn edges a few tenths apart) leave no slot.
                    extension = new_t - t_end if which == "t1" else t_end - new_t
                    if 0.0 < extension <= JOINT_SNAP_M + 0.15 and (best is None or extension > best[0]):
                        best = (extension, new_t)
            if best:
                updates.append((line, which, best[1]))
    for line, which, value in updates:
        setattr(line, which, value)


def snap_doors(doors: list[Door], lines: list[_Line]) -> None:
    """Move each door onto the nearest wall line within DOOR_SNAP_M and align it with that wall.
    (The PDF's door markers are near-equilateral triangles, so their own direction is unreliable.)"""
    for door in doors:
        best = None
        for line in lines:
            n = line.normal
            dist = abs(door.pos[0] * n[0] + door.pos[1] * n[1] - line.offset)
            t = door.pos[0] * line.direction[0] + door.pos[1] * line.direction[1]
            long_enough = line.t1 - line.t0 >= MIN_DOOR_WALL_M  # skip short facets of curved walls
            if long_enough and dist <= DOOR_SNAP_M and line.t0 - 0.1 <= t <= line.t1 + 0.1 \
                    and (best is None or dist < best[0]):
                best = (dist, line, t)
        if best:
            _, line, t = best
            door.pos = line.point(t)
            door.axis_deg = math.degrees(math.atan2(line.direction[1], line.direction[0]))
            door._line = line  # type: ignore[attr-defined]


def cut_walls(lines: list[_Line], doors: list[Door], spaces: list[Space], corridor_ceiling_h: float) -> list[Wall]:
    for line in lines:
        line.gaps = []
    for door in doors:
        line = getattr(door, "_line", None)
        if line is not None:
            t = door.pos[0] * line.direction[0] + door.pos[1] * line.direction[1]
            line.gaps.append((t - door.width / 2, t + door.width / 2))
    walls: list[Wall] = []
    for line in lines:
        pieces = [(line.t0, line.t1)]
        for g0, g1 in sorted(line.gaps):
            nxt = []
            for p0, p1 in pieces:
                if g1 <= p0 or g0 >= p1:
                    nxt.append((p0, p1))
                    continue
                if g0 - p0 >= MIN_WALL_M:
                    nxt.append((p0, g0))
                if p1 - g1 >= MIN_WALL_M:
                    nxt.append((g1, p1))
            pieces = nxt
        for p0, p1 in pieces:
            walls.append(Wall(a=line.point(p0), b=line.point(p1), thickness=_thickness(line),
                              height=_wall_height(line, p0, p1, spaces, corridor_ceiling_h),
                              exterior=line.exterior,
                              bottom=_wall_bottom(line, p0, p1, spaces)))
    return walls


def build_walls(outline_m: list[Pt], spaces: list[Space], doors: list[Door], corridor_ceiling_h: float,
                partitions: list[tuple[Pt, Pt]] | None = None) -> list[Wall]:
    lines = merge_lines(outline_m, spaces, partitions)
    snap_doors(doors, lines)
    return cut_walls(lines, doors, spaces, corridor_ceiling_h)
