"""Reads the game's own art and fonts from the installed client, for tools/draw.py. Read only; nothing here is shipped.
CASC(wow_dir).name("Interface\\\\Icons\\\\INV_Misc_Rune_06.blp") -> bytes; .id(fileDataID) -> bytes; Atlas(casc)["Taxi_Frame_Green"] -> dict."""
import glob, os, struct, zlib, mmap
M = 0xffffffff
def jenkins(s):
    k = s.upper().replace('/', '\\').encode(); n = len(k); a = b = c = (0xdeadbeef + n) & M
    def rot(x, r): return ((x << r) | (x >> (32 - r))) & M
    i = 0
    while n - i > 12:
        x, y, z = struct.unpack_from('<III', k, i); a = (a + x) & M; b = (b + y) & M; c = (c + z) & M; i += 12
        a = (a - c) & M; a ^= rot(c, 4); c = (c + b) & M; b = (b - a) & M; b ^= rot(a, 6); a = (a + c) & M
        c = (c - b) & M; c ^= rot(b, 8); b = (b + a) & M; a = (a - c) & M; a ^= rot(c, 16); c = (c + b) & M
        b = (b - a) & M; b ^= rot(a, 19); a = (a + c) & M; c = (c - b) & M; c ^= rot(b, 4); b = (b + a) & M
    if n > i:
        x, y, z = struct.unpack('<III', k[i:].ljust(12, b'\0')); a = (a + x) & M; b = (b + y) & M; c = (c + z) & M
        c ^= b; c = (c - rot(b, 14)) & M; a ^= c; a = (a - rot(c, 11)) & M; b ^= a; b = (b - rot(a, 25)) & M
        c ^= b; c = (c - rot(b, 16)) & M; a ^= c; a = (a - rot(c, 4)) & M; b ^= a; b = (b - rot(a, 14)) & M
        c ^= b; c = (c - rot(b, 24)) & M
    return (c << 32) | b
def blte(d):
    assert d[:4] == b'BLTE'
    hs = struct.unpack('>I', d[4:8])[0]; out = []
    if hs == 0: parts = [(d[8:], 0)]
    else:
        n = struct.unpack('>I', b'\0' + d[9:12])[0]; pos = hs; parts = []
        for i in range(n):
            cs, ds = struct.unpack('>II', d[12 + i * 24:20 + i * 24]); parts.append((d[pos:pos + cs], ds)); pos += cs
    for p, ds in parts:
        t = p[:1]
        if t == b'N': out.append(p[1:])
        elif t == b'Z': out.append(zlib.decompress(p[1:]))
        elif t == b'F': out.append(blte(p[1:]))
        elif t == b'E': out.append(bytes(ds)) # locked by the maker: left out (DB2 skips such a section)
        else: raise ValueError('block ' + repr(t))
    return b''.join(out)
