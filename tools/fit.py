"""Which translated texts are too wide for their place on screen: python tools/fit.py <game's FRIZQT__.TTF> <files of HAIL_WORDS> [--json <folder of new words>]
Every text the tests saw is put into each language and measured in the room it had. The widths are of the game's own font, for Korean and Chinese
of a like one."""
import glob, json, os, re, sys
from PIL import ImageFont
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
S = r'"((?:[^"\\]|\\.)*)"'
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Hailstone", "Locales")
OTHER = {"koKR": "malgun.ttf", "zhCN": "msyh.ttc", "zhTW": "msjh.ttc", "ruRU": "times.ttf"}
args = sys.argv[1:]
extra = args.pop(args.index("--json") + 1) if "--json" in args else None
args = [a for a in args if a != "--json"]
cache = {}


def width(text, size, lang):
    text = re.sub(r"\|T[^|]*\|t|\|A[^|]*\|a", "WW", re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", text))
    n = 0
    for run in re.findall(r"[\u0000-\u024f\u2000-\u206f]+|[^\u0000-\u024f\u2000-\u206f]+", text):
        f = args[0] if ord(run[0]) < 0x250 or 0x2000 <= ord(run[0]) < 0x2070 else OTHER.get(lang, "malgun.ttf")
        if (f, size) not in cache:
            cache[f, size] = ImageFont.truetype(f, round(size * 8))
        n += cache[f, size].getlength(run) / 8
    return n


def pack(lang):
    unq = lambda s: s.replace('\\"', '"').replace("\\n", "\n")
    d = {unq(k): unq(v) for k, v in re.findall(r"^L\[" + S + r"\]\s*=\s*" + S, open(os.path.join(ROOT, lang + ".lua"), encoding="utf-8").read(), re.M)}
    if extra:
        d.update(json.load(open(os.path.join(extra, lang + ".json"), encoding="utf-8")))
    forms = []
    for k, v in d.items():
        if re.search("%[sd]", k) and re.search("[A-Za-z]", re.sub("%[sd]", "", k)):
            rx = re.sub(r"%(?:\d\\?\$)?s", "(.+?)", re.sub(r"%(?:\d\\?\$)?d", r"(\\d+)", re.escape(k).replace(r"\%", "%"))).replace("%%", "%")
            forms.append((re.compile("^" + rx + "$"), v, len(k)))
    forms.sort(key=lambda f: -f[2])
    return d, forms


def turned(text, p):
    d, forms = p
    def one(t):
        if t in d:
            return d[t]
        for rx, v, _ in forms:
            m = rx.match(t)
            if m:
                i = [0]
                def put(x):
                    i[0] += 1
                    return one(m.group(int(x.group(1)) if x.group(1) else i[0]))
                try:
                    return re.sub(r"%(?:(\d)\$)?[sd]", put, v).replace("%%", "%")
                except IndexError:
                    return v
        return t
    text = re.sub(r"\|T[^|]*Gold[^|]*\|t (\d+)\|T[^|]*Silver[^|]*\|t", "|TInterface:0|t\\1|TInterface:0|t", text)
    if text in d:
        return d[text]
    whole = one(text) if "  " not in text else text
    return whole if whole != text else "".join(x if re.match(r"^(?:\s{2,}|\|.*)$", x) else one(x) for x in re.split(r"(\s{2,}|\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t)", text) if x)


seen = set()
for path in args[1:]:
    for line in open(path, encoding="utf-8"):
        if line.startswith("F\t"):
            _, size, room, lines, button, text = line.rstrip("\n").split("\t", 5)
            seen.add((float(size), int(room), int(lines), button == "1", text.replace("\\n", "\n")))
langs = sorted(os.path.basename(p)[:-4] for p in glob.glob(os.path.join(ROOT, "*.lua")))
total = 0
for lang in ["enUS"] + langs:
    p = pack(lang) if lang != "enUS" else ({}, [])
    bad = {}
    for size, room, lines, button, text in seen:
        t = turned(text, p) if lang != "enUS" else text
        if lang != "enUS" and t == text or not lines or room < 4:
            continue
        w = width(t, size, lang)
        if w > room and lines == 1:  # (UI/Kit.lua takes one size smaller then)
            w = width(t, 10 if button or size <= 12 else 12, lang)
        if w > room * lines * (0.9 if lines > 1 else 1) + 1:
            key = re.sub(r"\d+", "#", t)
            bad[key] = max(bad.get(key, (0,)), (round(w / (room * lines), 2), room, text))
    total += len(bad)
    print("%s: %d too wide" % (lang, len(bad)))
    for t, (k, room, text) in sorted(bad.items(), key=lambda b: -b[1][0]):
        print("   %d%% of %d  %s  <- %s" % (k * 100, room, t, text))
sys.exit(total > 0)
