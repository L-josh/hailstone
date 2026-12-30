"""Draws tests/lib/draw.lua's dump of a client's screen with the game's own art and fonts, read from the installed client.
python tools/draw.py dump.txt out.png <art folder> [WoW folder]   (tools/casc.py fills the art folder; it is never shipped)"""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageEnhance
from casc import Art
dump, png, keep = sys.argv[1:4]
class Mine(Art):
    def file(self, ref):
        r = str(ref).replace('\\', '/')
        if r.lower().startswith('interface/addons/'): return Image.open(r.split('/', 2)[2] + '.tga').convert('RGBA')
        return super().file(ref)
A = Mine(sys.argv[4] if len(sys.argv) > 4 else r'C:\Program Files (x86)\World of Warcraft', keep)
items = [json.loads(l) for l in open(dump, encoding='utf8')]
S = json.loads(items.pop(0)['screen']) if 'screen' in items[0] else [1920, 1080]
W, H, Z = S[0], S[1], 2
im = Image.new('RGBA', (int(W * Z), int(H * Z)), '#39453f')
back = os.path.join(keep, 'world.jpg')
if os.path.exists(back): im.paste(ImageEnhance.Brightness(Image.open(back).convert('RGB').resize(im.size)).enhance(.8))
tiles = {int(k): {int(i): f for i, f in v.items()} for k, v in json.load(open(os.path.join(keep, 'maptiles.json'))).items()}

def B(r): return [round(r[0] * Z), round((H - r[1] - r[3]) * Z), round((r[0] + r[2]) * Z), round((H - r[1]) * Z)]
def blit(src, b, clip=None, alpha=1, tint=None, grey=False, add=False):
    if src is None or b[2] <= b[0] or b[3] <= b[1]: return
    if src.size != (b[2] - b[0], b[3] - b[1]): src = src.resize((b[2] - b[0], b[3] - b[1]), Image.LANCZOS if src.width > b[2] - b[0] else Image.BICUBIC)
    c = [0, 0, im.width, im.height]
    if clip: k = B(clip); c = [max(c[0], k[0]), max(c[1], k[1]), min(c[2], k[2]), min(c[3], k[3])]
    x0, y0, x1, y1 = max(b[0], c[0]), max(b[1], c[1]), min(b[2], c[2]), min(b[3], c[3])
    if x1 <= x0 or y1 <= y0: return
    src = src.crop((x0 - b[0], y0 - b[1], x1 - b[0], y1 - b[1])).convert('RGBA')
    r, g, bl, a = src.split()
    if grey: l = Image.merge('RGB', (r, g, bl)).convert('L'); r = g = bl = l
    if tint: r, g, bl = (ch.point(lambda v, k=k: min(255, int(v * k))) for ch, k in zip((r, g, bl), tint))
    if alpha < 1: a = a.point(lambda v: int(v * max(0, alpha)))
    if add:
        under = im.crop((x0, y0, x1, y1)).convert('RGB'); lit = Image.merge('RGB', (r, g, bl)); m = Image.merge('RGB', (a, a, a))
        im.paste(ImageChops.add(under, ImageChops.multiply(lit, m)), (x0, y0))
    else: im.alpha_composite(Image.merge('RGBA', (r, g, bl, a)), (x0, y0))
def tile(src, b, horiz=True, vert=True, scale=None):
    """src repeated over b at its own size (scale: screen pixels to one of the picture's)."""
    w, h = b[2] - b[0], b[3] - b[1]
    if w <= 0 or h <= 0: return None
    s = scale or Z
    p = src.resize((max(1, round(src.width * s)) if horiz else w, max(1, round(src.height * s)) if vert else h), Image.LANCZOS)
    out = Image.new('RGBA', (w, h))
    for x in range(0, w, p.width):
        for y in range(0, h, p.height): out.paste(p, (x, y))
    return out
def atlas(name):
    """(picture, width, height) with the size the game gives it."""
    n = name.lower()
    if n + '-c60' in A.atlases or n + '-c60-2x' in A.atlases: n += '-c60' # (the client shows its own set where it has one)
    hi = A.atlases.get(n + '-2x')
    if hi: p = A.atlas(n + '-2x'); return (p, hi[1] / 2, hi[2] / 2) if p else (None, 0, 0)
    lo = A.atlases.get(n); p = A.atlas(n) if lo else None
    if not p: print('no atlas', name)
    return (p, lo[1], lo[2]) if p else (None, 0, 0)