class CASC:
    def __init__(self, wow, product='wowf'):
        D = self.D = os.path.join(wow, 'Data')
        L = open(os.path.join(wow, '.build.info'), encoding='utf-8').read().splitlines(); H = [h.split('!')[0] for h in L[0].split('|')]
        row = next(r for r in (dict(zip(H, l.split('|'))) for l in L[1:]) if r['Product'] == product); self.version = row['Version']
        k = row['Build Key']; cfg = {}
        for l in open(os.path.join(D, 'config', k[:2], k[2:4], k)):
            if '=' in l: a, b = l.split('=', 1); cfg[a.strip()] = b.split()
        self.idx, best = {}, {}
        for f in glob.glob(os.path.join(D, 'data', '*.idx')): b = os.path.basename(f)[:2]; best[b] = max(best.get(b, ''), f)
        for f in best.values():
            d = open(f, 'rb').read(); p = (8 + struct.unpack_from('<I', d)[0] + 15) & ~15; n = struct.unpack_from('<I', d, p)[0]; p += 8
            for i in range(p, p + n - 17, 18): self.idx.setdefault(d[i:i + 9], (d[i + 9:i + 14], d[i + 14:i + 18]))
        self.maps = {}
        e = self.ekey(bytes.fromhex(cfg['encoding'][1])); ck, ek = e[3], e[4]; cp = struct.unpack('>H', e[5:7])[0] * 1024
        cn = struct.unpack('>I', e[9:13])[0]; sp = struct.unpack('>I', e[18:22])[0]; p = 22 + sp + cn * 32; self.enc = {}
        for i in range(cn):
            q = p + i * cp; end = q + cp
            while q < end - 6 and e[q]: n = e[q]; self.enc[e[q + 6:q + 22]] = e[q + 22:q + 38]; q += 22 + 16 * n
        self.root(self.ckey(bytes.fromhex(cfg['root'][0])))
    def ekey(self, k):
        o, s = self.idx[k[:9]]; v = int.from_bytes(o, 'big'); n, off = v >> 30, v & 0x3fffffff; s = int.from_bytes(s, 'little')
        with open(os.path.join(self.D, 'data', 'data.%03d' % n), 'rb') as f: f.seek(off); return blte(f.read(s)[30:])
    def ckey(self, k): return self.ekey(self.enc[k])
    def root(self, d):
        self.ids, self.names = {}, {}; p, ver = 0, 0
        if d[:4] in (b'TSFM', b'MFST'):
            hs, v = struct.unpack_from('<II', d, 4); p, ver = (hs, v) if hs < 100 else (12, 0)
        while p < len(d):
            n = struct.unpack_from('<I', d, p)[0]
            if ver >= 2: loc, c1, c2, c3 = struct.unpack_from('<IIIB', d, p + 4); p += 17; cf = c1 | c2 | (c3 << 17)
            else: cf, loc = struct.unpack_from('<II', d, p + 4); p += 12
            deltas = struct.unpack_from('<%dI' % n, d, p); p += 4 * n; ks = p; p += 16 * n; hashes = None
            if not cf & 0x10000000: hashes = struct.unpack_from('<%dQ' % n, d, p); p += 8 * n
            if not loc & 2 or cf & 0x80: 
                if loc & 2 == 0: continue
            fid = -1
            for i in range(n):
                fid += deltas[i] + 1; k = d[ks + 16 * i:ks + 16 * i + 16]; self.ids.setdefault(fid, k)
                if hashes: self.names.setdefault(hashes[i], fid)
    def id(self, i): return self.ckey(self.ids[i])
    def find(self, name): return self.names.get(jenkins(name))
    def name(self, n): i = self.find(n); return self.id(i) if i is not None else None
