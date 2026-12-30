"""Draws what tests/tour.lua wrote and puts it on one page: python tools/tour.py <folder> <art folder> <page.html>
The pictures hold the game's own art, so neither they nor the page go into git or the release."""
import base64, glob, html, io, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
folder, art, page = sys.argv[1:4]
here = os.path.dirname(os.path.abspath(__file__))
ORDER = ['summon', 'hire', 'portal', 'find', 'chat', 'group']
flows = [(f, open(os.path.join(folder, f + '.lst'), encoding='utf8').read().split('\n')) for f in ORDER if os.path.exists(os.path.join(folder, f + '.lst'))]
names = [x for _, rows in flows for r in rows[1:] if r for x in r.split('\t')[2::2]]
def draw(n):
    for _ in range(2): # (two at once may both fetch the same new art)
        r = subprocess.run([sys.executable, os.path.join(here, 'draw.py'), f'{folder}/{n}.txt', f'{folder}/{n}.png', art], capture_output=True, text=True)
        if not r.returncode: break
    if r.returncode: print(n, r.stderr.strip().split('\n')[-1])
with ThreadPoolExecutor(3) as ex: list(ex.map(draw, names))
def pic(n):
    im = Image.open(f'{folder}/{n}.png').convert('RGB')
    if im.width > 1100: im = im.resize((1100, round(im.height * 1100 / im.width)), Image.LANCZOS)
    b = io.BytesIO(); im.save(b, 'JPEG', quality=84)
    return 'data:image/jpeg;base64,' + base64.b64encode(b.getvalue()).decode()
out = ['''<!doctype html><meta charset="utf-8"><title>Hailstone flows</title><style>
body{margin:0;background:#171310;color:#efe6d5;font:16px/1.5 Georgia,serif}main{max-width:1500px;margin:auto;padding:32px}
h1{color:#ffd100;font-weight:400;font-size:32px;margin:0 0 8px}nav a{color:#7cc7ea;margin-right:24px}
h2{color:#ffd100;font-weight:400;font-size:25px;margin:56px 0 0;border-bottom:1px solid #5a4630;padding-bottom:8px}
section{margin:30px 0}section p{margin:0 0 10px}b{color:#ffd100;font-weight:400;margin-right:10px}
.r{display:grid;grid-template-columns:1fr 1fr;gap:18px}figure{margin:0}figcaption{color:#b5a68c;font-size:14px;margin-bottom:4px}img{width:100%;display:block;border-radius:4px}
</style><main><h1>Hailstone flows</h1><nav>''']
out += [f'<a href="#{f}">{html.escape(r[0])}</a>' for f, r in flows] + ['</nav>']
for f, rows in flows:
    out.append(f'<h2 id="{f}">{html.escape(rows[0])}</h2>')
    for i, r in enumerate([r for r in rows[1:] if r], 1):
        p = r.split('\t')
        out.append(f'<section><p><b>{i}</b>{html.escape(p[0])}</p><div class="r">' + ''.join(f'<figure><figcaption>{html.escape(a)}</figcaption><img src="{pic(b)}"></figure>' for a, b in zip(p[1::2], p[2::2])) + '</div></section>')
open(page, 'w', encoding='utf8').write('\n'.join(out) + '</main>')
print(len(names), 'pictures', os.path.getsize(page) // 1024, 'KB')
