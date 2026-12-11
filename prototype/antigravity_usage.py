#!/usr/bin/env python3
"""Antigravity local token usage, reverse-engineered from
~/.gemini/antigravity/conversations/<uuid>.db (SQLite, protobuf blobs).

Layout found (Antigravity 2.39, Dec 2026 — unofficial, may change):
  gen_metadata.data          one row per model request
    .1.4                     usage block
      .1  model enum         .2  input tokens (uncached)
      .5  cached input       .3  output total (= .9 visible + .10 thinking)
      .6  unknown, small     .7  response id
    .1.21 model display name, e.g. "Gemini 4 Neon (High)"
    .1.20 key/value pairs, incl. last_step_index
  steps.metadata.1.1         unix seconds of that step -> request time
"""
import collections, datetime, glob, os, sqlite3, sys


def _varint(b, i):
    r = s = 0
    while True:
        c = b[i]; i += 1
        r |= (c & 0x7F) << s; s += 7
        if c < 0x80:
            return r, i


def pb(b):
    """Decode one protobuf message level into {field: [values]}."""
    d, i = collections.defaultdict(list), 0
    try:
        while i < len(b):
            k, i = _varint(b, i)
            f, t = k >> 3, k & 7
            if t == 0:
                v, i = _varint(b, i)
            elif t == 2:
                n, i = _varint(b, i); v = b[i:i + n]; i += n
            elif t == 1:
                v = b[i:i + 8]; i += 8
            elif t == 5:
                v = b[i:i + 4]; i += 4
            else:
                break
            d[f].append(v)
    except IndexError:
        pass
    return d


def records(root=os.path.expanduser('~/.gemini/antigravity/conversations')):
    for db in glob.glob(os.path.join(root, '*.db')):
        con = sqlite3.connect(f'file:{db}?mode=ro', uri=True)
        try:
            step_ts = {}
            for idx, md in con.execute('select idx, metadata from steps'):
                s = pb(md or b'')
                if 1 in s:
                    step_ts[idx] = pb(s[1][0]).get(1, [None])[0]
            for (data,) in con.execute('select data from gen_metadata'):
                top = pb(data)
                if 1 not in top:
                    continue
                m = pb(top[1][0])
                if 4 not in m:
                    continue
                u = pb(m[4][0])
                g = lambda f: u.get(f, [0])[0] if isinstance(u.get(f, [0])[0], int) else 0
                kv = {}
                for x in m.get(20, []):
                    e = pb(x)
                    if 1 in e and 2 in e:
                        kv[e[1][0].decode(errors='replace')] = e[2][0].decode(errors='replace')
                ts = step_ts.get(int(kv.get('last_step_index', -1)))
                yield {
                    'conversation': os.path.basename(db)[:-3],
                    'time': datetime.datetime.fromtimestamp(ts) if ts else None,
                    'model': m[21][0].decode(errors='replace') if 21 in m else '?',
                    'input': g(2), 'cached': g(5), 'output': g(3),
                    'thinking': g(10), 'visible_output': g(9),
                }
        except sqlite3.Error as e:
            print(f'skip {db}: {e}', file=sys.stderr)
        finally:
            con.close()


if __name__ == '__main__':
    days = int(sys.argv[1]) if len(sys.argv) > 1 else 7
    since = datetime.date.today() - datetime.timedelta(days=days - 1)
    byday = collections.defaultdict(collections.Counter)
    bymodel = collections.defaultdict(collections.Counter)
    for r in records():
        if not r['time'] or r['time'].date() < since:
            continue
        for key in (byday[r['time'].date()], bymodel[r['model']]):
            key['req'] += 1
            for f in ('input', 'cached', 'output', 'thinking'):
                key[f] += r[f]
    fmt = lambda c: '  '.join(f'{k}={c[k]:>11,}' for k in ('req', 'input', 'cached', 'output', 'thinking'))
    print(f'== by day (last {days} days)')
    for d in sorted(byday):
        print(d, fmt(byday[d]))
    print('== by model')
    for m, c in sorted(bymodel.items(), key=lambda x: -x[1]['output']):
        print(f'{m:32}', fmt(c))
