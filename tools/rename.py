"""Turn Wuber's engine files into Hailstone's: rename what players see and what lives on
this PC (globals, frames, saved data, paths, commands), keep what goes over the network.

    python -I tools/rename.py <folder with Core, Net, Drive, Eats, Locales>

Run once on freshly copied upstream files. Running it again changes nothing.

Kept on purpose, so Hailstone and Wuber players can book each other:
  the addon message prefixes WUBER and WUBERT, the channel names (WuberNet, Wuber...,
  WuberStop), the "(Wuber)" note inside a ride request, the Group Finder note, and the
  internal field names (wuberRide, wuberVer, ...).
"""
import pathlib
import re
import sys

# exact names that live only on this PC
LOCAL = [
    ("WuberDriveButton", "HailstoneDriveButton"),
    ("WuberDriveMini", "HailstoneDriveMini"),
    ("WuberMinimapButton", "HailstoneMinimapButton"),
    ("WuberBellCount", "HailstoneBellCount"),
    ('"WuberBell"', '"HailstoneBell"'),
    ("WuberFrame", "HailstoneFrame"),
    ("WuberDB", "HailstoneDB"),
    ("WuberAPI", "HailstoneAPI"),
    ("WUBER_AUTO_PUBLIC", "HAILSTONE_AUTO_PUBLIC"),
    ("WUBER_ALERT_WINDOW", "HAILSTONE_ALERT_WINDOW"),
    ("X-Wuber-Test-Build", "X-Hailstone-Test-Build"),
    ("AddOns\\\\Wuber\\\\", "AddOns\\\\Hailstone\\\\"),
    ('"Wuber[/\\\\]"', '"Hailstone[/\\\\]"'),
    ('"Wuber/(.+)$"', '"Hailstone/(.+)$"'),
    ("addon:wuber:book:", "addon:hailstone:book:"),
    ("|cffffffffWuber|r", "|cffffffffHailstone|r"),
    ('"Wuber: ', '"Hailstone: '),
]

# a string literal on one line
STRING = re.compile(r'"(?:[^"\\\n]|\\.)*"')
# the literal is text for a player: it is a translation key or value, or goes to print / alert
SHOWN = re.compile(r'(?:\bL\[|W\.L\[|W\.Lf\(|\bLf\(|W\.Print\(|\bsay\(|DR\.Alert\(|toast\(|LOCKED_LINE = |THANKS = )\s*$')
# network text that must stay as it is, whatever is around it
WIRE = re.compile(r'^"(?:WUBERT?|Wuber(?:Net|Stop)?|wubernet|\[Wuber\]|\[wuber(?: eats)?\]| ?\(Wuber\)|Wuber summons to %s|WuberHelperData|WuberLine|HasWuber|WuberHourActive)"$')


def shown_text(s):
    """Hailstone's words for a text a player reads."""
    s = s.replace("/wuber", "/hail")
    s = re.sub(r"\bWuber Eats\b", "Hailstone Food", s)
    s = re.sub(r"\bWUBER HOUR\b", "HAPPY HOUR", s)
    s = re.sub(r"\bWuber\b", "Hailstone", s)
    return s


def convert(text, is_locale):
    for old, new in LOCAL:
        text = text.replace(old, new)
    text = re.sub(r"(?m)^Wuber = W$", "Hailstone = W", text)
    out = []
    for line in text.split("\n"):
        if not re.search("wuber", line, re.I) or line.lstrip().startswith("--"):
            out.append(line)
            continue

        def swap(m):
            lit = m.group(0)
            if WIRE.match(lit) and not SHOWN.search(line[: m.start()]):
                return lit
            if is_locale or SHOWN.search(line[: m.start()]) or "/wuber" in lit:
                return shown_text(lit)
            return lit

        out.append(STRING.sub(swap, line))
    return "\n".join(out)


def main():
    root = pathlib.Path(sys.argv[1])
    changed = 0
    for f in sorted(root.rglob("*.lua")):
        raw = f.read_bytes().decode("utf-8")
        new = convert(raw, "Locales" in f.parts)
        if new != raw:
            f.write_bytes(new.encode("utf-8"))
            changed += 1
    print("changed", changed, "files")


if __name__ == "__main__":
    main()
