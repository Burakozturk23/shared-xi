#!/usr/bin/env python3
"""Backfill missing senior club links and pre-2012/undated career_spells for existing V4 players.

Uses pinned Wikipedia infobox career snapshots:
  1. tools/data_platform_v4/patches/famous-players-careers-2026-11-23.json
  2. tools/data_platform_v4/patches/career-backfill-2026-12-03.json

Applies strict identity verification (exact normalized full name + birth year within +-1,
or unique club-overlap disambiguation when DB birth year is null) so zero homonyms collide.
Preserves all existing date-precision career_spells untouched; clamps pre-2012 extensions
to the existing spell's start_date so exact departure dates are never stretched.
"""
import collections
from contextlib import closing
import gzip
import hashlib
import json
import os
import pathlib
import re
import sqlite3
import tempfile
import unicodedata

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]

DB_GZ = ROOT / 'assets/runtime/linkball_game_data_v4.sqlite.gz'
MANIFEST = ROOT / 'assets/runtime/linkball_game_data_v4_manifest.json'
CLUBMAP = HERE / 'patches/famous-players-clubmap-2026-11-23.json'
SOURCES = [
    HERE / 'patches/famous-players-careers-2026-11-23.json',
    HERE / 'patches/career-backfill-2026-12-03.json',
]
REVISION = 'v4-2026-12-03.1'
LINK_SOURCE = 'reviewed:wiki-career-backfill:2026-12-03'

RESERVE_RE = re.compile(
    r'\b(B|II|III|U\d{2})\b|Atl[eè]tic$|Castilla|Primavera|Reserves?\b|Juvenil|Jong |Youth|Academy',
    re.I,
)
STRIP_CLUB_RE = re.compile(
    r'\b(fc|cf|sc|sk|fk|jk|ac|as|ss|ssc|ud|cd|rcd|rc|ogc|afc|bk|ik|if|sv|vfb|vfl|tsg|tsv|rb|'
    r'football club|f\.c\.|s\.k\.|j\.k\.|a\.s\.|c\.f\.|s\.c\.)\b',
    re.I,
)


def norm(s):
    s = str(s or '').lower().translate(str.maketrans({'ı': 'i', 'ß': 'ss', 'ø': 'o', 'ł': 'l', 'đ': 'd'}))
    s = ''.join(ch for ch in unicodedata.normalize('NFKD', s) if not unicodedata.combining(ch))
    return re.sub(r'[^a-z0-9]+', ' ', s).strip()


def club_norm(s):
    s = re.sub(r'\([^)]*\)', ' ', str(s or ''))
    s = norm(s)
    s = STRIP_CLUB_RE.sub(' ', s)
    return re.sub(r'\s+', ' ', s).strip()


def parse_years(raw):
    text = str(raw or '').strip()
    nums = re.findall(r'\d{4}', text)
    if not nums:
        return None, None
    s = int(nums[0])
    if len(nums) > 1:
        e = int(nums[1])
    elif text.endswith(('–', '-', '—')):
        e = None
    else:
        e = s
    if s < 1920 or s > 2026 or (e is not None and (e < s or e > 2027)):
        return None, None
    return s, e


def parse_apps(raw):
    m = re.search(r'\d+', str(raw or ''))
    return int(m.group(0)) if m else None


def sha256_bytes(b):
    return hashlib.sha256(b).hexdigest()