fonts = {}
def font(path, size):
    if os.getenv('HAIL_FONT'): # (another language's letters: close, not the game's own)
        if size not in fonts: fonts[size] = ImageFont.truetype(os.environ['HAIL_FONT'], max(6, round(size)))
        return fonts[size]
    k = (path or 'Fonts\\FRIZQT__.TTF').replace('/', '\\'); k = 'Fonts\\' + k.rsplit('\\', 1)[-1].upper()
    if (k, size) not in fonts: fonts[k, size] = ImageFont.truetype(A.raw(k, '.ttf') or A.raw('Fonts\\FRIZQT__.TTF', '.ttf'), max(6, round(size)))
    return fonts[k, size]
def runs(t, ink):
    out, col, stack = [], ink, []
    for m in re.finditer(r'\|c([0-9a-fA-F]{8})|\|r|\|T([^|]*)\|t|\|A([^|]*)\|a|([^|]+)', t):
        if m.group(1): stack.append(col); col = tuple(int(m.group(1)[k:k + 2], 16) for k in (2, 4, 6))
        elif m.group(0) == '|r': col = stack.pop() if stack else ink
        elif m.group(2) is not None: out.append(('pic', A.file(m.group(2).split(':')[0]), (m.group(2).split(':') + ['0', '0'])[1:3]))
        elif m.group(3) is not None: p = m.group(3).lstrip(':').split(':'); out.append(('pic', atlas(p[0])[0], (p + ['0', '0'])[1:3]))
        else: out.append(('txt', col, m.group(4)))
    return out
def text(it):
    b = B(it['r']); size = (it.get('size') or 12) * it['scale'] * Z; f = font(it.get('font'), size)
    ink = tuple(int(c * 255) for c in (it.get('ink') or [1, .82, 0])[:3]); one = it['scale'] * Z
    def wide(r): return f.getlength(r[2]) if r[0] == 'txt' else (float(r[2][1] or 0) * one or float(r[2][0] or 0) * one or size) + 2
    def length(rs): return sum(map(wide, rs))
    rs = runs(it['text'], ink); room = b[2] - b[0]; lines = [rs]
    if it.get('auto') or room <= 2: 
        n = length(rs); j = it.get('just') or 'CENTER'; pt = it.get('point') or ''
        if 'RIGHT' in pt: b[0] = b[2] - n
        elif 'LEFT' in pt: b[2] = b[0] + n
        else: m = (b[0] + b[2]) / 2; b[0], b[2] = m - n / 2, m + n / 2
        room = n
    if length(rs) > room + 2 and it.get('wrap') and all(r[0] == 'txt' for r in rs):
        words, lines, cur = ''.join(r[2] for r in rs).split(' '), [], ''
        for w in words:
            if cur and f.getlength(cur + ' ' + w) > room: lines.append([('txt', ink, cur)]); cur = w
            else: cur = (cur + ' ' + w).strip()
        lines.append([('txt', ink, cur)])
    x0, y0, x1, y1 = int(min(b[0], b[2]) - 8), int(b[1] - size), int(max(b[2], b[0]) + 16), int(b[3] + size * (len(lines) + 1))
    layer = Image.new('RGBA', (max(1, x1 - x0), max(1, y1 - y0)), (0, 0, 0, 0)); d = ImageDraw.Draw(layer); lh = size * 1.18
    top = b[1] if it.get('valign') == 'TOP' and not it.get('auto') else (b[1] + b[3]) / 2 - lh * len(lines) / 2
    asc, desc = f.getmetrics(); y = top + (lh - size) / 2 - (asc + desc - size) / 2 * .7
    out = 'OUTLINE' in (it.get('flags') or '')
    for ln in lines:
        while length(ln) > room + 2 and ln[-1][0] == 'txt' and len(ln[-1][2]) > 3: ln[-1] = ('txt', ln[-1][1], ln[-1][2][:-4].rstrip('.') + '...')
        w = length(ln); j = it.get('just') or 'CENTER'; x = b[0] if j == 'LEFT' else b[2] - w if j == 'RIGHT' else (b[0] + b[2] - w) / 2
        for r in ln:
            if r[0] == 'txt':
                p = (x - x0, y - y0)
                if out: d.text(p, r[2], fill=(0, 0, 0, 255), font=f, stroke_width=max(1, round(one)), stroke_fill=(0, 0, 0, 255))
                elif it.get('shadow'): d.text((p[0] + one, p[1] + one), r[2], fill=(0, 0, 0, 255), font=f)
                d.text(p, r[2], fill=r[1] + (255,), font=f)
            elif r[1]:
                h = float(r[2][0] or 0) * one or size; q = r[1].resize((max(1, round(wide(r) - 2)), max(1, round(h))), Image.LANCZOS)
                layer.alpha_composite(q, (max(0, round(x - x0 + 1)), max(0, round(y - y0 + (size * 1.1 - h) / 2 + size * .04))))
            x += wide(r)
        y += lh
    blit(layer, [x0, y0, x0 + layer.width, y0 + layer.height], it.get('clip'), it['alpha'])

