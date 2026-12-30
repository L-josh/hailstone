"""The words of the screens and what each language still lacks.

python tools/words.py                      how many are missing in each language
python tools/words.py missing deDE         the missing ones, one JSON string a line
python tools/words.py heard <files>         what the played tests asked for (HAIL_WORDS, tests/lib/wordlog.lua) and a language lacks
python tools/words.py table deDE <files>   every word of the screens and whispers with its translation, for a reader
python tools/words.py add deDE words.json  puts {"English": "translation"} into the language's file, over an old one
"""
import glob, json, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Hailstone")
FILES = ["*/*.lua"]
SKIP = {"UI/Demo.lua", "Core/Locale.lua"}
S = r'"((?:[^"\\]|\\.)*)"'
CALLS = [re.compile(r'\bL\[' + S + r'\]'), re.compile(r'\bLf\(' + S), re.compile(r'\bLC\(' + S + r'\s*,\s*' + S), re.compile(r'Plural\([^"]*?' + S + r'\s*,\s*' + S)]
TABLES = re.compile(r'(?:\blocal |\bUI\.)(?:NOT|SAY|\w*WHY|LEFT|OVER|\w*END|STATE|TAB) = \{(.*?)\n?\}', re.S)
CHOSEN = re.compile(r'\bL\[(?!")(.*?)\]')
LOOSE = [re.compile(r'"(%[sd] [a-z][a-z ]+)"'), re.compile(r'\bor ' + S + r'\]')]  # (words that reach L by a name)
WHISPERS = re.compile(r'^\t\w+ = ' + S + ',', re.M)  # (the texts of Drive/Chat.lua)
NOT_WORDS = {"?", "", "looks", "HeardAgain", "maxFood"}
PLAIN = ["Date", "Trip", "Player", "Gold"]  # (the heads of Trips)
ENTRY = re.compile(r'=\s*' + S)


def used():
    words = {w: "UI/Trips.lua" for w in PLAIN}
    for pattern in FILES:
        for path in sorted(glob.glob(os.path.join(ROOT, pattern))):
            rel = os.path.relpath(path, ROOT).replace("\\", "/")
            if rel in SKIP or rel.startswith("Locales/"):
                continue
            text = re.sub(r"(?m)^\s*--.*$", "", open(path, encoding="utf-8").read())
            for rx in CALLS:
                for m in rx.finditer(text):
                    for w in [": ".join(m.groups())] if "LC" in rx.pattern else m.groups():
                        words.setdefault(w, rel)
            for rx in LOOSE + ([WHISPERS] if rel == "Drive/Chat.lua" else []):
                for w in rx.findall(text):
                    words.setdefault(w, rel)
            for m in CHOSEN.finditer(text):
                for w in re.findall(S, m.group(1)):
                    if w[:1].isupper():
                        words.setdefault(w, rel)
            for m in TABLES.finditer(text):
                for w in ENTRY.findall(m.group(1)):
                    words.setdefault(w, rel)
    return {w: f for w, f in words.items() if w not in NOT_WORDS}


def pack(lang):
    path = os.path.join(ROOT, "Locales", lang + ".lua")
    text = open(path, encoding="utf-8", newline="").read()
    return path, text, set(re.findall(r'^L\[' + S + r'\]', text, re.M))


def main():
    langs = sorted(os.path.basename(p)[:-4] for p in glob.glob(os.path.join(ROOT, "Locales", "*.lua")))
    words = used()
    if len(sys.argv) < 3:
        for lang in langs:
            print(lang, len(set(words) - pack(lang)[2]), "of", len(words), "missing")
        return
    what, lang = sys.argv[1], sys.argv[2]
    if what == "heard":
        asked = set()
        for path in sys.argv[2:]:
            for line in open(path, encoding="utf-8"):
                kind, _, w = line.rstrip("\n").partition("\t")
                if kind == "K" and re.search("[A-Za-z]{2}", re.sub("%[sd]", "", w)):
                    asked.add(w.replace("\\", "\\\\").replace("\\\\n", "\\n").replace('"', '\\"'))
        for lang in langs:
            lack = sorted(asked - pack(lang)[2])
            print(lang, len(lack), "of", len(asked), "missing")
        if len(set(tuple(sorted(asked - pack(l)[2])) for l in langs)) == 1:
            langs = langs[:1]
        for lang in langs:
            for w in sorted(asked - pack(lang)[2]):
                print(lang, w)
        return
    path, text, have = pack(lang)
    if what == "table":
        asked = {l.rstrip("\n").split("\t", 1)[1] for p in sys.argv[3:] for l in open(p, encoding="utf-8") if l.startswith("K\t")}
        d = dict(re.findall(r'^L\[' + S + r'\]\s*=\s*' + S, text, re.M))
        for w, f in sorted(words.items(), key=lambda i: i[1]):
            if f.startswith("UI/") or w in asked or f in ("Net/Call.lua", "Net/Jobs.lua", "Net/Ports.lua", "Net/FindMage.lua", "Drive/Chat.lua", "Drive/Plan.lua", "Drive/Queue.lua", "Drive/Service.lua", "Drive/Net.lua", "Drive/Trade.lua"):
                print(f + "\t" + w + "\t" + d.get(w, "MISSING") + ("\t" + "few: " + d["plural few: " + w] if "plural few: " + w in d else ""))
        return
    if what == "missing":
        for w in words:
            if w not in have:
                print(json.dumps(w.replace('\\"', '"'), ensure_ascii=False) + "   " + words[w])
        return
    new = json.load(open(sys.argv[3], encoding="utf-8"))
    form = lambda s: sorted(re.sub(r"%\d\$", "%", f) for f in re.findall(r"%(?:\d\$)?[sd]|\{\w+\}|/(?:hail|leave|reload)", s))
    quote = lambda s: '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
    lines, bad = [], 0
    for en, to in new.items():
        if form(en.split(": ", 1)[-1] if en.startswith("plural few: ") else en) != form(to):
            bad += 1
            print("NOT ADDED, %s differ: " % "%s/%d", en, "->", to)
        else:
            line = "L[%s] = %s" % (quote(en), quote(to))
            if quote(en)[1:-1] in have:
                text = re.sub(r"^L\[" + re.escape(quote(en)) + r"\] = .*?(?=\r?$)", lambda _: line, text, count=1, flags=re.M)
            else:
                lines.append(line)
    nl = "\r\n" if "\r\n" in text else "\n"
    end = text.rstrip().rfind("end")
    mark = "-- Hailstone's own screens"
    block = ("" if mark in text else nl + mark + nl) + nl.join(lines) + nl
    open(path, "w", encoding="utf-8", newline="").write(text[:end] + block + text[end:])
    print(lang, len(lines), "added,", bad, "refused")


main()