class DB2:
    """A client table: rows = { id: [fields] }; a string field is read with .text(row field position). parent = { id: relation }."""
    def __init__(self, d):
        assert d[:4] == b'WDC5'
        h = struct.unpack_from('<9I2H7I', d, 136); rc, fc, rs, st = h[:4]; flags, idx = h[9], h[10]; total, bpo, luc, fsi, cds, pds, sc = h[11:]
        p = 136 + 36 + 4 + 28; secs = [struct.unpack_from('<Q8I', d, p + 40 * i) for i in range(sc)]; p += 40 * sc
        p += 4 * total; info = [struct.unpack_from('<HHIIIII', d, p + 24 * i) for i in range(fsi // 24)]; p += fsi
        pal, com, pp, cp = [], [], p, p + pds
        for f in info:
            pal.append(pp); 
            if f[3] in (3, 4): pp += f[2]
            c = {}
            if f[3] == 2: c = dict(struct.unpack_from('<II', d, cp + 8 * i) for i in range(f[2] // 8)); cp += f[2]
            com.append(c)
        self.rows, self.parent, strs, base = {}, {}, {}, 0
        nrec = sum(s[2] for s in secs)
        for s in secs:
            key, off, n, ss, ore, ils, rds, omc, ctc = s; end = off + n * rs
            if key and not any(d[off:off + 64]): base += n; continue
            ids = struct.unpack_from('<%dI' % (ils // 4), d, end + ss) if ils else None
            q = end + ss + ils; copies = [struct.unpack_from('<II', d, q + 8 * i) for i in range(ctc)]; q += 8 * ctc + omc * 10
            rel = {}
            if rds:
                m = struct.unpack_from('<I', d, q)[0]
                for i in range(m): a, b = struct.unpack_from('<II', d, q + 12 + 8 * i); rel[b] = a
            for i in range(n):
                r = off + i * rs; big = int.from_bytes(d[r:r + rs], 'little'); row = []; rid = ids[i] if ids else None
                for j, f in enumerate(info):
                    v = big >> f[0] & (1 << f[1]) - 1
                    if f[3] == 0:
                        if f[1] > 32: v = [v >> 32 * k & M for k in range(f[1] // 32)]
                        elif f[1] == 32: strs[(rid if rid is not None else -1, j)] = r + f[0] // 8 - (nrec - base - n) * 0
                    elif f[3] == 2: v = com[j].get(rid, f[4])
                    elif f[3] == 3: v = struct.unpack_from('<I', d, pal[j] + 4 * v)[0]
                    elif f[3] == 4: v = list(struct.unpack_from('<%dI' % f[6], d, pal[j] + 4 * f[6] * v))
                    elif f[3] == 5 and v >> f[1] - 1: v -= 1 << f[1]
                    row.append(v)
                if rid is None: rid = row[idx]
                self.rows[rid] = row
                if i in rel: self.parent[rid] = rel[i]
                # a string's offset counts from its field over all records of the table
                self.at = getattr(self, 'at', {}); self.at[rid] = (r, end - (nrec - base - n) * rs, off, base)
            for a, b in copies:
                if b in self.rows: self.rows[a] = self.rows[b]; self.at[a] = self.at[b]
            base += n
        self.d, self.info, self.rs, self.nrec, self.secs = d, info, rs, nrec, secs
    def text(self, rid, j):
        r, _, off, base = self.at[rid]; o = self.rows[rid][j]
        if not o: return ''
        i = (r - off) // self.rs + base; pos = i * self.rs + self.info[j][0] // 8 + o - self.nrec * self.rs
        for s in self.secs:
            if pos < s[3]: q = s[1] + s[2] * self.rs + pos; return self.d[q:self.d.index(b'\0', q)].decode('utf-8', 'replace')
            pos -= s[3]
        return ''
class Art:
    """Pictures of the client: atlas(name), file(path or id), font(path). Kept as PNG in `keep` once read."""
    def __init__(self, wow, keep):
        import json
        self.wow, self.keep, self.c = wow, keep, None; os.makedirs(keep, exist_ok=True); j = os.path.join(keep, 'atlas.json')
        if not os.path.exists(j):
            c = self.casc(); a, m = DB2(c.id(897470)), DB2(c.id(897532)); out = {}
            for k, r in m.rows.items():
                s = a.rows.get(r[2])
                if s: out[m.text(k, 0).lower()] = [s[1], r[3], r[4], r[5], r[6], r[7], r[8], s[3], s[4]]
            json.dump(out, open(j, 'w'))
        self.atlases = json.load(open(j)); self.seen = {}
    def casc(self):
        self.c = self.c or CASC(self.wow); return self.c
    def raw(self, ref, ext):
        key = str(ref).replace('\\', '/').lower().replace('/', '__').rsplit('.', 1)[0]; p = os.path.join(self.keep, key + ext); no = p + '.none'
        if os.path.exists(p): return p
        if os.path.exists(no): return None
        c = self.casc(); d = None
        try:
            if str(ref).isdigit(): d = c.id(int(ref))
            else: 
                r = str(ref).replace('/', '\\'); d = c.name(r if '.' in r.rsplit('\\', 1)[-1] else r + ('.blp' if ext == '.png' else ext))
        except Exception as e: print('art', ref, repr(e))
        if d is None: open(no, 'w').close(); return None
        if ext == '.png':
            import io; from PIL import Image
            if d[:4] == b'BLP2' and d[8] == 3: w, h, off = struct.unpack_from('<III', d, 12); im = Image.frombytes('RGBA', (w, h), d[off:off + 4 * w * h], 'raw', 'BGRA')
            else: im = Image.open(io.BytesIO(d)).convert('RGBA')
            o = io.BytesIO(); im.save(o, 'PNG'); d = o.getvalue()
        t = '%s.%d' % (p, os.getpid()); open(t, 'wb').write(d) # (several pictures are drawn at once: never a half-written file)
        try: os.replace(t, p)
        except OSError: os.path.exists(p) and os.remove(t)
        return p
    def file(self, ref):
        from PIL import Image
        if ref not in self.seen: p = self.raw(ref, '.png'); self.seen[ref] = Image.open(p).convert('RGBA') if p else None
        return self.seen[ref]
    def atlas(self, name):
        a = self.atlases.get(str(name).lower())
        if not a: return None
        s = self.file(a[0]); return s and s.crop((a[3], a[5], a[4], a[6]))
