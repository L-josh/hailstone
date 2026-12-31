#!/bin/sh
# tools/release.sh: dist/Hailstone-<version>.zip, the addon folder with its licence.
cd "$(dirname "$0")/.." || exit 1
v=$(sed -n 's/^## Version: *//p' Hailstone/Hailstone.toc | tr -d '\r')
mkdir -p dist
python - "$v" <<'P'
import sys, os, zipfile
z = zipfile.ZipFile('dist/Hailstone-%s.zip' % sys.argv[1], 'w', zipfile.ZIP_DEFLATED)
for d, _, fs in os.walk('Hailstone'):
    for f in sorted(fs):
        path = os.path.join(d, f)
        if f == 'Demo.lua': continue # (/hail test stays here)
        data = open(path, 'rb').read()
        if f == 'Hailstone.toc':
            lines = data.splitlines(True)
            data = b''.join(l for l in lines if l.strip() not in (b'#@do-not-package@', b'UI\\Demo.lua', b'#@end-do-not-package@'))
            assert len(data) < sum(map(len, lines))
        z.writestr(zipfile.ZipInfo.from_file(path, path.replace(os.sep, '/')), data, zipfile.ZIP_DEFLATED)
for f in ('LICENSE', 'NOTICE', 'NOTICE-WUBER', 'CHANGELOG.md'): z.write(f, 'Hailstone/' + f)
print(z.filename, len(z.namelist()), 'files')
P
