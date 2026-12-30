"""docs/stories.md from the titles of the stories themselves: python tools/stories.py [YYYY-MM-DD]"""
import glob, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
GROUPS = [
    ("Rider", ["rider_test", "money_test", "any_price_test", "chat_offers_test", "languages_test"]),
    ("Warlock", ["warlock_test", "gather_test", "warlock_fixes_test"]),
    ("Clicker and group", ["on_test", "clicker_test", "group_test", "group_fixes_test"]),
    ("Mage", ["mage_test", "find_mage_test", "mage_fixes_test"]),
    ("With and without Wuber's channels, each played three ways", ["own_channel_test"]),
]
TITLE = re.compile(r'^\s*story\("((?:[^"\\]|\\.)*)"', re.M)


def titles(name):
    text = open(os.path.join(ROOT, "tests", "stories", name + ".lua"), encoding="utf-8").read()
    return [t.replace('\\"', '"').rstrip(', ') for t in TITLE.findall(text)]


def main():
    have = {os.path.basename(p)[:-4] for p in glob.glob(os.path.join(ROOT, "tests", "stories", "*_test.lua"))}
    named = {n for _, names in GROUPS for n in names}
    if have != named:
        sys.exit("Not in GROUPS, or gone: " + ", ".join(sorted(have ^ named)))
    out, total = [], 0
    for role, names in GROUPS:
        out.append("\n## " + role)
        for n in names:
            found = titles(n)
            total += len(found)
            out.append("\n[%s](../tests/stories/%s.lua)\n" % (n, n))
            out += ["- " + t[0].upper() + t[1:] for t in found]
    date = sys.argv[1] if len(sys.argv) > 1 else None
    head = ["# Stories", "", "Each story is played from start to end by made-up players in a small copy of the game. They only look at the screen, "
            "click, type, trade, walk, reload and log out. What each one sees is checked at every step, and so is the gold.", "",
            "Run: `lua5.1 tests/run.lua --files=stories`", "",
            "%d stories%s." % (total, ", all passing on " + date if date else ""), "",
            "Beside them, AI players use the addon like people who have never seen it: [PLAY.md](../tests/PLAY.md). What they find becomes a story."]
    open(os.path.join(ROOT, "docs", "stories.md"), "w", encoding="utf-8", newline="\n").write("\n".join(head + out) + "\n")
    print(total, "stories")


main()
