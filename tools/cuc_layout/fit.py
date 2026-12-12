"""Fit the floor-plan outline (PDF points, y down) to the OSM building footprint (meters).

The fit is a similarity transform (uniform scale + rotation + translation, optionally
mirrored), found by ICP from 8 starting orientations. The result converts plan points into
the layout frame: plan-aligned meters, +x = plan right, +z = plan down, origin at the
outline's bounding-box center. Real-world orientation is kept separately as `north_dir`.
"""
from __future__ import annotations

import math
from dataclasses import dataclass

import numpy as np

EARTH_M_PER_DEG_LAT = 111_320.0
SAMPLE_STEP_M = 0.5


def latlon_to_local(latlon: list[tuple[float, float]], origin: tuple[float, float]) -> list[tuple[float, float]]:
    """Equirectangular projection around origin: (east m, north m)."""
    lat0, lon0 = origin
    kx = EARTH_M_PER_DEG_LAT * math.cos(math.radians(lat0))
    return [((lon - lon0) * kx, (lat - lat0) * EARTH_M_PER_DEG_LAT) for lat, lon in latlon]


@dataclass
class Fit:
    scale_m_per_pt: float
    rotation_deg: float
    mirrored: bool
    mean_error_m: float
    median_error_m: float
    max_error_m: float
    runner_up_error_m: float
    north_dir: tuple[float, float]   # unit vector toward true north in the layout (x, z) frame
    plan_center: tuple[float, float]

    def to_meters(self, pt: tuple[float, float]) -> tuple[float, float]:
        x = (pt[0] - self.plan_center[0]) * self.scale_m_per_pt
        z = (pt[1] - self.plan_center[1]) * self.scale_m_per_pt
        return (-x if self.mirrored else x, z)


def _sample(poly: np.ndarray, step: float) -> np.ndarray:
    out = []
    closed = np.vstack([poly, poly[:1]])
    for a, b in zip(closed[:-1], closed[1:]):
        n = max(1, int(math.ceil(np.linalg.norm(b - a) / step)))
        for i in range(n):
            out.append(a + (b - a) * (i / n))
    return np.array(out)


def _point_to_polyline(points: np.ndarray, poly: np.ndarray) -> np.ndarray:
    a = poly
    b = np.roll(poly, -1, axis=0)
    ab = b - a
    ap = points[:, None, :] - a[None, :, :]
    t = np.clip((ap * ab).sum(-1) / np.maximum((ab * ab).sum(-1), 1e-12), 0, 1)
    closest = a[None] + t[..., None] * ab[None]
    return np.linalg.norm(points[:, None, :] - closest, axis=-1).min(axis=1)


def _umeyama(src: np.ndarray, dst: np.ndarray) -> tuple[float, np.ndarray, np.ndarray]:
    """Best s, R (proper rotation), t with dst ≈ s R src + t."""
    mu_s, mu_d = src.mean(0), dst.mean(0)
    xs, xd = src - mu_s, dst - mu_d
    cov = xd.T @ xs / len(src)
    u, d, vt = np.linalg.svd(cov)
    sign = np.eye(2)
    if np.linalg.det(u) * np.linalg.det(vt) < 0:
        sign[1, 1] = -1
    r = u @ sign @ vt
    var = (xs ** 2).sum() / len(src)
    s = float(np.trace(np.diag(d) @ sign) / var)
    return s, r, mu_d - s * r @ mu_s


def _nearest(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    d = ((a[:, None, :] - b[None, :, :]) ** 2).sum(-1)
    return d.argmin(axis=1)


def _icp(plan: np.ndarray, world: np.ndarray, s: float, r: np.ndarray, t: np.ndarray):
    world_samples = _sample(world, SAMPLE_STEP_M)
    plan_samples = _sample(plan, SAMPLE_STEP_M / s)
    for _ in range(100):
        moved = (s * (r @ plan_samples.T)).T + t
        fwd = _nearest(moved, world_samples)
        back = _nearest(world_samples, moved)
        src = np.vstack([plan_samples, plan_samples[back]])
        dst = np.vstack([world_samples[fwd], world_samples])
        s2, r2, t2 = _umeyama(src, dst)
        done = abs(s2 - s) < 1e-7 and np.abs(r2 - r).max() < 1e-7 and np.abs(t2 - t).max() < 1e-5
        s, r, t = s2, r2, t2
        if done:
            break
    moved_poly = (s * (r @ plan.T)).T + t
    err = np.concatenate([_point_to_polyline(_sample(moved_poly, 0.25), world),
                          _point_to_polyline(_sample(world, 0.25), moved_poly)])
    return s, r, t, float(err.mean()), float(np.median(err)), float(err.max())


def fit_polygons(plan_pts: list[tuple[float, float]], world_m: list[tuple[float, float]]) -> Fit:
    """plan_pts: PDF points (y down). world_m: (east, north) meters."""
    plan_raw = np.array(plan_pts, dtype=float)
    plan_up = plan_raw * np.array([1.0, -1.0])            # make plan y-up like the world
    world = np.array(world_m, dtype=float)
    if np.allclose(world[0], world[-1]):
        world = world[:-1]
    diag_plan = np.linalg.norm(plan_up.max(0) - plan_up.min(0))
    diag_world = np.linalg.norm(world.max(0) - world.min(0))
    s0 = diag_world / diag_plan
    results = []
    for mirrored in (False, True):
        candidate = plan_up * np.array([-1.0, 1.0]) if mirrored else plan_up
        for k in range(4):
            a = k * math.pi / 2
            r0 = np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])
            t0 = world.mean(0) - s0 * r0 @ candidate.mean(0)
            s, r, t, mean_err, median_err, max_err = _icp(candidate, world, s0, r0, t0)
            results.append((mean_err, max_err, s, r, mirrored, median_err))
    results.sort(key=lambda res: res[0])
    mean_err, max_err, s, r, mirrored, median_err = results[0]
    runner_up = next(res[0] for res in results[1:]
                     if abs(math.atan2(res[3][1, 0], res[3][0, 0]) - math.atan2(r[1, 0], r[0, 0])) > 0.2
                     or res[4] != mirrored)
    # North (world +y) expressed in the plan's y-up frame, then in layout (x, z = -y_up).
    north_plan_up = r.T @ np.array([0.0, 1.0])
    if mirrored:
        north_plan_up = north_plan_up * np.array([-1.0, 1.0])
    north_layout = (float(north_plan_up[0]) * (-1.0 if mirrored else 1.0), float(-north_plan_up[1]))
    n = math.hypot(*north_layout)
    center = ((plan_raw[:, 0].min() + plan_raw[:, 0].max()) / 2, (plan_raw[:, 1].min() + plan_raw[:, 1].max()) / 2)
    return Fit(scale_m_per_pt=float(s), rotation_deg=math.degrees(math.atan2(r[1, 0], r[0, 0])),
               mirrored=mirrored, mean_error_m=mean_err, median_error_m=median_err, max_error_m=max_err, runner_up_error_m=runner_up,
               north_dir=(north_layout[0] / n, north_layout[1] / n), plan_center=center)


def fit_outline(plan_outline: list[tuple[float, float]], osm_latlon: list[tuple[float, float]]) -> Fit:
    lat0 = sum(p[0] for p in osm_latlon) / len(osm_latlon)
    lon0 = sum(p[1] for p in osm_latlon) / len(osm_latlon)
    return fit_polygons(plan_outline, latlon_to_local(osm_latlon, (lat0, lon0)))