def nine(b, s, clip, a, pieces, center=None, k=1):
    """pieces: atlas names TL TR BL BR T B L R; offsets as the game's own layouts have them. s: screen pixels to a UI unit."""
    n, off = pieces; at = {}
    for i, key in enumerate(('TL', 'TR', 'BL', 'BR')):
        p, w, h = atlas(n[i]); w, h = w * s * k, h * s * k; ox, oy = off[i]
        x = b[0] + ox * s if 'L' in key else b[2] + ox * s - w; y = b[1] - oy * s if 'T' in key else b[3] - oy * s - h
        at[key] = [round(x), round(y), round(x + w), round(y + h)]; blit(p, at[key], clip, a)
    for i, key in enumerate(('T', 'B', 'L', 'R')):
        p, w, h = atlas(n[4 + i])
        if not p: continue
        if key in 'TB':
            q = at[key + 'L']; e = [q[2], q[1] if key == 'T' else round(q[3] - h * s * k), at[key + 'R'][0], round(q[1] + h * s * k) if key == 'T' else q[3]]
            blit(tile(p, e, True, False, w * s * k / p.width), e, clip, a)
        else:
            q = at['T' + key]; e = [q[0] if key == 'L' else round(q[2] - w * s * k), q[3], round(q[0] + w * s * k) if key == 'L' else q[2], at['B' + key][1]]
            blit(tile(p, e, False, True, h * s * k / p.height), e, clip, a)
def names(base, tl='CornerTopLeft'): return [base + '-' + tl, base + '-CornerTopRight', base + '-CornerBottomLeft', base + '-CornerBottomRight', '_' + base + '-EdgeTop', '_' + base + '-EdgeBottom', '!' + base + '-EdgeLeft', '!' + base + '-EdgeRight']
ZERO = [(0, 0)] * 4
METAL = names('UI-Frame-Metal'); METAL[0] = 'UI-Frame-PortraitMetal-CornerTopLeft'
INNER = ['UI-Frame-InnerTopLeft', 'UI-Frame-InnerTopRight', 'UI-Frame-InnerBotLeftCorner', 'UI-Frame-InnerBotRight', '_UI-Frame-InnerTopTile', '_UI-Frame-InnerBotTile', '!UI-Frame-InnerLeftTile', '!UI-Frame-InnerRightTile']
def three(b, l, m, r, w, clip, a, grey=False):
    x0, x1 = b[0] + w, b[2] - w
    blit(l, [b[0], b[1], x0, b[3]], clip, a, None, grey); blit(m, [x0, b[1], x1, b[3]], clip, a, None, grey); blit(r, [x1, b[1], b[2], b[3]], clip, a, None, grey)
