import pytest

from tools.cuc_layout import sources
from tools.cuc_layout.extract import extract_plan, point_in_polygon


@pytest.fixture(scope="module")
def plan():
    return extract_plan(sources.pdf_path())


def _bbox(poly):
    xs = [p[0] for p in poly]
    ys = [p[1] for p in poly]
    return min(xs), min(ys), max(xs), max(ys)


def test_outline(plan):
    x0, y0, x1, y1 = _bbox(plan.outline)
    assert x1 - x0 == pytest.approx(337, abs=3)
    assert y1 - y0 == pytest.approx(517, abs=3)
    assert plan.outline[0] != plan.outline[-1], "outline is stored open (no repeated first point)"


ROOMS = [
    "McConomy Auditorium", "Wiegand Gym", "Connan Room", "Studio Theater", "University Store",
    "Information Desk", "Swimming Pool", "Entropy+", "Fitness Center", "Wright-Rogal Chapel",
    "Conference Room 151", "Athletics Offices",
]
OPEN_LABELS = ["Kirr Commons", "Wean Commons", "Lee Lobby"]


def test_named_rooms(plan):
    names = {r.name for r in plan.rooms}
    for name in ROOMS:
        assert name in names, f"missing room {name!r}; have {sorted(names)}"
    for room in plan.rooms:
        assert len(room.polygon) >= 3
    labels = {l.text for l in plan.labels}
    for name in OPEN_LABELS:
        assert name in labels, f"missing open-area label {name!r}"


def test_rotated_labels(plan):
    names = {r.name for r in plan.rooms}
    assert "Athletics Offices" in names
    assert "Information Desk" in names
    assert "Media Tech" in names


def test_categories(plan):
    by_name = {r.name: r.category for r in plan.rooms}
    assert by_name["Wiegand Gym"] == "fitness"
    assert by_name["McConomy Auditorium"] == "meeting"
    assert by_name["University Store"] == "store"
    assert by_name["Entropy+"] == "dining"


def test_curved_wall_flattened(plan):
    mcconomy = next(r for r in plan.rooms if r.name == "McConomy Auditorium")
    # The front of the auditorium is a curve bulging down to y≈373; flattening adds points.
    assert len(mcconomy.polygon) >= 12
    assert max(p[1] for p in mcconomy.polygon) == pytest.approx(373.0, abs=0.5)


def test_doors(plan):
    assert len(plan.doors) >= 40
    for door in plan.doors:
        # Entrance arrows sit just outside the building (some inside entrance recesses), pointing in.
        assert point_in_polygon(door.pos, plan.outline, margin=14.0), door
    exterior = [d for d in plan.doors if d.exterior]
    assert len(exterior) >= 10
    for door in exterior:
        assert 8.0 <= door.width_pt <= 14.0


def test_legend_and_other_floor_excluded(plan):
    for room in plan.rooms:
        cx = sum(p[0] for p in room.polygon) / len(room.polygon)
        cy = sum(p[1] for p in room.polygon) / len(room.polygon)
        assert cx > 420, f"{room.name} is on the 3rd-floor half of the page"
        assert not (428 <= cx <= 527 and 428 <= cy <= 591), f"{room.name} is a legend swatch"


def test_kirr_ring_fixture(plan):
    rings = [f for f in plan.fixtures if f.kind == "ring_seat"]
    assert len(rings) == 1
    x0, y0, x1, y1 = _bbox(rings[0].polygon)
    assert x1 - x0 == pytest.approx(57.8 + 6.7, abs=1.5)


def test_partitions(plan):
    # Two thin gray lines close the back-of-house stretch of the corridor west of McConomy.
    assert len(plan.partitions) == 2
    ys = sorted(round(a[1]) for a, b in plan.partitions)
    assert ys == [293, 357]
