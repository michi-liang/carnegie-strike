import math

import pytest

from tools.cuc_layout import sources
from tools.cuc_layout.extract import extract_plan
from tools.cuc_layout.fit import fit_outline, fit_polygons, latlon_to_local


def _notched_rect():
    # A 100 x 60 plan-point shape with a notch so its orientation is unambiguous (y down).
    return [(0, 0), (100, 0), (100, 60), (40, 60), (40, 45), (20, 45), (20, 60), (0, 60)]


def test_synthetic_recovers():
    plan = _notched_rect()
    scale, theta, offset = 0.3, math.radians(16), (12.0, -7.0)
    world = []
    for x, y in plan:
        px, py = x, -y  # plan y is down; the world is y-up
        world.append((scale * (px * math.cos(theta) - py * math.sin(theta)) + offset[0],
                      scale * (px * math.sin(theta) + py * math.cos(theta)) + offset[1]))
    fit = fit_polygons(plan, world)
    assert fit.scale_m_per_pt == pytest.approx(scale, rel=1e-3)
    assert fit.rotation_deg == pytest.approx(16.0, abs=0.05)
    assert not fit.mirrored
    assert fit.mean_error_m < 0.01  # ICP on 0.5 m samples; 1 cm is far below map precision
    # Layout frame keeps plan orientation: plan right = +x, plan down = +z, centered on the bbox.
    assert fit.to_meters((50, 30)) == pytest.approx((0.0, 0.0), abs=1e-6)
    assert fit.to_meters((100, 30)) == pytest.approx((15.0, 0.0), abs=0.01)
    assert fit.to_meters((50, 60)) == pytest.approx((0.0, 9.0), abs=0.01)


@pytest.fixture(scope="module")
def real_fit():
    plan = extract_plan(sources.pdf_path())
    return fit_outline(plan.outline, sources.osm_outline_latlon())


def test_real_fit_error(real_fit):
    # OSM traces the roof (overhangs, bays); the PDF shows ground-floor walls. Approved check
    # (2026-12-12): the outline fit only has to stay this good; scale is verified by the courts.
    print(f"fit mean {real_fit.mean_error_m:.2f} m, median {real_fit.median_error_m:.2f} m, max {real_fit.max_error_m:.2f} m, "
          f"scale {real_fit.scale_m_per_pt:.4f} m/pt, rot {real_fit.rotation_deg:.1f}, mirrored {real_fit.mirrored}")
    assert real_fit.mean_error_m <= 2.0
    assert real_fit.median_error_m <= 2.0


STANDARD_COURT_WIDTH_M = {"Squash Court": 6.40, "Racquetball Court": 6.10}


def _court_widths(real_fit):
    plan = extract_plan(sources.pdf_path())
    out = []
    for room in plan.rooms:
        if room.name in STANDARD_COURT_WIDTH_M:
            xs = [p[0] for p in room.polygon]
            ys = [p[1] for p in room.polygon]
            width_m = min(max(xs) - min(xs), max(ys) - min(ys)) * real_fit.scale_m_per_pt
            out.append((room.name, width_m, STANDARD_COURT_WIDTH_M[room.name]))
    return out


def test_scale_matches_standard_courts(real_fit):
    """Courts have regulation widths, so they verify the scale. The map draws each edge to about
    ±0.5 pt (±0.15 m), so a single court can be off ~0.3 m. Require each court within 0.35 m
    and the average of all courts within 3 %."""
    courts = _court_widths(real_fit)
    assert len(courts) == 3
    for name, width_m, standard in courts:
        print(f"{name}: {width_m:.2f} m (standard {standard:.2f} m)")
        assert abs(width_m - standard) <= 0.35, f"{name} width {width_m:.2f} m"
    mean_ratio = sum(w / s for _, w, s in courts) / len(courts)
    assert mean_ratio == pytest.approx(1.0, abs=0.03)


def test_orientation_unambiguous(real_fit):
    assert real_fit.mean_error_m <= 0.5 * real_fit.runner_up_error_m
    assert 0.15 <= real_fit.scale_m_per_pt <= 0.45


def test_north_is_unit(real_fit):
    nx, nz = real_fit.north_dir
    assert math.hypot(nx, nz) == pytest.approx(1.0)


def test_latlon_to_local_scale():
    pts = latlon_to_local([(40.0, -80.0), (40.001, -80.0)], origin=(40.0, -80.0))
    assert pts[1][1] == pytest.approx(111.0, abs=0.5)