def cut(p, l, r, t, b): return p.crop((round(l * p.width), round(t * p.height), round(r * p.width), round(b * p.height)))
def frame(it, part=None):
    t = ' '.join(it.get('templates') or []); b = B(it['r']); s = it['scale'] * Z; a = it['alpha']; clip = it.get('clip')
    if part == 'border': return nine(b, s, clip, a, ([*METAL], [(-13, 16), (4, 16), (-13, -3), (4, -3)]))
    if 'PortraitFrame' in t:
        rock = A.file('Interface\\FrameGeneral\\UI-Background-Rock'); q = [b[0] + round(2 * s), b[1] + round(21 * s), b[2] - round(2 * s), b[3] - round(2 * s)]
        blit(tile(rock, q, scale=s), q, clip, a)
    elif 'Inset' in t: nine(b, s, clip, a, (INNER, [(0, 0), (0, 0), (0, -1), (0, -1)]))
    elif 'TooltipBackdrop' in t:
        q = [b[0] + round(4 * s), b[1] + round(4 * s), b[2] - round(4 * s), b[3] - round(4 * s)]; blit(atlas('Tooltip-NineSlice-Center')[0], q, clip, a); nine(b, s, clip, a, (names('Tooltip-NineSlice'), ZERO))
    elif 'DialogBorder' in t:
        if 'NoCenter' not in t:
            q = [b[0] + round(7 * s), b[1] + round(7 * s), b[2] - round(7 * s), b[3] - round(7 * s)]; blit(tile(A.file('Interface\\DialogFrame\\UI-DialogBox-Background'), q, scale=s), q, clip, a)
        nine(b, s, clip, a, (names('UI-Frame-DiamondMetal'), ZERO))
    elif 'UIPanelButton' in t:
        p = A.file('Interface\\Buttons\\UI-Panel-Button-' + ('Disabled' if it.get('disabled') else 'Up')); three(b, cut(p, 0, .09375, 0, .6875), cut(p, .09375, .53125, 0, .6875), cut(p, .53125, .625, 0, .6875), round(12 * s), clip, a)
    elif 'CloseButton' in t: blit(atlas('RedButton-Exit')[0], b, clip, a)
    elif 'PanelTab' in t:
        on = it.get('selected'); k = 'uiframe-activetab-' if on else 'uiframe-tab-'; (l, lw, lh), (m, mw, mh), (r, rw, rh) = atlas(k + 'left'), atlas('_' + k + 'center'), atlas(k + 'right')
        x0, x1 = b[0] + (-1 if on else -3) * s, b[2] + (8 if on else 7) * s; e = [round(x0 + lw * s), b[1], round(x1 - rw * s), round(b[1] + mh * s)]
        blit(l, [round(x0), b[1], e[0], round(b[1] + lh * s)], clip, a); blit(m, e, clip, a); blit(r, [e[2], b[1], round(x1), round(b[1] + rh * s)], clip, a)
    elif 'LargeInputBox' in t: three(b, *(atlas('auctionhouse-ui-inputfield-' + n)[0] for n in ('left', 'middle', 'right')), round(8 * s), clip, a)
    elif 'InputBox' in t or 'SearchBox' in t:
        m = (b[1] + b[3]) / 2; q = [round(b[0] - 5 * s), round(m - 10 * s), b[2], round(m + 10 * s)]; three(q, *(atlas('common-search-border-' + n)[0] for n in ('left', 'middle', 'right')), round(8 * s), clip, a)
        if 'SearchBox' in t: blit(atlas('common-search-magnifyingglass')[0], [round(b[0] + 1 * s), round(m - 5 * s), round(b[0] + 11 * s), round(m + 5 * s)], clip, a, (.6, .6, .6))
def portrait(unit):
    p = A.atlas({'player': 'raceicon128-orc-male', 'party1': 'raceicon128-undead-female', 'party2': 'raceicon128-troll-male', 'party3': 'raceicon128-tauren-male'}.get(unit, 'raceicon128-orc-female')); return p
def texture(it):
    b = B(it['r']); n = it.get('atlas') or it.get('tex') or ''; v = it.get('vertex') or [1, 1, 1, 1]; a = it['alpha'] * (v[3] if len(v) > 3 else 1); clip = it.get('clip')
    if it['layer'] == 5 and not it.get('lit') or not n or b[2] <= b[0] or b[3] <= b[1]: return
    tint = v[:3] if v[:3] != [1, 1, 1] else None; add = it.get('blend') == 'ADD'; s = it['scale'] * Z
    if n == 'color': c = it['color']; return blit(Image.new('RGBA', (1, 1), tuple(int(255 * c[k] * v[k]) for k in range(3)) + (255,)), b, clip, c[3] * a, None, False, add)
    if 'white8x8' in n.lower(): return blit(Image.new('RGBA', (1, 1), (255, 255, 255, 255)), b, clip, a, tint, False, add)
    if it.get('atlas'): p, w, h = atlas(n)
    elif n.startswith('atlas:'): p, w, h = atlas(n[6:])
    elif n.startswith('portrait:'): p = portrait(n[9:]); w = h = 64
    elif n.isdigit() and int(n) // 100 in tiles and int(n) % 100 in tiles[int(n) // 100]: p = A.file(str(tiles[int(n) // 100][int(n) % 100])); w = h = 256
    else: p = A.file(n); w, h = p.size if p else (0, 0)
    if p is None: print('no art', n); return
    c = it.get('coord')
    if c and len(c) == 4 and c != [0, 1, 0, 1]:
        if c[0] > c[1]: p = p.transpose(Image.FLIP_LEFT_RIGHT); c = [1 - c[0], 1 - c[1], c[2], c[3]]
        if c[2] > c[3]: p = p.transpose(Image.FLIP_TOP_BOTTOM); c = [c[0], c[1], 1 - c[2], 1 - c[3]]
        if max(c) <= 1.001: p = cut(p, *c)
        else: p = tile(p, [0, 0, round(p.width * c[1]), round(p.height * c[3])], scale=1)
    if it.get('slice'):
        l, t, r, d = it['slice']; f = p.width / w; q = (b[2] - b[0], b[3] - b[1]); o = Image.new('RGBA', q)
        X, Y = [0, l * f, p.width - r * f, p.width], [0, t * f, p.height - d * f, p.height]; g = min(1, q[0] / ((l + r) * s), q[1] / ((t + d) * s))
        U, V = [0, round(l * s * g), q[0] - round(r * s * g), q[0]], [0, round(t * s * g), q[1] - round(d * s * g), q[1]]
        for i in range(3):
            for j in range(3):
                if U[i + 1] > U[i] and V[j + 1] > V[j]: o.paste(p.crop((round(X[i]), round(Y[j]), round(X[i + 1]), round(Y[j + 1]))).resize((U[i + 1] - U[i], V[j + 1] - V[j]), Image.LANCZOS), (U[i], V[j]))
        p = o
    ht, vt = it.get('htile') or it.get('atlas') and n[0] == '_' and it.get('tiled'), it.get('vtile')
    if ht or vt: p = tile(p, b, ht, vt, s * w / p.width)
    if it.get('masked') or n.startswith('portrait:'):
        m = Image.new('L', (256, 256), 0); ImageDraw.Draw(m).ellipse([2, 2, 253, 253], fill=255); m = m.resize((b[2] - b[0], b[3] - b[1]), Image.LANCZOS)
        p = p.resize(m.size, Image.LANCZOS); p.putalpha(ImageChops.multiply(p.getchannel('A'), m))
    blit(p, b, clip, a, tint, it.get('grey'), add)
