# tools/logo.py <out.png>: the logo, all drawn here: a map pin cut from ice, a summoning portal in it.
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as blur, zoom, map_coordinates
S = 1200
rng = np.random.default_rng(11)
y, x = np.mgrid[0:S, 0:S] / (S / 2) - 1
def mix(a, b, t): return a + (b - a) * np.clip(t, 0, 1)[..., None]
def step(a, b, v): t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def noise(cells, octaves=4):
    out = 0
    for o in range(octaves):
        n = cells * 2 ** o
        out = out + zoom(rng.random((n + 3, n + 3)), S / n, order=3)[:S, :S] / 2 ** o
    return (out - out.min()) / (out.max() - out.min())
col = lambda *c: np.array(c, float) / 255

# the storm behind it
cx, cy, R, tip = 0, -.22, .665, .93
r0 = np.hypot(x, y + .1)
sky = mix(mix(col(66, 60, 128), col(14, 14, 36), r0 / 1.15), col(8, 9, 22), (r0 - .6) / .9)
cloud = noise(4, 5)
sky = mix(sky, col(92, 118, 190), step(.45, .95, cloud) * .55 * (1 - r0 * .6))
a, b = .5, .866
u, v = x * b - y * a, x * a + y * b
streak = np.zeros((S, S))
for _ in range(46):
    px, py, l, w, s = rng.uniform(-1.5, 1.5), rng.uniform(-1.5, 1.5), rng.uniform(.12, .5), rng.uniform(.005, .015), rng.uniform(.2, .8)
    t = (v - py) / l
    streak = np.maximum(streak, s * np.exp(-((u - px) / w) ** 2) * np.where((t > 0) & (t < 1), t ** 2, 0))
sky = mix(sky, col(190, 226, 255), streak * .8)

# the ice: what many cutting planes leave over
planes = []
half = np.arccos(R / (tip - cy)) # (where the round part turns into the point)
for ring, (n, slope, inset) in enumerate(((12, 2.2, 0), (10, 1.0, .1), (8, .42, .2))):
    for k in range(n):
        th = np.pi / 2 + half + (2 * np.pi - 2 * half) * (k + rng.uniform(-.22, .22) * (0 < k < n - 1)) / (n - 1)
        i = inset * rng.uniform(.85, 1.15)
        planes.append((np.cos(th), np.sin(th), slope * rng.uniform(.92, 1.08), R - i, (0, 2.2 * .1, 2.2 * .1 + 1.0 * .1)[ring] * i / (inset or 1)))
H = []
for nx, ny, sl, d, up in planes: H.append(up + sl * (d - (x - cx) * nx - (y - cy) * ny))
H.append(.375 + .03 * x + .05 * y)
H = np.array(H); G = [(-p[2] * p[0], -p[2] * p[1]) for p in planes] + [(.03, .05)]
order = np.argsort(H, 0)[:2]
h, h2 = np.take_along_axis(H, order[:1], 0)[0], np.take_along_axis(H, order[1:2], 0)[0]
who = order[0]
gx, gy = np.array([g[0] for g in G])[who], np.array([g[1] for g in G])[who]
mask = step(0, .012, h)

# the hole for the portal, with a cut rim
rh = np.hypot(x - cx, y - cy); hole = .325; rim = .07
inrim = (rh < hole + rim) & (rh >= hole)
ang = np.arctan2(y - cy, x - cx)
fac = np.floor((ang / (2 * np.pi) + .5) * 12 + .3); fa = ((fac + .2) / 12 - .5) * 2 * np.pi
gx = np.where(inrim, 1.15 * np.cos(fa), gx); gy = np.where(inrim, 1.15 * np.sin(fa), gy)
rough = noise(26, 4); gry, grx = np.gradient(blur(rough, 2) * S * .0016)
nx, ny, nz = -gx - grx * .5, -gy - gry * .5, np.ones_like(x)
ln = np.sqrt(nx ** 2 + ny ** 2 + 1); nx, ny, nz = nx / ln, ny / ln, nz / ln
def light(lx, ly, lz):
    q = np.sqrt(lx * lx + ly * ly + lz * lz); return np.clip((nx * lx + ny * ly + nz * lz) / q, 0, 1)
key, fill = light(-.6, -.75, .7), light(.9, .5, .35)
tone = .04 + .84 * key ** 1.7 + (rough - .5) * .2
tone += np.array(list(rng.uniform(-.07, .07, len(G))))[who]
deep, midc, pale, white = col(12, 34, 92), col(38, 122, 206), col(140, 214, 250), col(244, 253, 255)
ice = mix(mix(mix(deep, midc, tone / .42), pale, (tone - .42) / .33), white, (tone - .72) / .42)
ice += (fill ** 3)[..., None] * col(116, 70, 210) * .75
glow = np.exp(-((rh - hole) / .16).clip(0) ** 1.4) # (the portal's light in the ice)
ice = ice + glow[..., None] * col(150, 50, 235) * .5
edge = np.exp(-((h2 - h) / .011) ** 2) * ~inrim * (rh > hole)
ice = mix(ice, white, edge * (.25 + .6 * key))
for q, s in ((hole + rim, .75), (hole, .5)): ice = mix(ice, white, np.exp(-((rh - q) / .006) ** 2) * s * (.35 + .65 * key))
half_v = light(-.45, -.6, 1.15); ice = ice + (half_v ** 90)[..., None] * .3

# the portal
rr = np.clip(rh / hole, 0, 1)
arms = .5 + .5 * np.cos(3 * ang - 9.5 * rr ** .6 + 5 * (noise(5, 3) - .5))
wisps = .5 + .5 * np.cos(7 * ang - 15 * rr ** .7 + 7 * (noise(7, 3) - .5))
e = .16 + .62 * arms ** 2 * rr ** .5 + .22 * wisps ** 3
port = mix(mix(col(30, 6, 66), col(142, 44, 232), e * 1.5), col(240, 178, 255), (e - .55) * 1.9)
port = mix(port, col(255, 246, 255), np.exp(-(rr / .3) ** 2) * .95)
port = port * (1 - .55 * step(.8, 1, rr) * (.7 - .5 * np.sin(ang)))[..., None]
body = np.where((rh < hole)[..., None], port, ice)
sm = step(hole - .006, hole + .002, rh); body = mix(port, ice, sm) * (np.abs(rh - hole) < .02)[..., None] + body * (np.abs(rh - hole) >= .02)[..., None]

# put together: halo, dark outline, ice
solid = (h > 0).astype(float)
halo = blur(solid, 60); img = sky + halo[..., None] * col(70, 150, 255) * .62
out = step(.03, .3, blur(solid, 17)); img = mix(img, col(5, 10, 30), out)
img = mix(img, body, mask)
bloom = np.stack([blur(np.clip(img[..., c] - .85, 0, 1), 26) for c in range(3)], -1); img = img + bloom * .7
img *= (1 - .45 * step(.85, 1.45, np.hypot(x, y)))[..., None]
im = Image.fromarray((np.clip(img, 0, 1) * 255).astype('uint8')).resize((400, 400), Image.LANCZOS)
im.save(sys.argv[1])
