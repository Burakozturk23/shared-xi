#!/usr/bin/env python3
"""Fetch Wikipedia senior careers for existing V4 players missing pre-2012 or dated spells.

Reuses fetch_wikipedia_careers.py's infobox parser and saves a pinned JSON snapshot under
tools/data_platform_v4/patches/career-backfill-2026-12-03.json so apply_career_backfill.py
runs completely offline and deterministically.
"""
import collections
import gzip
import json
import pathlib
import re
import sqlite3
import sys
import tempfile
import time
import unicodedata

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import fetch_wikipedia_careers as W  # noqa: E402

DB_GZ = ROOT / 'assets/runtime/linkball_game_data_v4.sqlite.gz'
CAT_GZ = ROOT / 'functions/config/pvp_catalog.json.gz'
FAMOUS_CAREERS = HERE / 'patches/famous-players-careers-2026-11-23.json'
CLUBMAP = HERE / 'patches/famous-players-clubmap-2026-11-23.json'
OUT = HERE / 'patches/career-backfill-2026-12-03.json'

TR_CLUBS = {
    36, 141, 114, 449, 20, 6890, 2381, 2293, 3205, 825,
    589, 10484, 524, 820, 868, 1467, 126, 3840, 152, 120, 833,
}
RESERVE_RE = re.compile(
    r'\b(B|II|III|U\d{2})\b|Atl[eè]tic$|Castilla|Primavera|Reserves?\b|Juvenil|Jong |Youth|Academy',
    re.I,
)


def norm(s):
    s = str(s or '').lower().translate(str.maketrans({'ı': 'i', 'ß': 'ss', 'ø': 'o', 'ł': 'l', 'đ': 'd'}))
    s = ''.join(ch for ch in unicodedata.normalize('NFKD', s) if not unicodedata.combining(ch))
    return re.sub(r'[^a-z0-9]+', ' ', s).strip()


def api_call(**params):
    import urllib.error
    import urllib.parse
    import urllib.request
    params.update(format='json', formatversion='2')
    url = W.API + '?' + urllib.parse.urlencode(params)
    for attempt in range(5):
        try:
            req = urllib.request.Request(url, headers=W.HEADERS)
            with urllib.request.urlopen(req, timeout=25) as r:
                return json.loads(r.read().decode('utf-8'))
        except urllib.error.HTTPError as e:
            if e.code != 429 or attempt == 4:
                raise
            time.sleep(int(e.headers.get('Retry-After') or 0) or 5 * (attempt + 1))
        finally:
            time.sleep(0.2)


def batch_fetch(titles):
    """Fetch Wikipedia infobox careers for a list of page titles in batches of 50."""
    out = {}
    uniq = sorted(set(t for t in titles if t))
    for i in range(0, len(uniq), 50):
        chunk = uniq[i:i + 50]
        try:
            q = api_call(
                action='query', prop='revisions', rvprop='ids|content', rvslots='main',
                redirects='1', titles='|'.join(chunk),
            )['query']
        except Exception as e:
            print(f'  warn batch {i}: {e}', file=sys.stderr, flush=True)
            time.sleep(2)
            continue
        hop = {x['from']: x['to'] for x in q.get('normalized', []) + q.get('redirects', [])}
        pages = {p['title']: p for p in q.get('pages', []) if not p.get('missing') and 'revisions' in p}
        for t in chunk:
            dest = hop.get(hop.get(t, t), hop.get(t, t))
            p = pages.get(dest)
            if not p:
                continue
            rev = p['revisions'][0]
            box = W.infobox(rev['slots']['main']['content'])
            if not box:
                continue
            f = W.fields(box)
            senior = W.senior(f)
            if not senior:
                continue
            out[t] = dict(
                title=p['title'],
                revid=rev['revid'],
                birthDate=W.born(f.get('birth_date', '')),
                fullName=W.clean(f.get('fullname', '')) or None,
                position=W.clean(f.get('position', '')) or None,
                senior=senior,
            )
    return out


