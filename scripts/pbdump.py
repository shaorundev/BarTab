import sys

def varint(b, i):
    r = s = 0
    while True:
        c = b[i]; i += 1
        r |= (c & 0x7f) << s; s += 7
        if c < 0x80: return r, i

def parse(b):
    i, out = 0, []
    try:
        while i < len(b):
            k, i = varint(b, i)
            f, t = k >> 3, k & 7
            if f == 0: return None
            if t == 0: v, i = varint(b, i); out.append((f, 'v', v))
            elif t == 1: out.append((f, 'f64', b[i:i+8])); i += 8
            elif t == 5: out.append((f, 'f32', b[i:i+4])); i += 4
            elif t == 2:
                n, i = varint(b, i)
                if i + n > len(b): return None
                out.append((f, 'b', b[i:i+n])); i += n
            else: return None
        return out
    except IndexError:
        return None

def dump(b, path='', depth=0, maxd=8, strmax=60):
    msg = parse(b)
    if msg is None: return
    for f, t, v in msg:
        p = f'{path}.{f}' if path else str(f)
        if t == 'v': print(f'{p} = {v}')
        elif t == 'b':
            sub = parse(v) if depth < maxd and len(v) > 0 else None
            try:
                s = v.decode()
                printable = all(c.isprintable() or c in '\n\t' for c in s)
            except UnicodeDecodeError:
                printable = False
            if printable and (sub is None or len(v) < 3 or not all(c.isalnum() or c in ' ._-/' for c in s) is False):
                if printable and (sub is None or s.isprintable()):
                    print(f'{p} = "{s[:strmax]}"' + ('…' if len(s) > strmax else '') + f' ({len(v)}B)')
                    continue
            if sub is not None:
                dump(v, p, depth + 1, maxd, strmax)
            else:
                print(f'{p} = <{len(v)}B>')

if __name__ == '__main__':
    dump(open(sys.argv[1], 'rb').read())
