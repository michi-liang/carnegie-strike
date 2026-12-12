import math

import pytest

from tools.cuc_layout import sources
from tools.cuc_layout.build_layout import build_layout
from tools.cuc_layout.fit import latlon_to_local


@pytest.fixture(scope="module")
def layout():
    return build_layout()


def _area(poly):
    return abs(sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1]
                   for i in range(len(poly)))) / 2


def _all_points(layout):
    yield from layout["outline"]
    for s in layout["spaces"]:
        yield from s["polygon"]
    for d in layout["doors"]:
        yield d["pos"]
    for w in layout["walls"]:
        yield w["a"]
        yield w["b"]


def test_layout_schema(layout):
    for key in ("version", "units", "frame", "north_dir", "fit", "outline", "spaces", "doors", "walls",
                "fixtures", "labels", "overrides_applied", "corridor_ceiling_h"):
        assert key in layout, key
    xs = [p[0] for p in layout["outline"]]
    zs = [p[1] for p in layout["outline"]]
    for x, z in _all_points(layout):
        assert math.isfinite(x) and math.isfinite(z)
        assert min(xs) - 1 <= x <= max(xs) + 1 and min(zs) - 1 <= z <= max(zs) + 1
    for s in layout["spaces"]:
        assert s["source"], s["id"]
        for key in ("id", "name", "category", "polygon", "floor_y", "ceiling_h", "playable", "enclosed"):
            assert key in s
    assert layout["overrides_applied"]
    assert len({s["id"] for s in layout["spaces"]}) == len(layout["spaces"])


def test_known_dimensions(layout):
    spaces = {s["id"]: s for s in layout["spaces"]}
    assert 400 <= _area(spaces["mcconomy_auditorium"]["polygon"]) <= 1000
    gym = spaces["wiegand_gym"]["polygon"]
    w = max(p[0] for p in gym) - min(p[0] for p in gym)
    h = max(p[1] for p in gym) - min(p[1] for p in gym)
    assert min(w, h) >= 28.0
    osm = sources.osm_outline_latlon()
    osm_m = latlon_to_local(osm, osm[0])[:-1]
    assert _area(layout["outline"]) == pytest.approx(_area(osm_m), rel=0.08)


def test_locked_doors(layout):
    playable = {s["id"] for s in layout["spaces"] if s["playable"]} | {"corridor"}
    for door in layout["doors"]:
        if door["exterior"] or any(sid not in playable for sid in door["spaces"]):
            assert door["locked"], door
        else:
            assert not door["locked"], door


def test_playable_spaces_have_open_doors(layout):
    for sid in ("mcconomy_auditorium", "connan_room", "wiegand_gym", "university_store"):
        assert any(sid in d["spaces"] and not d["locked"] for d in layout["doors"]), sid


def test_walls_are_tall_enough(layout):
    for w in layout["walls"]:
        assert w["height"] >= layout["corridor_ceiling_h"]


def test_spaces_are_inside_the_building(layout):
    from tools.cuc_layout.walls import point_in_polygon
    for s in layout["spaces"]:
        if not s["enclosed"]:
            continue
        inside = sum(point_in_polygon(p, layout["outline"]) or _near_outline(p, layout["outline"]) for p in s["polygon"])
        assert inside >= len(s["polygon"]) * 0.5, f"{s['id']} lies outside the building"


def _near_outline(p, outline, tol=0.6):
    for i in range(len(outline)):
        a, b = outline[i], outline[(i + 1) % len(outline)]
        dx, dz = b[0] - a[0], b[1] - a[1]
        L2 = dx * dx + dz * dz or 1e-12
        t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / L2))
        if math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dz) <= tol:
            return True
    return False


def test_mcconomy_is_a_sunken_bowl_with_back_entrances(layout):
    mcc = next(s for s in layout["spaces"] if s["id"] == "mcconomy_auditorium")
    assert mcc["floor_y"] == pytest.approx(-3.0)
    doors = [d for d in layout["doors"] if "mcconomy_auditorium" in d["spaces"] and not d["locked"]]
    # East stage door + the two back-corner entrances from CMU's seating diagram.
    assert len(doors) >= 3
    zs = sorted(d["pos"][1] for d in doors)
    assert zs[-1] > 18 and zs[-2] > 18, "two entrances at the back (+z) corners"
    for w in layout["walls"]:
        assert "bottom" in w


def _dist_to_line(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    L = math.hypot(dx, dz)
    return abs((p[0] - a[0]) * dz - (p[1] - a[1]) * dx) / L


def test_doors_sit_on_their_walls(layout):
    walls = layout["walls"]
    for d in layout["doors"]:
        axis = math.radians(d["axis_deg"])
        dirv = (math.cos(axis), math.sin(axis))
        on_line = [w for w in walls
                   if _dist_to_line(d["pos"], w["a"], w["b"]) < 0.02
                   and abs(abs((w["b"][0] - w["a"][0]) * dirv[1] - (w["b"][1] - w["a"][1]) * dirv[0])) < 1e-3 * math.dist(w["a"], w["b"])]
        assert on_line, f"{d['id']} at {d['pos']} axis {d['axis_deg']} is not on a wall line"


def test_interior_doors_know_both_sides(layout):
    for d in layout["doors"]:
        if not d["exterior"]:
            assert len(d["spaces"]) == 2, d


def test_wall_ends_meet_neighbouring_walls(layout):
    walls = layout["walls"]
    door_edges = []
    for d in layout["doors"]:
        a = math.radians(d["axis_deg"])
        for s in (-1, 1):
            door_edges.append((d["pos"][0] + s * math.cos(a) * d["width"] / 2, d["pos"][1] + s * math.sin(a) * d["width"] / 2))
    for w in walls:
        if math.dist(w["a"], w["b"]) < 0.5:
            continue  # facets of curved walls
        for end, start in ((w["a"], w["b"]), (w["b"], w["a"])):
            if any(math.dist(end, e) < 0.05 for e in door_edges):
                continue  # the edge of a door opening, not a joint
            if any(o is not w and (math.dist(end, o["a"]) < 0.02 or math.dist(end, o["b"]) < 0.02) for o in walls):
                continue  # joined end-to-end with another wall (facets of a curve)
            for o in walls:
                if o is w:
                    continue
                d1 = (w["b"][0] - w["a"][0], w["b"][1] - w["a"][1])
                d2 = (o["b"][0] - o["a"][0], o["b"][1] - o["a"][1])
                cross = abs(d1[0] * d2[1] - d1[1] * d2[0]) / (math.hypot(*d1) * math.hypot(*d2))
                if cross < 0.5:
                    continue
                L2 = d2[0] ** 2 + d2[1] ** 2
                t = ((end[0] - o["a"][0]) * d2[0] + (end[1] - o["a"][1]) * d2[1]) / L2
                if not (-0.05 <= t <= 1.05):
                    continue
                gap = _dist_to_line(end, o["a"], o["b"])
                # Only an end that stops SHORT of the other wall leaks (overshooting stubs are cosmetic).
                def side(p):
                    return (p[0] - o["a"][0]) * d2[1] - (p[1] - o["a"][1]) * d2[0]
                if side(start) * side(end) <= 0:
                    continue  # the wall crosses the other one (overshoot), so no gap
                # A closed joint ends on or past the other wall's face (≤ 0.15 m from its center line);
                # 0.2 allows a few cm between facets of curved exterior walls.
                assert not (0.2 < gap < 0.6), f"wall end {end} stops {gap:.2f} m short of a wall"
