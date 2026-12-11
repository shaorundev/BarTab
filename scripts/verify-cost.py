"""Independent re-implementation of BarTab's cost: raw logs -> tokens -> price table -> cost,
then compared record by record with what the app stored. Reads only; run with `make verify-cost`.

Usage: verify-cost.py <pricing.json> <usage.sqlite>
A difference of 1 micro-dollar on some records is rounding (Python rounds half to even)."""
import glob, json, os, re, sqlite3, sys, collections
from datetime import datetime, timezone
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pbdump import parse

H = os.path.expanduser('~')
P = json.load(open(sys.argv[1]))
MODELS = {m['id']: m for m in P['models']}

def norm(name):
    s = name.lower().split('(')[0].strip()
    s = re.sub(r'[^0-9a-z]+', '-', s).strip('-')
    return s

def cost(model, day, inp, c5, c1, cr, out):
    m = MODELS.get(norm(model))
    if not m: return None
    e = next((e for e in m['prices'] if (e.get('from') is None or e['from'] <= day) and (e.get('until') is None or day <= e['until'])), None)
    if not e: return None
    r = e
    lc = e.get('longContext')
    if lc and inp + c5 + c1 + cr > lc['overPromptTokens']: r = lc
    d = inp * r['input'] + c5 * (r.get('cacheWrite5m') or r['input']) + c1 * (r.get('cacheWrite1h') or r['input']) + cr * r['cacheRead'] + out * r['output']
    return round(d)

def day(ts): return datetime.fromtimestamp(ts, timezone.utc).strftime('%Y-%m-%d')
def iso(s): return datetime.fromisoformat(s.replace('Z', '+00:00')).timestamp()

mine = {}   # (tool, key) -> (model, tokens tuple, cost)

# Claude Code: one record per message.id|requestId, the line with the most output
for f in glob.glob(H + '/.claude/projects/**/*.jsonl', recursive=True):
    for line in open(f, errors='replace'):
        if '"usage"' not in line: continue
        try: o = json.loads(line)
        except Exception: continue
        if o.get('type') != 'assistant': continue
        m = o.get('message') or {}; u = m.get('usage'); model = m.get('model') or ''
        if not u or model.startswith('<'): continue
        key = (m.get('id') or o.get('uuid') or '') + '|' + (o.get('requestId') or '')
        cc = u.get('cache_creation')
        c5, c1 = (cc.get('ephemeral_5m_input_tokens', 0), cc.get('ephemeral_1h_input_tokens', 0)) if cc else (u.get('cache_creation_input_tokens', 0), 0)
        t = (u.get('input_tokens', 0), c5, c1, u.get('cache_read_input_tokens', 0), u.get('output_tokens', 0))
        prev = mine.get((3, key))
        if prev is None or t[4] > prev[1][4]:
            mine[(3, key)] = (model, t, cost(model, day(iso(o['timestamp'])), *t))

# Codex: token_count events, skipping repeats of the same running total
for f in glob.glob(H + '/.codex/sessions/**/rollout-*.jsonl', recursive=True) + glob.glob(H + '/.codex/archived_sessions/**/rollout-*.jsonl', recursive=True):
    model = None; last_total = None
    for line in open(f, errors='replace'):
        if '"turn_context"' in line[:200]:
            try: model = json.loads(line)['payload'].get('model') or model
            except Exception: pass
            continue
        if '"token_count"' not in line[:200]: continue
        o = json.loads(line); info = (o.get('payload') or {}).get('info') or {}
        lt = info.get('last_token_usage')
        if not lt: continue
        total = (info.get('total_token_usage') or {}).get('total_tokens')
        if total is not None and total == last_total: continue
        last_total = total
        i, cr, out = lt.get('input_tokens', 0), lt.get('cached_input_tokens', 0), lt.get('output_tokens', 0)
        if info.get('last_usage_includes_reasoning') is False: out += lt.get('reasoning_output_tokens', 0)
        if i == 0 and cr == 0 and out == 0: continue   # context-size report after compaction
        key = '%s|%s|%s|%s' % (o['timestamp'], total if total is not None else -1, i, out)
        t = (max(0, i - cr), 0, 0, cr, out)
        mine[(2, key)] = (model or 'unknown', t, cost(model or 'unknown', day(iso(o['timestamp'])), *t))

# Antigravity: gen_metadata request -> usage message field 4 (2 uncached in, 5 cached in, 3 out)
db_ts = {}
app = sqlite3.connect(sys.argv[2])
for k, ts in app.execute('select dedupe, ts from requests where tool = 1'): db_ts[k] = ts
for f in glob.glob(H + '/.gemini/antigravity*/conversations/*.db'):
    conv = os.path.basename(f)[:-3]
    con = sqlite3.connect(f'file:{f}?mode=ro&immutable=1', uri=True)
    try: rows = con.execute('select idx, data from gen_metadata').fetchall()
    except Exception: continue
    for idx, d in rows:
        top = parse(d) or []
        f1 = [v for fn, t, v in top if fn == 1]
        if not f1: continue
        m = parse(f1[0]) or []
        name = next((v.decode() for fn, t, v in m if fn == 21 and isinstance(v, bytes) and v), None) or next((v.decode() for fn, t, v in m if fn == 19 and isinstance(v, bytes)), 'unknown')
        u = next((parse(v) for fn, t, v in m if fn == 4 and isinstance(v, bytes)), None) or []
        fv = {fn: v for fn, t, v in u if not isinstance(v, bytes)}
        key = '%s:%d' % (conv, idx)
        if key not in db_ts: continue   # timestamp comes from steps; compare only what both sides have
        t = (fv.get(2, 0), 0, 0, fv.get(5, 0), fv.get(3, 0))
        mine[(1, key)] = (name, t, cost(name, day(db_ts[key]), *t))

# Compare with the app's database, record by record
theirs = {}
for tool, k, model, i, c5, c1, cr, out, cm in app.execute('select tool, dedupe, model, input, cache_write_5m, cache_write_1h, cache_read, output, cost_micros from requests'):
    theirs[(tool, k)] = (model, (i, c5, c1, cr, out), cm)

names = {1: 'Antigravity', 2: 'Codex', 3: 'Claude Code'}
for tool in (1, 2, 3):
    a = {k: v for k, v in mine.items() if k[0] == tool}
    b = {k: v for k, v in theirs.items() if k[0] == tool}
    both = a.keys() & b.keys()
    tok_diff = [k for k in both if a[k][1] != b[k][1]]
    cost_diff = [k for k in both if a[k][2] != b[k][2]]
    sa = sum(a[k][2] or 0 for k in both); sb = sum(b[k][2] or 0 for k in both)
    parts = [0] * 5; pc = [0.0] * 5
    for k in both:
        model, t, c = a[k]
        m = MODELS.get(norm(model))
        if not m or c is None: continue
        for j in range(5): parts[j] += t[j]
    print('== %s: only in logs %d, only in app %d, compared %d' % (names[tool], len(a.keys() - b.keys()), len(b.keys() - a.keys()), len(both)))
    print('   token mismatches %d, cost mismatches %d' % (len(tok_diff), len(cost_diff)))
    print('   cost: independent $%.2f  app $%.2f' % (sa / 1e6, sb / 1e6))
    print('   priced tokens: input %d, cache write 5m %d, cache write 1h %d, cache read %d, output %d' % tuple(parts))
    for k in (tok_diff + cost_diff)[:3]: print('   e.g.', k[1][:60], a[k], b[k])
    un = collections.Counter(a[k][0] for k in both if a[k][2] is None)
    if un: print('   unpriced:', dict(un))