def search_title(name, birth_year=None):
    """Fallback Wikipedia title lookup for diacritic-stripped or disambiguated names (e.g. Volkan Sen -> Volkan Şen)."""
    q = f'"{name}" footballer' + (f' {birth_year}' if birth_year else '')
    try:
        hits = api_call(action='query', list='search', srsearch=q, srlimit='3').get('query', {}).get('search', [])
    except Exception:
        return None
    target = norm(name)
    for h in hits:
        title = h.get('title', '')
        base = re.sub(r'\s*\([^)]*\)\s*$', '', title).strip()
        if norm(base) == target:
            return title
    return None


def main():
    famous = json.loads(FAMOUS_CAREERS.read_text(encoding='utf-8'))['pages']
    cm = json.loads(CLUBMAP.read_text(encoding='utf-8'))
    titles_map, redirects = cm['titles'], cm['redirects']
    cat = json.loads(gzip.decompress(CAT_GZ.read_bytes()))
    grid_clubs = {int(k.split(':')[1]) for k in cat['gridClubs']}

    def resolve_club(row):
        lbl, ttl = row.get('label') or '', row.get('title') or ''
        if RESERVE_RE.search(lbl) or RESERVE_RE.search(ttl):
            return None
        return titles_map.get(redirects.get(ttl, ttl)) or titles_map.get(ttl)

    with tempfile.NamedTemporaryFile(suffix='.sqlite') as tmp:
        tmp.write(gzip.decompress(DB_GZ.read_bytes()))
        tmp.flush()
        con = sqlite3.connect(tmp.name)
        cur = con.cursor()
        players = {}
        by_name = collections.defaultdict(set)
        aliases_by_pid = collections.defaultdict(list)
        for pid, name, by, rank in cur.execute(
            'SELECT p.id, p.name, pr.birth_year, p.selection_rank '
            'FROM players p LEFT JOIN profiles pr ON pr.player_id = p.id'
        ):
            players[pid] = {'name': name, 'by': by, 'rank': rank or 999999}
            by_name[norm(name)].add(pid)
        for pid, alias in cur.execute('SELECT player_id, alias FROM player_aliases'):
            if pid in players:
                by_name[norm(alias)].add(pid)
                aliases_by_pid[pid].append(alias)
        p_clubs = collections.defaultdict(set)
        for pid, cid in cur.execute('SELECT player_id, club_id FROM player_clubs'):
            p_clubs[pid].add(cid)
        for pid, cid in cur.execute('SELECT player_id, club_id FROM career_spells'):
            p_clubs[pid].add(cid)

        # Already strictly covered by famous-players-careers-2026-11-23.json
        covered = set()
        for wtitle, page in famous.items():
            base = re.sub(r'\s*\([^)]*\)\s*$', '', wtitle).strip()
            cands = by_name.get(norm(base), set())
            if not cands:
                continue
            wby = int(page['birthDate'][:4]) if page.get('birthDate') and re.match(r'\d{4}', page['birthDate']) else None
            wclubs = {resolve_club(r) for r in (page.get('senior') or [])} - {None}
            good = []
            for pid in cands:
                dby = players[pid]['by']
                overlap = len(wclubs & p_clubs[pid])
                if wby is not None and dby is not None:
                    if abs(wby - dby) <= 1:
                        good.append((overlap, -players[pid]['rank'], pid))
                elif overlap >= 1:
                    good.append((overlap, -players[pid]['rank'], pid))
            if len(good) == 1 or (len(good) > 1 and sorted(good, reverse=True)[0][0] > sorted(good, reverse=True)[1][0]):
                covered.add(sorted(good, reverse=True)[0][2])

        tr_sql = ','.join(map(str, sorted(TR_CLUBS)))
        grid_sql = ','.join(map(str, sorted(grid_clubs)))
        rows = cur.execute(f'''
            SELECT DISTINCT p.id, p.name, pr.birth_year, p.selection_rank,
                   (SELECT MIN(start_date) FROM career_spells cs WHERE cs.player_id = p.id) AS min_s
            FROM players p LEFT JOIN profiles pr ON pr.player_id = p.id
            WHERE (
                (p.id IN (SELECT player_id FROM player_clubs WHERE club_id IN ({tr_sql})
                          UNION SELECT player_id FROM career_spells WHERE club_id IN ({tr_sql}))
                 AND (pr.birth_year IS NULL OR pr.birth_year <= 1993)
                 AND (min_s IS NULL OR min_s >= '2012-07-01')
                 AND (p.selection_rank IS NULL OR p.selection_rank <= 25000))
                OR
                (p.id IN (SELECT player_id FROM player_clubs WHERE club_id IN ({grid_sql})
                          UNION SELECT player_id FROM career_spells WHERE club_id IN ({grid_sql}))
                 AND (pr.birth_year IS NULL OR pr.birth_year <= 1992)
                 AND (min_s IS NULL OR min_s >= '2012-07-01')
                 AND (p.selection_rank IS NULL OR p.selection_rank <= 5000 OR min_s >= '2012-07-01'))
            )
            ORDER BY COALESCE(p.selection_rank, 999999)
        ''').fetchall()

    targets = [r for r in rows if r[0] not in covered]
    print(f'Targets to fetch: {len(targets)} (already covered: {len(covered)})', flush=True)

    # Pass 1a: direct player names + top alias
    base_titles = [
        'Xavi', 'Volkan Şen', 'Diego (footballer, born 1985)',
        'Adriano (footballer, born 1984)', 'Bruno Alves', 'Robinho', 'Ryan Donk',
    ]
    for pid, name, by, rank, min_s in targets:
        base_titles.append(name)
        for al in aliases_by_pid[pid][:1]:
            if al != name and len(al) >= 4:
                base_titles.append(al)

    print(f'Pass 1a batch fetching {len(set(base_titles))} base titles...', flush=True)
    fetched = batch_fetch(base_titles)
    print(f'Pass 1a got {len(fetched)} football biographies.', flush=True)

    # Pass 1b: disambiguated footballer titles ONLY for players that missed Pass 1a
    found_norms = {norm(re.sub(r'\s*\([^)]*\)\s*$', '', k)) for k in fetched}
    disambig_titles = []
    for pid, name, by, rank, min_s in targets:
        if norm(name) in found_norms:
            continue
        disambig_titles.append(f'{name} (footballer)')
        if by:
            disambig_titles.append(f'{name} (footballer, born {by})')
    print(f'Pass 1b batch fetching {len(set(disambig_titles))} disambiguated titles...', flush=True)
    fetched.update(batch_fetch(disambig_titles))
    print(f'After Pass 1b: {len(fetched)} football biographies.', flush=True)

    # Pass 2: fast search fallback for top 25 Big-6 missed TR players (avoids Wikipedia search 429)
    big6 = {36, 141, 114, 449, 20, 6890}
    found_norms = {norm(re.sub(r'\s*\([^)]*\)\s*$', '', k)) for k in fetched}
    tr_missed = [
        (rank or 999999, pid, name, by)
        for pid, name, by, rank, min_s in targets
        if norm(name) not in found_norms and (p_clubs[pid] & big6) and len(name.split()) >= 2
    ]
    tr_missed.sort()
    print(f'Pass 2 search fallback for {min(len(tr_missed), 25)}/{len(tr_missed)} missed Big-6 TR players...', flush=True)
    extra_titles = []
    for _, pid, name, by in tr_missed[:25]:
        t = search_title(name, by)
        if t and t not in fetched:
            extra_titles.append(t)
    if extra_titles:
        print(f'Pass 2 fetching {len(extra_titles)} resolved titles...', flush=True)
        fetched.update(batch_fetch(extra_titles))

    # Deduplicate by canonical page title
    by_title = {}
    for _, page in sorted(fetched.items()):
        by_title[page['title']] = page

    payload = {
        'source': 'en.wikipedia infobox senior careers backfill for existing V4 players (2026-12-03)',
        'pages': dict(sorted(by_title.items())),
    }
    OUT.write_text(json.dumps(payload, ensure_ascii=False), encoding='utf-8')
    print(f'Wrote {len(by_title)} verified football biographies to {OUT}', flush=True)


if __name__ == '__main__':
    main()
