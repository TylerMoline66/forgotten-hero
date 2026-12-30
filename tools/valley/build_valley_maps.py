"""Builds the home valley's starting heightmap and color map for Terrain3D.

Run once to make the first version of the land:
    python3 tools/valley/build_valley_maps.py /tmp/valley
then tools/valley/import_valley.gd turns the result into Terrain3D data
(terrain/valley/). After that the valley is meant to be sculpted by hand in
Godot with Terrain3D's brushes, so re-running this overwrites that work.

World units are metres, 1 pixel = 1 m, and the map covers x and z from -512
to 512 (north is -z). The village sits flat at height 0 in the middle; nothing
in scripts/main.gd moves.

Layout (proposal, follows the living-valley art test that Tyler approved):
  north   the valley climbs to a mountain wall with one tall peak; the stream
          starts at a pool under it
  west    the stream, the old shrine hill, then farm terraces up the hillside
  east    the orchard, then forested slopes and a sandstone butte
  south   the road out of the village, a knoll with an overlook, and the
          valley bending south-east toward the city on its hill
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

N = 1024
HALF = N // 2
OUT = sys.argv[1] if len(sys.argv) > 1 else "/tmp/valley"
os.makedirs(OUT, exist_ok=True)

xs = np.arange(N, dtype=np.float64) - HALF + 0.5
X, Z = np.meshgrid(xs, xs)  # rows = z, cols = x

# The village area that must stay flat at 0 (main.gd builds on y = 0)
VX0, VX1, VZ0, VZ1 = -64.0, 46.0, -56.0, 50.0
STREAM_X = -34.0


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def value_noise(scale, seed):
    rng = np.random.default_rng(seed)
    cells = int(N / scale) + 3
    g = rng.random((cells, cells))
    fx = (X + HALF) / scale
    fz = (Z + HALF) / scale
    ix = np.floor(fx).astype(int)
    iz = np.floor(fz).astype(int)
    tx = fx - ix
    tz = fz - iz
    tx = tx * tx * (3 - 2 * tx)
    tz = tz * tz * (3 - 2 * tz)
    a = g[iz, ix]
    b = g[iz, ix + 1]
    c = g[iz + 1, ix]
    d = g[iz + 1, ix + 1]
    return (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + d * tx) * tz


def fbm(scale, octaves, seed):
    total = np.zeros_like(X)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        total += (value_noise(scale / (2 ** o), seed + o) - 0.5) * amp
        norm += amp
        amp *= 0.5
    return total / norm * 2.0  # roughly -1..1


# --- the valley ---------------------------------------------------------------

def axis_x(z):
    """Centre line of the valley floor: gentle curve, bending south-east."""
    z = np.asarray(z, dtype=np.float64)
    return -8.0 + 30.0 * np.sin(z / 260.0) + 0.0016 * np.maximum(z - 150.0, 0.0) ** 2


def floor_h(z):
    z = np.asarray(z, dtype=np.float64)
    north = 12.0 * smoothstep(0.0, 350.0, -60.0 - z) ** 1.3
    south = -10.0 * smoothstep(0.0, 320.0, z - 50.0)
    return north + south


def half_width(z):
    return 95.0 + 0.06 * np.abs(z)


d = np.abs(X - axis_x(Z))
s = np.maximum(d - half_width(Z), 0.0)
# Hills ease in from the floor (walkable), then climb
side = 85.0 * (1.0 - np.exp(-((s / 120.0) ** 1.6))) + 0.0007 * s * s
hills = fbm(170.0, 5, 11)
lumps = fbm(70.0, 4, 12)
H = (floor_h(Z) + side * (1.0 + 0.45 * hills) + 22.0 * lumps * smoothstep(0.0, 90.0, s)
     + 1.2 * fbm(90.0, 3, 3) * smoothstep(0, 40, s + 10))

# North wall and the peak (scenery: too steep to climb)
north_wall = 150.0 * smoothstep(-330.0, -470.0, Z) * (1.0 + 0.3 * fbm(120.0, 4, 21))
pr = np.hypot(X + 20.0, Z + 470.0)
ridged = 1.0 - np.abs(fbm(60.0, 4, 31))
H += 300.0 * np.exp(-(pr / 95.0) ** 2) * (0.75 + 0.25 * ridged)

# A ring of mountains at the map's edge so the world never ends in view
edge = (np.abs(X) ** 4 + np.abs(Z) ** 4) ** 0.25
ring = 190.0 * smoothstep(380.0, 510.0, edge) * (1.0 + 0.25 * fbm(100.0, 4, 41))
# ...except a gap at the valley mouth (south-east), where the road leads to
# the city on its hill; the mountains close in again behind the city.
CITY = (215.0, 415.0)
mouth_d = np.hypot(X - 0.5 * (135.0 + CITY[0]), (Z - 0.5 * (340.0 + CITY[1])) * 0.8)
city_d = np.hypot(X - CITY[0], Z - CITY[1])
behind = smoothstep(510.0, 560.0, np.maximum(X * 0.55 + Z * 0.85, 0.0))
gap = (1.0 - smoothstep(60.0, 120.0, np.minimum(mouth_d, city_d))) * (1.0 - behind)
ring *= 1.0 - gap
H += np.maximum(north_wall, ring)
# Crags: rough, ridged detail on everything high, so mountains read as rock
crag_mask = smoothstep(30.0, 160.0, H)
H += crag_mask * (28.0 * (1.0 - np.abs(fbm(55.0, 4, 71))) + 7.0 * fbm(14.0, 3, 72))
# The city's hill: a broad, flat-topped rise
city_hill = 38.0 * (1.0 - smoothstep(42.0, 95.0, city_d)) + floor_h(np.full_like(Z, 360.0))
H = np.where(city_d < 42.0, city_hill, np.maximum(H, city_hill))

# --- landmarks ------------------------------------------------------------------


def butte(cx, cz, r, h, seed):
    rr = np.hypot(X - cx, (Z - cz) * 1.25)
    wob = 1.0 + 0.12 * fbm(40.0, 3, seed)
    core = 1.0 - smoothstep(r * 0.82, r, rr * wob)
    ledge = 0.35 * (1.0 - smoothstep(r * 1.0, r * 1.35, rr * wob))
    return h * np.maximum(core, ledge)


# Sandstone buttes: the earth kingdom's layered rock
for cx, cz, r, h, sd in [(135.0, -110.0, 34.0, 44.0, 51), (-175.0, 205.0, 30.0, 38.0, 52), (230.0, 120.0, 40.0, 52.0, 53)]:
    H = np.maximum(H, H * 0.6 + butte(cx, cz, r, h, sd))

# The overlook: a knoll south-east of the village, gentle on its village side,
# with a flat rocky top looking north up the valley to the peak.
OVER = (48.0, 168.0)
kr = np.hypot(X - OVER[0], Z - OVER[1])
knoll = 26.0 * (1.0 - smoothstep(10.0, 82.0, kr))
H += knoll

# Farm terraces on the west hillside, above the shrine hill
tmask = smoothstep(0.0, 25.0, -110.0 - X) * smoothstep(-240.0, -200.0, X) * smoothstep(-190.0, -150.0, Z) * smoothstep(80.0, 40.0, Z)
step = 3.2
q = H / step
terr = (np.floor(q) + smoothstep(0.82, 1.0, q - np.floor(q))) * step
H = H + (terr - H) * tmask

# --- the stream -------------------------------------------------------------------


def outside_village_z(z):
    z = np.asarray(z, dtype=np.float64)
    return np.maximum(VZ0 - z, 0.0) + np.maximum(z - VZ1, 0.0)


def river_x(z):
    z = np.asarray(z, dtype=np.float64)
    dz = outside_village_z(z)
    sign = np.where(z < VZ0, -1.0, 1.0)
    off = 22.0 * np.sin(dz / 55.0 * sign) * (1.0 - np.exp(-dz / 40.0))
    follow = np.where(z > VZ1, axis_x(z) - axis_x(VZ1), 0.0)
    return STREAM_X + off + follow


RIVER_Z0, RIVER_Z1 = -300.0, 360.0
rd = np.abs(X - river_x(Z))
ramp = smoothstep(0.0, 25.0, outside_village_z(Z))
inside = smoothstep(RIVER_Z0 - 10.0, RIVER_Z0 + 30.0, Z) * smoothstep(RIVER_Z1 + 10.0, RIVER_Z1 - 30.0, Z)
carve = 1.4 * (1.0 - smoothstep(3.0, 9.0, rd)) * ramp * inside
# the river runs on the valley floor, not over the hills
H = H - (H - floor_h(Z)) * (1.0 - smoothstep(10.0, 30.0, rd)) * ramp * inside
H -= carve
# a pool where it starts, under the north wall
pool = np.hypot(X - float(river_x(RIVER_Z0)), Z - RIVER_Z0)
pool_floor = float(H[int(RIVER_Z0) + HALF, int(round(float(river_x(RIVER_Z0)))) + HALF])
H = pool_floor + (H - pool_floor) * smoothstep(12.0, 26.0, pool)
H -= 1.6 * (1.0 - smoothstep(6.0, 10.0, pool))

# --- the road to the city ------------------------------------------------------------
# From the south lane down the valley, past the overlook, to the valley mouth.
road_pts = [(-6.5, 15.0), (-6.5, 50.0), (-2.0, 80.0), (8.0, 120.0), (22.0, 140.0), (60.0, 210.0), (80.0, 250.0), (110.0, 300.0), (135.0, 340.0)]
# A spur up the gentle side of the knoll to the overlook
over_pts = [(22.0, 140.0), (32.0, 152.0), (42.0, 162.0), (OVER[0], OVER[1])]
# A track north from the village to the pool
north_pts = [(2.5, -23.5), (2.5, -56.0), (0.0, -100.0), (-12.0, -160.0), (-30.0, -220.0), (-40.0, -280.0), (float(river_x(-290.0)) + 13.0, -295.0)]


def dist_to_polyline(pts):
    dist = np.full_like(X, 1e9)
    for (ax, az), (bx, bz) in zip(pts[:-1], pts[1:]):
        vx, vz = bx - ax, bz - az
        L2 = vx * vx + vz * vz
        t = np.clip(((X - ax) * vx + (Z - az) * vz) / L2, 0.0, 1.0)
        dist = np.minimum(dist, np.hypot(X - (ax + t * vx), Z - (az + t * vz)))
    return dist


road_d = np.minimum(dist_to_polyline(road_pts), dist_to_polyline(north_pts))
over_d = dist_to_polyline(over_pts)
path_d = np.minimum(road_d, over_d)

# Smooth the land under the paths a little so they read as worn tracks
blur = H.copy()
for _ in range(6):
    blur = (np.roll(blur, 1, 0) + np.roll(blur, -1, 0) + np.roll(blur, 1, 1) + np.roll(blur, -1, 1) + blur * 4.0) / 8.0
pm = 1.0 - smoothstep(2.0, 6.0, path_d)
H = H + (blur - 0.08 - H) * pm

# --- the village stays exactly where it is ----------------------------------------------
vin = smoothstep(VX0 - 30.0, VX0, X) * smoothstep(VX1 + 30.0, VX1, X) * smoothstep(VZ0 - 30.0, VZ0, Z) * smoothstep(VZ1 + 30.0, VZ1, Z)
H = H * (1.0 - vin)
flat = (X > VX0) & (X < VX1) & (Z > VZ0) & (Z < VZ1)
H[flat] = 0.0
# the paths leave the village at ground level
H = np.where(vin > 0.999, 0.0, H)

# --- color map: white means "let the shader paint it" ----------------------------------------
C = np.ones((N, N, 3), dtype=np.float64)
path_col = np.array([0.9, 0.68, 0.42])
pc = (path_d + 0.6 * fbm(6.0, 2, 61) < 2.0).astype(float)  # hard edge; the shader softens it

C = C * (1.0 - pc[..., None]) + path_col * pc[..., None]
# Terrace crops: rows of young rice green and ripening gold
band = np.floor(H / step) % 3
crop = np.stack([np.where(band == 0, 0.62, np.where(band == 1, 0.78, 0.5)),
                 np.where(band == 0, 0.78, np.where(band == 1, 0.72, 0.7)),
                 np.where(band == 0, 0.3, np.where(band == 1, 0.3, 0.24))], -1)
cm = (tmask > 0.6).astype(float)[..., None]
C = C * (1.0 - cm) + crop * cm
# The overlook's top is bare rock
rk = (kr + 1.5 * fbm(5.0, 2, 62) < 11.0).astype(float)[..., None]
C = C * (1.0 - rk) + np.array([0.74, 0.6, 0.48]) * rk

# --- write ----------------------------------------------------------------------------------
H32 = H.astype(np.float32)
H32.tofile(os.path.join(OUT, "height.r32"))
Image.fromarray((np.clip(C, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "color.png"))

# The stream's centre line with the water height, for the water ribbon in game
river = []
for z in np.arange(RIVER_Z0 + 4.0, RIVER_Z1, 4.0):
    if VZ0 - 1 < z < VZ1 + 1:
        continue  # main.gd already draws the stream through the village
    x = float(river_x(z))
    i = int(round(z + HALF - 0.5))
    j = int(round(x + HALF - 0.5))
    bed = float(H[max(i - 1, 0):i + 2, max(j - 1, 0):j + 2].min())
    # just above the ground where it leaves the village, then deeper in its bed
    rmp = float(smoothstep(0.0, 25.0, outside_village_z(z)))
    river.append([round(x, 2), round(bed + 0.03 + 0.52 * rmp, 3), round(float(z), 2)])
json.dump({"river": river, "overlook": OVER, "city": CITY, "road": road_pts, "paths": [road_pts, over_pts, north_pts]}, open(os.path.join(OUT, "valley.json"), "w"))

# Preview for checking the layout
pv = np.clip((H - H.min()) / (min(H.max(), 200.0) - H.min()), 0, 1)
shade = np.clip(0.6 + (np.roll(H, 1, 1) - H) * 0.25, 0.2, 1.0)
img = np.stack([pv * 0.6 + 0.2, 0.5 + pv * 0.3, 0.3 + pv * 0.5], -1) * shade[..., None]
img = img * (1 - pc[..., None]) + path_col * pc[..., None]
for x, y, z in river:
    img[int(z + HALF), int(x + HALF) - 2:int(x + HALF) + 3] = [0.2, 0.5, 1.0]
img[flat] = img[flat] * 0.6 + np.array([1.0, 0.85, 0.6]) * 0.4
Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "preview.png"))

gy, gx = np.gradient(H)
slope = np.degrees(np.arctan(np.hypot(gx, gy)))
walk = (np.abs(X) < 330) & (Z > -330) & (Z < 330)
print("height range", float(H.min()), float(H.max()))
print("steep (>45 deg) share inside walk area", float((slope[walk] > 45).mean()))
print("river points", len(river))
