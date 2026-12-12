import pytest

from tools.cuc_layout.walls import Door, Space, build_walls


def _square(x0, z0, size):
    return [(x0, z0), (x0 + size, z0), (x0 + size, z0 + size), (x0, z0 + size)]


def _total_length(walls):
    return sum(((w.b[0] - w.a[0]) ** 2 + (w.b[1] - w.a[1]) ** 2) ** 0.5 for w in walls)


def test_shared_edge_merged():
    # Two 10 m squares side by side, drawn with a 0.3 m gap (as the PDF draws wall gaps).
    spaces = [Space("a", "meeting", _square(0, 0, 10), 4.0), Space("b", "meeting", _square(10.3, 0, 10), 4.0)]
    walls = build_walls([], spaces, [], corridor_ceiling_h=4.0)
    # top (merged), bottom (merged), left, shared middle, right
    assert len(walls) == 5
    middle = [w for w in walls if abs(w.a[0] - w.b[0]) < 1e-6 and 9 < w.a[0] < 11]
    assert len(middle) == 1
    assert middle[0].a[0] == pytest.approx(10.15, abs=0.01)


def test_door_gap():
    spaces = [Space("a", "meeting", _square(0, 0, 10), 4.0)]
    door = Door("d000", (5.0, 0.0), 0.0, 1.8, ["a"], exterior=False, locked=False, source="test")
    walls = build_walls([], spaces, [door], corridor_ceiling_h=4.0)
    top = [w for w in walls if abs(w.a[1]) < 1e-6 and abs(w.b[1]) < 1e-6]
    assert len(top) == 2
    # Corners close onto the side walls' far faces (+0.1 m at each end), minus the 1.8 m door.
    assert _total_length(top) == pytest.approx(10.2 - 1.8, abs=1e-6)
    xs = sorted([top[0].a[0], top[0].b[0], top[1].a[0], top[1].b[0]])
    assert xs[1] == pytest.approx(4.1) and xs[2] == pytest.approx(5.9)


def test_height_max_side():
    spaces = [Space("gym", "fitness", _square(0, 0, 10), 9.0)]
    walls = build_walls([], spaces, [], corridor_ceiling_h=4.0)
    assert all(w.height == pytest.approx(9.0) for w in walls)


def test_exterior_thickness_and_merge():
    outline = _square(0, 0, 20)
    spaces = [Space("a", "meeting", _square(0.15, 0.15, 5), 4.0)]  # touches the outline corner
    walls = build_walls(outline, spaces, [], corridor_ceiling_h=4.0)
    exterior = [w for w in walls if w.exterior]
    assert len(exterior) == 4
    assert all(w.thickness == pytest.approx(0.3) for w in exterior)
    assert all(w.thickness == pytest.approx(0.2) for w in walls if not w.exterior)
    assert len(walls) == 6  # 4 exterior + the room's 2 inner sides


def test_open_space_has_no_walls():
    spaces = [Space("kirr", "commons", _square(2, 2, 5), 15.0, enclosed=False)]
    assert build_walls([], spaces, [], corridor_ceiling_h=4.0) == []


def test_partition_segments_become_walls():
    walls = build_walls([], [], [], corridor_ceiling_h=4.0, partitions=[((0.0, 5.0), (3.0, 5.0))])
    assert len(walls) == 1
    assert walls[0].height == pytest.approx(4.0)
    assert not walls[0].exterior


def test_wall_bottom_follows_sunken_space():
    spaces = [Space("pit", "meeting", _square(0, 0, 10), 8.0, floor_y=-3.0)]
    walls = build_walls([], spaces, [], corridor_ceiling_h=4.0)
    assert all(w.bottom == pytest.approx(-3.0) for w in walls)
    assert all(w.height == pytest.approx(8.0) for w in walls)


def test_door_snaps_onto_its_wall():
    # A marker 0.3 m off the wall with a bogus diagonal axis ends up on the wall, aligned with it.
    spaces = [Space("a", "meeting", _square(0, 0, 10), 4.0)]
    door = Door("d000", (5.0, 0.3), 60.0, 1.8, ["a"], exterior=False, locked=True, source="test")
    build_walls([], spaces, [door], corridor_ceiling_h=4.0)
    assert door.pos == pytest.approx((5.0, 0.0), abs=1e-6)
    assert door.axis_deg % 180 == pytest.approx(0.0, abs=1e-6)


def test_wall_joint_closes():
    # Two rooms drawn with a 0.3 m gap at the corner: the perpendicular wall must reach the other wall's far face.
    spaces = [Space("a", "meeting", [(0, 0), (10, 0), (10, -5), (0, -5)], 4.0),
              Space("b", "meeting", [(10.3, 0.3), (15, 0.3), (15, 5), (10.3, 5)], 4.0)]
    walls = build_walls([], spaces, [], corridor_ceiling_h=4.0)
    vertical = [w for w in walls if abs(w.a[0] - w.b[0]) < 1e-6 and 10 < w.a[0] < 11]
    horizontal = [w for w in walls if abs(w.a[1] - w.b[1]) < 1e-6 and -0.5 < w.a[1] < 0.5]
    assert vertical and horizontal
    assert min(min(w.a[1], w.b[1]) for w in vertical) <= min(w.a[1] for w in horizontal) - 0.09
    assert max(max(w.a[0], w.b[0]) for w in horizontal) >= vertical[0].a[0] + 0.09