def line(it):
    l = it.get('line')
    if not l: return
    import math
    v = it.get('vertex') or it.get('color') or [1, 1, 1, 1]; x0, y0, x1, y1 = l[0] * Z, (H - l[1]) * Z, l[2] * Z, (H - l[3]) * Z
    n = math.hypot(x1 - x0, y1 - y0); th = max(1, round((it.get('thick') or 1) * it['scale'] * Z))
    if n < 2: return
    if it.get('atlas'): p, w, h = atlas(it['atlas']); src = tile(p, [0, 0, round(n), th], True, False, th / p.height)
    else: src = Image.new('RGBA', (round(n), th), (255, 255, 255, 255))
    m = Image.new('RGBA', (src.width, src.width), (0, 0, 0, 0)) if src.width > th else Image.new('RGBA', (th, th), (0, 0, 0, 0)); m.paste(src, ((m.width - src.width) // 2, (m.height - th) // 2))
    m = m.rotate(-math.degrees(math.atan2(y1 - y0, x1 - x0)), Image.BICUBIC, expand=True); cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    blit(m, [round(cx - m.width / 2), round(cy - m.height / 2), round(cx - m.width / 2) + m.width, round(cy - m.height / 2) + m.height], it.get('clip'), it['alpha'], v[:3])
def key(i): return (i['strata'], i['level'] + i.get('up', 0), i['layer'], i['sub'], i['i'])
for it in list(items):
    if 'PortraitFrame' in ' '.join(it.get('templates') or []): items.append(dict(it, up=380, part='border'))
for it in sorted(items, key=key):
    k = it['kind']
    if k == 'MaskTexture': continue
    if k == 'Texture': texture(it)
    elif k == 'Line': line(it)
    elif k == 'FontString':
        if it.get('text'): text(it)
    elif it.get('r'):
        frame(it, it.get('part'))
        if k == 'EditBox' and it.get('text') and not it.get('part'): 
            q = it.get('insets') or [18 if 'SearchBox' in ' '.join(it.get('templates') or []) else 2, 0]
            text(dict(it, r=[it['r'][0] + q[0] * it['scale'], it['r'][1], it['r'][2] - (q[0] + q[1]) * it['scale'], it['r'][3]], just=it.get('just') or 'LEFT', ink=[1, 1, 1], shadow=True, auto=False))
boxes = [B(i['r']) for i in items if i.get('r') and i.get('top') and i['r'][2] > 100]
if boxes:
    m = 40; b = [min(q[0] for q in boxes) - m, min(q[1] for q in boxes) - m, max(q[2] for q in boxes) + m, max(q[3] for q in boxes) + m]
    im = im.crop((max(0, b[0]), max(0, b[1]), min(im.width, b[2]), min(im.height, b[3])))
im.convert('RGB').resize((im.width * 3 // 4, im.height * 3 // 4), Image.LANCZOS).save(png)