def apply():
    manifest = json.loads(MANIFEST.read_text(encoding='utf-8'))
    db_bytes = gzip.decompress(DB_GZ.read_bytes())
    before_sha = sha256_bytes(db_bytes)
    if before_sha != manifest['database']['sha256']:
        raise ValueError(f'Manifest hash mismatch: {before_sha} != {manifest["database"]["sha256"]}')

    cm = json.loads(CLUBMAP.read_text(encoding='utf-8'))
    titles_map, redirects = cm['titles'], cm['redirects']

    # Merge all career pages (later file supplements earlier without overwriting existing entries)
    pages = {}
    for src in SOURCES:
        if src.exists():
            data = json.loads(src.read_text(encoding='utf-8'))
            for k, v in data.get('pages', {}).items():
                pages.setdefault(k, v)

    with tempfile.TemporaryDirectory() as td:
        db_path = pathlib.Path(td) / 'v4.sqlite'
        db_path.write_bytes(db_bytes)
        with closing(sqlite3.connect(db_path)) as con, con:
            con.execute('PRAGMA foreign_keys=ON')
            orig_counts = {
                t: con.execute(f'SELECT COUNT(*) FROM {t}').fetchone()[0]
                for t in ('players', 'player_clubs', 'clubs', 'coaches', 'career_spells', 'transfers')
            }

            # Build club lookup (clubmap + fallback exact club name for senior clubs)
            club_rows = con.execute(
                'SELECT id, name, entity_type, gameplay_eligible, popularity_seed FROM clubs'
            ).fetchall()
            valid_clubs = {r[0] for r in club_rows}
            senior_by_norm = collections.defaultdict(list)
            for cid, cname, etype, elig, pop in club_rows:
                if etype == 'SENIOR' and elig and not RESERVE_RE.search(cname or ''):
                    k = club_norm(cname)
                    if len(k) >= 4:
                        senior_by_norm[k].append((pop or 0, cid))
            fallback_club = {
                k: sorted(v)[0][1] for k, v in senior_by_norm.items() if len(v) == 1
            }
            # Explicit high-value Turkish/European title aliases not in clubmap
            extra_club_aliases = {
                'Fenerbahçe S.K. (football)': 36,
                'Galatasaray S.K. (football)': 141,
                'Beşiktaş J.K.': 114,
                'Trabzonspor': 449,
                'Bursaspor': 20,
                'İstanbul Başakşehir F.K.': 6890,
                'Konyaspor': 2293,
                'Adana Demirspor': 3840,
                'Real Madrid CF': 418,
                'FC Barcelona': 131,
                'AFC Ajax': 610,
                'Inter Milan': 46,
                'A.C. Milan': 5,
                'AC Milan': 5,
                'LOSC Lille': 1082,
                'Lille OSC': 1082,
                'Al-Gharafa SC': 6297,
            }

            def resolve_club(row):
                lbl = row.get('label') or ''
                ttl = row.get('title') or ''
                if RESERVE_RE.search(lbl) or RESERVE_RE.search(ttl):
                    return None
                t = redirects.get(ttl, ttl)
                cid = (
                    titles_map.get(t)
                    or titles_map.get(ttl)
                    or extra_club_aliases.get(t)
                    or extra_club_aliases.get(ttl)
                )
                if cid and cid in valid_clubs:
                    return cid
                for candidate in (t, lbl):
                    k = club_norm(candidate)
                    if k in fallback_club:
                        return fallback_club[k]
                return None

            # Load existing players, aliases, clubs, spells
            players = {}
            by_name = collections.defaultdict(set)
            for pid, name, by, rank in con.execute(
                'SELECT p.id, p.name, pr.birth_year, p.selection_rank '
                'FROM players p LEFT JOIN profiles pr ON pr.player_id = p.id'
            ):
                players[pid] = {'name': name, 'by': by, 'rank': rank or 999999}
                by_name[norm(name)].add(pid)
            for pid, alias in con.execute('SELECT player_id, alias FROM player_aliases'):
                if pid in players:
                    by_name[norm(alias)].add(pid)

            existing_pc = collections.defaultdict(set)
            for pid, cid in con.execute('SELECT player_id, club_id FROM player_clubs'):
                existing_pc[pid].add(cid)

            existing_spells = collections.defaultdict(list)
            max_seq = collections.defaultdict(int)
            for pid, seq, cid, sd, ed in con.execute(
                'SELECT player_id, sequence, club_id, start_date, end_date FROM career_spells'
            ):
                existing_spells[pid].append((cid, sd or '', ed or ''))
                if seq > max_seq[pid]:
                    max_seq[pid] = seq

            all_known_clubs = {
                pid: existing_pc[pid] | {cid for cid, _, _ in existing_spells[pid]}
                for pid in players
            }

            # Strict identity match: each Wikipedia page -> at most one V4 player_id
            matched_pages = {}
            for wtitle, page in sorted(pages.items()):
                senior = page.get('senior') or []
                if not senior:
                    continue
                base = re.sub(r'\s*\([^)]*\)\s*$', '', wtitle).strip()
                cands = by_name.get(norm(base), set())
                if not cands and page.get('fullName'):
                    cands = by_name.get(norm(page['fullName']), set())
                if not cands:
                    continue
                bd = page.get('birthDate') or ''
                wby = int(bd[:4]) if re.match(r'\d{4}', bd) else None
                wclubs = {resolve_club(r) for r in senior} - {None}
                if not wclubs:
                    continue

                good = []
                for pid in cands:
                    dby = players[pid]['by']
                    overlap = len(wclubs & all_known_clubs.get(pid, set()))
                    if wby is not None and dby is not None:
                        if abs(wby - dby) <= 1 and (overlap >= 1 or len(cands) == 1):
                            good.append((overlap, 1, -players[pid]['rank'], pid))
                    elif overlap >= 1:
                        good.append((overlap, 0, -players[pid]['rank'], pid))
                if not good:
                    continue
                good.sort(reverse=True)
                if len(good) > 1 and good[0][0] == good[1][0] and good[0][1] == good[1][1]:
                    continue  # Ambiguous homonym
                best_pid = good[0][3]
                prev = matched_pages.get(best_pid)
                if prev is None or good[0][0] > prev[0]:
                    matched_pages[best_pid] = (good[0][0], wtitle, page)

            added_clubs = 0
            added_spells = 0
            touched_club_players = set()
            touched_spell_players = set()

            for pid, (_, wtitle, page) in sorted(matched_pages.items()):
                senior = page.get('senior') or []
                for row in senior:
                    cid = resolve_club(row)
                    if not cid:
                        continue
                    apps = parse_apps(row.get('apps'))
                    # Skip confirmed 0-appearance stints unless already linked in DB
                    if apps == 0 and cid not in all_known_clubs[pid]:
                        continue
                    s, e = parse_years(row.get('years'))
                    if cid not in existing_pc[pid]:
                        con.execute(
                            'INSERT OR IGNORE INTO player_clubs(player_id, club_id, trust, source) VALUES(?,?,2,?)',
                            (pid, cid, LINK_SOURCE),
                        )
                        existing_pc[pid].add(cid)
                        all_known_clubs[pid].add(cid)
                        added_clubs += 1
                        touched_club_players.add(pid)
                    if s is None:
                        continue
                    # Check existing career_spells for this same club
                    same_club = [
                        (sd, ed) for sc, sd, ed in existing_spells[pid] if sc == cid and sd
                    ]
                    if not same_club:
                        # Brand new spell for this club
                        max_seq[pid] += 1
                        sd_str = str(s)
                        ed_str = str(e) if e is not None else None
                        con.execute(
                            'INSERT INTO career_spells(player_id, sequence, club_id, start_date, end_date, confidence, appearances) '
                            'VALUES(?,?,?,?,?,?,?)',
                            (pid, max_seq[pid], cid, sd_str, ed_str, 'REVIEWED_YEAR', apps),
                        )
                        existing_spells[pid].append((cid, sd_str, ed_str or ''))
                        added_spells += 1
                        touched_spell_players.add(pid)
                    else:
                        # Check if this Wikipedia spell is either:
                        # (a) an earlier distinct stint (e.g. Volkan Sen Bursaspor 2007-2011 vs 2014-2015), OR
                        # (b) a truncated pre-2012 start of an existing 2012+ spell (e.g. Sneijder Inter 2009-2013 vs 2012-08-02..2012-09-26)
                        eff_e = e if e is not None else 2026
                        covered = False
                        clamp_end = None
                        for sd, ed in same_club:
                            sy = int(sd[:4])
                            ey = int(ed[:4]) if ed and re.match(r'\d{4}', ed) else 2026
                            if sy <= s + 1 and ey >= eff_e - 1:
                                covered = True
                                break
                            # Wikipedia spell starts at least 1 year earlier and overlaps existing spell's start
                            if s < sy and eff_e >= sy:
                                clamp_end = sd if (clamp_end is None or sd < clamp_end) else clamp_end
                        if covered:
                            continue
                        # Avoid adding a spell that starts inside an existing spell and only extends 1 year
                        if any(int(sd[:4]) <= s <= (int(ed[:4]) if ed and re.match(r'\d{4}', ed) else 2026) and eff_e <= (int(ed[:4]) if ed and re.match(r'\d{4}', ed) else 2026) + 1 for sd, ed in same_club):
                            continue
                        sd_str = str(s)
                        ed_str = clamp_end if clamp_end else (str(e) if e is not None else None)
                        if ed_str and ed_str[:4] < sd_str[:4]:
                            continue
                        max_seq[pid] += 1
                        con.execute(
                            'INSERT INTO career_spells(player_id, sequence, club_id, start_date, end_date, confidence, appearances) '
                            'VALUES(?,?,?,?,?,?,?)',
                            (pid, max_seq[pid], cid, sd_str, ed_str, 'REVIEWED_YEAR', apps),
                        )
                        existing_spells[pid].append((cid, sd_str, ed_str or ''))
                        added_spells += 1
                        touched_spell_players.add(pid)

            new_counts = {
                t: con.execute(f'SELECT COUNT(*) FROM {t}').fetchone()[0]
                for t in orig_counts
            }
            for table in ('players', 'clubs', 'coaches', 'transfers'):
                if new_counts[table] != orig_counts[table]:
                    raise ValueError(f'Unexpected mutation of {table}')
            for k, v in [
                ('player_club_rows', new_counts['player_clubs']),
                ('career_spell_rows', new_counts['career_spells']),
                ('data_revision', REVISION),
            ]:
                con.execute('INSERT OR REPLACE INTO metadata VALUES(?,?)', (k, str(v)))
            if con.execute('PRAGMA integrity_check').fetchone()[0] != 'ok':
                raise ValueError('SQLite integrity_check failed')
            if con.execute('PRAGMA foreign_key_check').fetchall():
                raise ValueError('SQLite foreign_key_check failed')
            career_players = con.execute('SELECT COUNT(DISTINCT player_id) FROM career_spells').fetchone()[0]

        after_bytes = db_path.read_bytes()
        after_sha = sha256_bytes(after_bytes)
        gz_bytes = gzip.compress(after_bytes, compresslevel=9, mtime=0)

        summary = {
            'id': REVISION,
            'baseSha256': before_sha,
            'outputSha256': after_sha,
            'matchedExistingPlayers': len(matched_pages),
            'addedClubLinks': added_clubs,
            'playersWithAddedClubs': len(touched_club_players),
            'addedCareerSpells': added_spells,
            'playersWithAddedSpells': len(touched_spell_players),
            'totalCareerPlayers': career_players,
        }
        manifest.setdefault('reviewedAdditions', []).append(summary)
        manifest['database'].update(
            sha256=after_sha,
            bytes=len(after_bytes),
            sizeMB=round(len(after_bytes) / 1024**2, 2),
        )
        manifest['counts'].update(career_players=career_players)
        manifest.update(revision=REVISION, updatedUtc='2026-12-03T16:00:00Z')

        tmp_gz = DB_GZ.with_suffix('.gz.tmp')
        tmp_gz.write_bytes(gz_bytes)
        os.replace(tmp_gz, DB_GZ)

        tmp_m = MANIFEST.with_suffix('.json.tmp')
        tmp_m.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        os.replace(tmp_m, MANIFEST)

    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    apply()
