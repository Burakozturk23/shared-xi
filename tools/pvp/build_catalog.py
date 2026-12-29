#!/usr/bin/env python3
"""Private multiplayer snapshot from the same V4 relations as the solo bridge.

No API calls, inferred careers, or client-provided scoring evidence. Ratings are
gameplay ratings (ManagerRatingService), not externally verified player statistics.
"""
import collections, gzip, hashlib, itertools, json, math, pathlib, random, re, sqlite3, sys, unicodedata
from decimal import Decimal, ROUND_HALF_UP

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import fetch_coach_tenures as tenures  # noqa: E402  (club twin groups)
DB = ROOT / 'assets/runtime/linkball_game_data_v4.sqlite'
YEAR = 2026  # Versioned rating snapshot; never the client clock.
CLUB_OPTIONS = 90  # Club choices of every mode, best known first.
GRID_CLUBS = 50  # Grid axes, Random Grid pairs, Çinko and Random Five: the best known of them.
LOTO_MIN_RATING = 75  # Loto strip players: known names only (see loto_ok).
# Çinko country cells: football countries players know (as the bot board).
CINKO_COUNTRIES = ['Brazil', 'Argentina', 'France', 'Germany', 'Spain', 'England', 'Italy', 'Portugal',
    'Netherlands', 'Belgium', 'Croatia', 'Uruguay', 'Colombia', 'Turkey', 'Poland', 'Denmark', 'Sweden',
    'Switzerland', 'Serbia', 'Morocco', 'Senegal', 'Nigeria', 'Mexico', 'Japan', 'Scotland']
def key(s):
    s = str(s or '').lower().translate(str.maketrans({'ı':'i','ß':'ss','ø':'o','ł':'l','đ':'d'}))
    return ''.join(x for x in unicodedata.normalize('NFKD', s) if x.isalnum())
def clamp(v,a,b): return min(b,max(a,v))
def round_half_up_1(x):
    return float(Decimal.from_float(float(x)).quantize(Decimal('0.1'), rounding=ROUND_HALF_UP))
# Shown names of league criteria; the value stays the database spelling the
# engine matches.
LEAGUE_LABELS = {'premier league': 'Premier League', 'laliga': 'LaLiga', 'la liga': 'LaLiga',
    'serie a': 'Serie A', 'bundesliga': 'Bundesliga', 'ligue 1': 'Ligue 1', 'süper lig': 'Süper Lig',
    'eredivisie': 'Eredivisie', 'liga portugal': 'Liga Portugal', '1.lig': '1. Lig'}
def league_label(s):
    s = s.strip()
    return LEAGUE_LABELS.get(s.lower()) or ' '.join(w if any(ch.isupper() or ch.isdigit() for ch in w) else
        w[:1].upper() + w[1:] for w in s.split())
def league_score(s):
    s=s.lower()
    for words,score in [('premier league,la liga,laliga,serie a,bundesliga,ligue 1',95),
      ('championship,eredivisie,primeira,liga portugal,süper lig,super lig,superlig',72),
      ('belgian,jupiler,scottish,austrian,swiss,russian premier,russia,liga mx,mls,brasileirao,argentina',58)]:
        if any(w in s for w in words.split(',')): return score
    return 42 if s.strip() else 25
from functools import lru_cache
@lru_cache(maxsize=None)
def country(raw):
    # Same display aliases as CountryNames; cross-runtime vectors verify every alias.
    source=(ROOT/'lib/utils/country_names.dart').read_text(encoding='utf-8')
    block=source.split('_aliases = {',1)[1].split('};',1)[0]
    aliases={m.group(2):m.group(4) for m in re.finditer(r"(['\"])(.*?)\1\s*:\s*(['\"])(.*?)\3",block)}
    t=str(raw or '').strip();return aliases.get(t.lower().replace('ı','i'),t)
def position_group(pos,det):
    pos=(pos or '').strip().lower();det=(det or pos).strip().lower();raw=pos+' '+det
    if any(k in raw for k in ['goal','keeper','kaleci']) or pos in ['g','gk']:return 'GK'
    if any(k in raw for k in ['midfield','midfielder','orta saha','orta-saha']) or any(k in det for k in ['cdm','cam','cm','dm','am']) or pos in ['m','mf','mid']:return 'MID'
    if ' mid' in raw or raw.startswith('mid') or 'orta' in raw:return 'MID'
    if any(k in raw for k in ['strik','forw','forvet','second striker']) or any(k in det for k in ['cf','st']) or pos in ['f','fw','a','att']:return 'ATT'
    if ('wing' in raw and 'back' not in raw and 'wingback' not in raw and 'wing-back' not in raw) or 'winger' in raw or det in ['lw','rw']:return 'ATT'
    if 'attack' in raw and 'midfield' not in raw:return 'ATT'
    if any(k in raw for k in ['defen','centre-back','center-back','center back','centre back','full-back','fullback','full back','wing-back','wingback','wing back','stoper','bek','stopper']) or any(k in det for k in ['cb','lb','rb','lwb','rwb']) or pos in ['d','df','def']:return 'DEF'
    if 'back' in raw and 'mid' not in raw:return 'DEF'
    return 'MID'
SNAPSHOT_DAY = '2026-12-03'  # "Still there" (open end) for spells and tenures; never the build clock.
COACH_POOL = ROOT / 'tools/pvp/coach_pool.json'
COACH_TENURES = ROOT / 'tools/pvp/coach_tenures.json'
def spell_bounds(start, end, today=SNAPSHOT_DAY):
    """Normalize YYYY or YYYY-MM-DD spell bounds so year-precision spans match coaches cleanly."""
    s = (start or '')[:10]
    e = (end or today)[:10]
    sy, ey = len(s) == 4, bool(end) and len(e) == 4
    if sy and ey:
        if s == e:
            return s + '-01-01', e + '-12-31'
        return s + '-07-01', e + '-06-30'
    if sy:
        s = s + '-07-01'
        if e and e < s:
            s = start[:4] + '-01-01'
    if ey:
        e = e + '-06-30'
        if e < s:
            e = end[:4] + '-12-31'
    return s, e
def coach_members(spells_by_player, tenures, twins, today=SNAPSHOT_DAY):
    """{coachId: {playerId}}: a player spell at club C overlaps (>= 1 day) a tenure of the coach at C.

    spells_by_player: {pid: [(clubId, start 'YYYY-MM-DD', end or None)]}; twins: {primary: [other ids]}."""
    same = {o: k for k, v in twins.items() for o in v}
    by_club = collections.defaultdict(list)
    for pid, rows in spells_by_player.items():
        for club, start, end in rows:
            if start:
                s, e = spell_bounds(start, end, today)
                by_club[same.get(club, club)].append((pid, s, e))
    out = {}
    for coach, rows in tenures.items():
        out[coach] = {pid for t in rows for pid, s, e in by_club.get(t['clubId'], ())
                      if s <= (t['end'] or today) and t['start'] <= e}
    return out
def coach_axis(rng, n, coach_keys, club_keys):
    # n coach criteria plus clubs on one axis; the other axis never holds a coach (no coach x coach cell).
    return rng.sample(coach_keys, n) + rng.sample(club_keys, 3 - n)
def build():
    import tempfile
    db_gz = DB.with_suffix('.sqlite.gz')
    tmp_db = None
    if DB.exists():
        db_bytes = DB.read_bytes()
        db_path = DB
    else:
        db_bytes = gzip.decompress(db_gz.read_bytes())
        tmp_db = tempfile.NamedTemporaryFile(suffix='.sqlite', delete=False)
        tmp_db.write(db_bytes); tmp_db.close()
        db_path = pathlib.Path(tmp_db.name)
    db_sha256 = hashlib.sha256(db_bytes).hexdigest()
    c=sqlite3.connect(f'file:{db_path.as_posix()}?mode=ro',uri=True);c.row_factory=sqlite3.Row
    clubs={str(r['id']):dict(id=str(r['id']),name=r['name'],league=r['competition'] or '',
      country=r['country'] or '',badgeKey=r['badge_key'] or '',rank=r['popularity_seed'],
      selectable=r['entity_type']=='SENIOR' and bool(r['gameplay_eligible'])) for r in c.execute('select * from clubs')}
    links=collections.defaultdict(set);link_sources=collections.defaultdict(dict);countries=collections.defaultdict(list);aliases=collections.defaultdict(list);spells=collections.defaultdict(list)
    for r in c.execute('select * from player_clubs'):
        pid_i=r['player_id'];cid_s=str(r['club_id'])
        links[pid_i].add(cid_s);link_sources[pid_i][cid_s]=r['source'] or ''
    for r in c.execute('select * from player_countries order by player_id,ord'): countries[r['player_id']].append(r['country'])
    for r in c.execute('select * from player_aliases order by player_id,ord'): aliases[r['player_id']].append(r['alias'])
    dated=collections.defaultdict(list);spell_meta=collections.defaultdict(list)
    for r in c.execute('select * from career_spells order by player_id,sequence'):
        cid_s=str(r['club_id']);sd=r['start_date'] or '';ed=r['end_date'];apps=r['appearances']
        dated[str(r['player_id'])].append((cid_s,sd,ed))
        spell_meta[r['player_id']].append((cid_s,sd,ed,apps))
        start=re.search(r'\d{4}',sd);end=re.search(r'\d{4}',ed or '')
        if start: spells[r['player_id']].append((cid_s,int(start[0]),int(end[0]) if end else YEAR))
    raw_peaks={}
    players={}
    for r in c.execute('select p.*,pr.detailed_position from players p left join profiles pr on pr.player_id=p.id order by p.id'):
        if r['id'] in [34601,111961]: continue  # Same canonical shadow remaps as the V4 bridge.
        i=r['id'];ids=sorted(links[i]|{x for x,_,_ in spells[i]})
        ns=list(dict.fromkeys(country(n) for n in (countries[i] or ([r['country']] if r['country'] else [])) if country(n)))
        peak=r['peak_market_value'] or 0
        raw_peaks[str(i)]=peak
        leagues={clubs[x]['league'].strip().lower() for x in ids if x in clubs and clubs[x]['league'].strip()}
        if spells[i]:
            lig=[(league_score(clubs.get(x,{}).get('league','')),max(1,b-a+1)) for x,a,b in spells[i]]
            cs=clamp(max(sum(v*w for v,w in lig)/sum(w for _,w in lig),.85*max(v for v,_ in lig)),10,100)
            length=clamp((max(b for _,_,b in spells[i])-min(a for _,a,_ in spells[i]))*5,10,100)
        else:
            cs=clamp(sum(league_score(clubs.get(x,{}).get('league','')) for x in ids)/len(ids),10,100) if ids else 25
            length=clamp(len(ids)*8,10,100)
        national=15 if not ns else 70+20*clamp((peak-20e6)/80e6,0,1) if peak>=20e6 else 45+20*clamp(peak/20e6,0,1)
        all_ids=set(ids)|{x for x,_,_ in spells[i]}
        all_leagues={clubs[x]['league'].strip().lower() for x in all_ids if x in clubs and clubs[x]['league'].strip()}
        rating=.35*cs+.2*national+.15*length+.2*(clamp(12*math.log10(peak+1),5,100) if peak>0 else 5)+.1*clamp(len(all_ids)*12+len(all_leagues)*8,10,100)
        players[str(i)]={'id':str(i),'name':r['name'],'aliases':sorted(set(aliases[i])), 'clubs':ids,
          'countries':ns,'countryKeys':sorted({key(n) for n in ns}), 'leagues':sorted(leagues),
          'position':position_group(r['position'],r['detailed_position']),
          'rank':r['selection_rank'] or 999999,'rating':round_half_up_1(rating),'cost':18 if rating>=90 else 14 if rating>=80 else 10 if rating>=65 else 6,
          'linkClubs':sorted(all_ids),'linkLeagues':sorted(all_leagues)}
    # Teknik direktor: Wikidata/Wikipedia tenures (tools/pvp/fetch_coach_tenures.py) x dated spells.
    tenure_file=json.loads(COACH_TENURES.read_text(encoding='utf-8'))
    pool=json.loads(COACH_POOL.read_text(encoding='utf-8'))
    avatars={x['id']:x.get('avatarKey') for x in json.loads((ROOT/'assets/data/coaches_min.json').read_text(encoding='utf-8'))}
    by_coach=coach_members({i:v for i,v in dated.items() if i in players},tenure_file['coaches'],tenure_file.get('clubTwins',{}))
    for p in players.values(): p['coaches']=[]
    for coach in sorted(by_coach):
        for i in by_coach[coach]: players[i]['coaches'].append(coach)
    for p in players.values(): p['coaches'].sort()
    criteria={};members=collections.defaultdict(set)
    for coach in pool:
        cid=coach['coachId'];k='coach:'+cid
        if not by_coach.get(cid):continue
        criteria[k]={'id':k,'type':'coach','value':cid,'label':coach['name']}
        if avatars.get(cid):criteria[k]['avatarKey']=avatars[cid]
        members[k]=set(by_coach[cid])
    for i,p in players.items():
        for x in p['clubs']:
            if x in clubs and clubs[x]['selectable']:
                k='club:'+x;members[k].add(i);criteria[k]={'id':k,'type':'club','value':x,'label':clubs[x]['name']}
        for n in p['countries']:
            k='country:'+key(n)
            if key(n) in ['unknown','na','none','']: continue
            members[k].add(i);criteria[k]={'id':k,'type':'country','value':key(n),'label':n}
        for league in p['leagues']:
            k='league:'+key(league);members[k].add(i);criteria[k]={'id':k,'type':'league','value':league,'label':league_label(league)}
    # Club fame from the players: 4 per star (rank <= 300) plus 1 per well-known
    # player (rank <= 1000). The database's popularity seed left out Real Madrid
    # and let in Zorya Lugansk or Dundee United. A twin record ("PSG" beside
    # "Paris Saint-Germain") counts once, as its group's primary.
    def fame(k):
        ranks=[players[i]['rank'] for i in members[k]]
        return 4*sum(r<=300 for r in ranks)+sum(r<=1000 for r in ranks)
    primary=tenures.primaries({x:{**v,'links':len(members.get('club:'+x,()))} for x,v in clubs.items()})
    # Reserve and youth sides ("FC Barcelona Atlètic", "Real Madrid Castilla") never count.
    reserve=re.compile(r'\b(B|II|U\d{2})\b|Atl[eè]tic$|Castilla|Primavera|Reserves?\b|Juvenil|Jong ',re.I)
    for cid, cv in clubs.items():
        cv['fame'] = fame('club:' + cid)
        if reserve.search(cv['name']):
            cv['reserve'] = True

    def is_eligible_senior(cid):
        return cid in clubs and clubs[cid]['selectable'] and not clubs[cid].get('reserve')

    def is_suspect_open_spell(sd, ed, apps):
        return sd >= '2026-07-01' and not ed and not (apps and apps > 0)

    # Audit Miami FC (42814) vs Inter Miami CF (69261) and roster:worldcup26:2026-09-29 links.
    miami_overlap = []
    wc_sep29_links = 0
    wc_open_spells = 0
    for pid_i, p_links in link_sources.items():
        if '42814' in p_links and '69261' in p_links and str(pid_i) in players:
            miami_overlap.append((players[str(pid_i)]['rank'], players[str(pid_i)]['name']))
        wc_sep29_links += sum(1 for src in p_links.values() if src == 'roster:worldcup26:2026-09-29')
    for pid_i, s_list in spell_meta.items():
        wc_open_spells += sum(1 for _, sd, ed, apps in s_list if is_suspect_open_spell(sd, ed, apps))
    miami_overlap.sort()

    # Compute reliable senior primaryClubId and balanced auctionValue (leaving rating/cost untouched).
    primary_club_coverage = 0
    for pid_s, p in players.items():
        pid_i = int(pid_s)
        p_sources = link_sources.get(pid_i, {})
        has_both_miami = ('42814' in p['clubs'] and '69261' in p['clubs'])
        def map_miami(cid):
            return '69261' if has_both_miami and cid == '42814' else cid

        agg = {}
        top5_apps = 0
        for raw_cid, sd, ed, apps in spell_meta.get(pid_i, ()):
            cid = map_miami(raw_cid)
            if not is_eligible_senior(cid):
                continue
            suspect = (p_sources.get(raw_cid) == 'roster:worldcup26:2026-09-29') or is_suspect_open_spell(sd, ed, apps)
            a_val = max(0, int(apps or 0))
            sm = re.search(r'\d{4}', sd or '')
            em = re.search(r'\d{4}', ed or '')
            yr_span = max(1, (int(em[0]) if em else YEAR) - int(sm[0]) + 1) if sm else 0
            end_key = (ed[:10] if ed else SNAPSHOT_DAY)
            ent = agg.setdefault(cid, {'apps': 0, 'years': 0, 'latest': '', 'clean': False})
            if not suspect:
                ent['clean'] = True
            ent['apps'] += a_val
            ent['years'] += yr_span
            if end_key > ent['latest']:
                ent['latest'] = end_key
            if not suspect and league_score(clubs[cid]['league']) >= 90:
                top5_apps += a_val

        # Also count non-suspect clean/suspect filter per club
        clean_agg = {cid: v for cid, v in agg.items() if v['clean']}
        chosen_agg = clean_agg if clean_agg else agg

        # Remove suspect-only spells if non-suspect clubs exist for app counting
        primary_cid = None
        if chosen_agg:
            has_apps = any(v['apps'] > 0 for v in chosen_agg.values())
            def spell_key(item):
                cid, v = item
                cf = clubs[cid]['fame']
                ls = league_score(clubs[cid]['league'])
                if has_apps:
                    score = v['apps'] * (1.0 + 0.002 * ls) + min(v['years'], 12) * 4 + min(cf, 400) * 0.05
                    return (score, v['apps'], v['years'], cf, v['latest'], -int(cid))
                score = v['years'] * (ls / 50.0) + min(cf, 400) * 0.08
                return (score, cf, ls, v['years'], v['latest'], -int(cid))
            primary_cid = max(chosen_agg.items(), key=spell_key)[0]
        else:
            eligible_links = list(dict.fromkeys(map_miami(x) for x in p['clubs'] if is_eligible_senior(map_miami(x))))
            clean_links = [x for x in eligible_links if p_sources.get(x) != 'roster:worldcup26:2026-09-29']
            pool_links = clean_links if clean_links else eligible_links
            if pool_links:
                primary_cid = max(
                    pool_links,
                    key=lambda cid: (clubs[cid]['fame'], league_score(clubs[cid]['league']), -int(cid)),
                )
        if primary_cid is not None:
            p['primaryClubId'] = primary_cid
            primary_club_coverage += 1

        peak = raw_peaks.get(pid_s, 0)
        peak_m = int(round(peak / 1e6))
        if peak_m >= 20:
            p['peakM'] = peak_m
        max_lg = max((league_score(clubs[x]['league']) for x in p['clubs'] if x in clubs and is_eligible_senior(x)), default=0)
        if peak >= 180e6:
            peak_floor = 92 + round(min(3, (peak - 180e6) / 20e6 * 1.5 + (1 if max_lg >= 90 else 0)))
        elif peak >= 130e6:
            peak_floor = 88 + round((peak - 130e6) / 50e6 * 3)
        elif peak >= 90e6:
            peak_floor = 85 + round((peak - 90e6) / 40e6 * 3)
        elif peak >= 60e6:
            peak_floor = 81 + round((peak - 60e6) / 30e6 * 3)
        elif peak >= 35e6:
            peak_floor = 78 + round((peak - 35e6) / 25e6 * 2)
        else:
            peak_floor = 0
        primary_fame = clubs[primary_cid]['fame'] if primary_cid is not None else 0
        if peak == 0 and top5_apps >= 100 and p['rank'] <= 2500:
            apps_floor = clamp(round(78 + min(10, (top5_apps - 100) / 22) + (1 if primary_fame >= 150 else 0)), 78, 89)
        else:
            apps_floor = 0
        p['auctionValue'] = int(clamp(round(max(p['rating'], peak_floor, apps_floor)), 55, 97))

    club_keys=sorted((k for k in criteria if k.startswith('club:') and len(members[k])>=20 and
        primary.get(k[5:],k[5:])==k[5:] and not reserve.search(clubs[k[5:]]['name'])),
        key=lambda k:(-fame(k),k))[:CLUB_OPTIONS]
    # Grid boards (and Random Grid pairs) only use the best-known clubs.
    grid_club_keys=club_keys[:GRID_CLUBS]
    country_keys=sorted((k for k in criteria if k.startswith('country:') and len(members[k])>=40),key=lambda k:(-len(members[k]),k))[:45]
    league_keys=sorted((k for k in criteria if k.startswith('league:') and len(members[k])>=50),key=lambda k:(-len(members[k]),k))[:30]
    # A coach is board-eligible with 15+ players and 5+ of them among the 3000 best known.
    coach_keys=sorted(k for k in criteria if k.startswith('coach:') and len(members[k])>=15 and
        sum(1 for i in members[k] if players[i]['rank']<=3000)>=5)
    pairs=[]
    for a,b in list(itertools.combinations(club_keys,2))+list(itertools.product(club_keys,country_keys))+list(itertools.product(coach_keys,club_keys)):
        ids=members[a]&members[b]
        if len(ids)>=6: pairs.append({'id':a+'|'+b,'criteria':[a,b],'answers':sorted(ids)})
    # Grid: 300 boards; every cell has 3+ answers and one of them among the 3000 best-known players.
    # Coach criteria per board (owner): ~60% one, ~15% two, the rest none; coaches stay on one axis.
    rng=random.Random(191026);grids=[];seen=set()
    plan=[0]*75+[1]*180+[2]*45;random.Random(81126).shuffle(plan)
    known=lambda ids:any(players[i]['rank']<=3000 for i in ids)
    for attempt in range(400000):
        n=plan[len(grids)]
        axis=coach_axis(rng,n,coach_keys,grid_club_keys) if n else rng.sample(grid_club_keys,3)
        viable=[k for k in country_keys+grid_club_keys if k not in axis and all(len(members[k]&members[a])>=3 for a in axis)]
        if len(viable)<3:continue
        other=rng.sample(viable,3)
        rows,cols=(other,axis) if n and rng.random()<.5 else (axis,other)
        answers=[sorted(members[a]&members[b]) for a in rows for b in cols]
        if min(map(len,answers))<3 or not all(map(known,answers)):continue
        sig=(tuple(sorted(rows)),tuple(sorted(cols)))
        if sig in seen:continue
        used=set();witness=[]
        for ids in answers:
            options=sorted(set(ids)-used,key=lambda i:(players[i]['rank'],i))
            if not options:break
            witness.append(options[0]);used.add(options[0])
        if len(witness)!=9:continue
        seen.add(sig)
        grids.append({'id':'grid'+str(len(grids)), 'rows':rows,'cols':cols,'answers':answers,'witness':witness})
        if len(grids)==300:break
    assert len(grids)==300,'Insufficient solvable 3x3 boards'
    # Football Loto: 300 boards, 100 per tier. League cells come only from
    # well-known leagues; the tier sets how known the 16 players are; players
    # are stored shuffled, never aligned with the cell they answer.
    known_leagues=[k for k in ('league:'+key(x) for x in ['premier league','laliga','serie a','bundesliga',
        'ligue 1','süper lig','eredivisie','liga portugal','1.lig']) if k in criteria]
    assert len(known_leagues)>=8,known_leagues
    # Exactly pvp_engine.matches: a league cell matches only its stored value
    # ("la liga" and "laliga" share an id, but the engine checks one spelling).
    def fits(i,k):
        cr=criteria[k];p=players[i]
        return cr['value'] in (p['clubs'] if cr['type']=='club' else p['countryKeys'] if cr['type']=='country' else
            p['coaches'] if cr['type']=='coach' else p['leagues'])
    # Futbol Çinko: 200 boards. Each has 1-2 top-league cells, 5 well-known
    # country cells and the best-known (Grid) clubs for the rest; no small club
    # or rare country (they read as unknown). Every cell can be filled with a
    # different player, like the bot board.
    cinko_leagues=[k for k in known_leagues if k!='league:'+key('1.lig')]
    cinko_countries=[k for k in ('country:'+key(x) for x in CINKO_COUNTRIES) if k in country_keys]
    assert len(cinko_countries)>=18,cinko_countries
    def distinct(ks):
        owner={}
        def place(cell,seen):
            for i in sorted(members[ks[cell]]):
                if i in seen or not fits(i,ks[cell]):continue
                seen.add(i)
                if i not in owner or place(owner[i],seen):
                    owner[i]=cell;return True
            return False
        return all(place(cell,set()) for cell in range(len(ks)))
    crng=random.Random(311027);cinko=[]
    while len(cinko)<200:
        nl=crng.choice([1,2])
        ks=crng.sample(cinko_leagues,nl)+crng.sample(cinko_countries,5)
        ks+=crng.sample([k for k in grid_club_keys if k not in ks],25-len(ks));crng.shuffle(ks)
        if len(set(ks))==25 and distinct(ks):cinko.append({'id':'cinko'+str(len(cinko)),'criteria':ks})
    # Loto players are shown by name only: well known (rating, which the
    # database rank alone does not say: Fabio Tricarico ranks above Bernd Leno)
    # and with a name no other player carries ("Alex", "Diego").
    name_count=collections.Counter(p['name'] for p in players.values())
    loto_ok=lambda i:players[i]['rating']>=LOTO_MIN_RATING and name_count[players[i]['name']]==1
    lrng=random.Random(311026);loto=[]
    for tier,limit in [('easy',1500),('medium',4000),('hard',12000)]:
        made=0
        while made<100:
            # Like Çinko: the best-known clubs, football countries and top leagues only.
            ks=lrng.sample(grid_club_keys,8)+lrng.sample(cinko_countries,4)+lrng.sample(cinko_leagues,4);lrng.shuffle(ks)
            ids=[]
            for k in ks:
                opts=sorted(i for i in members[k]-set(ids) if players[i]['rank']<=limit and loto_ok(i) and fits(i,k))
                if not opts:break
                ids.append(lrng.choice(opts))
            if len(ids)!=16:continue
            fit=[sum(fits(i,k) for k in ks) for i in ids]
            loto.append({'id':f'loto-{tier}-{made}','tier':tier,'criteria':ks,
                'players':sorted(ids,key=lambda i:hashlib.sha256((tier+str(made)+i).encode()).hexdigest()),
                'validCellsPerPlayer':round(sum(fit)/16,2)})
            made+=1
    # Random Five: 300 checked boards of 5 of the best-known (Grid) clubs. Each
    # has a player who played for 4 of them, at least 4 players with 3+ and 20
    # with 2+ (random sets of 5 clubs rarely have anyone above 2).
    keyset=set(grid_club_keys)
    seed_players=sorted(i for i,p in players.items() if len({'club:'+x for x in p['clubs']}&keyset)>=4)
    frng=random.Random(11126);five=[];seen=set()
    def five_counts(ks):
        n=collections.Counter()
        for k in ks:
            for i in members[k]:n[i]+=1
        return n
    while len(five)<300:
        own=sorted({'club:'+x for x in players[frng.choice(seed_players)]['clubs']}&keyset)
        ks=frng.sample(own,4);base=five_counts(ks)
        gain=sorted(((sum(1 for i in members[k] if base[i]),k) for k in grid_club_keys if k not in ks),reverse=True)[:5]
        ks.append(frng.choice(gain)[1]);frng.shuffle(ks)
        n=five_counts(ks);top=max(n.values())
        if tuple(sorted(ks)) in seen or top<4 or sum(v>=3 for v in n.values())<4 or sum(v>=2 for v in n.values())<20:
            continue
        seen.add(tuple(sorted(ks)));five.append({'id':'five'+str(len(five)),'clubs':ks})
    data={'schema':1,'databaseSha256':db_sha256,'ratingYear':YEAR,
      'players':players,'clubs':clubs,'criteria':criteria,'pairs':pairs,'grids':grids,'cinko':cinko,'loto':loto,'five':five,
      'clubOptions':club_keys,'gridClubs':grid_club_keys,'countryOptions':country_keys,'shadowIds':{'34601':'631002','111961':'1650'}}
    body=json.dumps(data,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()
    data['version']='pvp-v1-'+hashlib.sha256(body).hexdigest()[:16]
    body=json.dumps(data,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()
    output=ROOT/'functions/config/pvp_catalog.json.gz';packed=gzip.compress(body,mtime=0)
    report={'version':data['version'],'databaseSha256':data['databaseSha256'],'players':len(players),
      'pairs':len(pairs),'grids':len(grids),'cinko':len(cinko),'loto':len(loto),
      'five':len(five),
      'coaches':len(coach_keys),'coachPairs':sum(1 for x in pairs if x['criteria'][0].startswith('coach:')),
      'gridsByCoachCount':{str(n):sum(1 for g in grids if sum(k.startswith('coach:') for k in g['rows']+g['cols'])==n) for n in range(3)},
      'cinkoLeagues':len(cinko_leagues),'cinkoCountries':len(cinko_countries),
      'lotoValidCellsPerPlayer':{t:round(sum(b['validCellsPerPlayer'] for b in loto if b['tier']==t)/100,2)
        for t in ['easy','medium','hard']},
      'relationPolicy':'Same player_clubs/countries as V4 solo bridge, no inferred negative careers',
      'trustCounts':dict(c.execute('select trust,count(*) from player_clubs group by trust').fetchall()),
      'clubMatchingAudit':{
        'primaryClubCoverage':primary_club_coverage,
        'miamiFcOverlapCount':len(miami_overlap),
        'miamiFcOverlapSample':[n for _,n in miami_overlap[:10]],
        'worldcup26Sep29Links':wc_sep29_links,
        'worldcup26OpenSpells':wc_open_spells,
      },
      'sourceReview':'Canonical snapshot parity is not an independent external source audit.'}
    c.close()
    if tmp_db is not None: pathlib.Path(tmp_db.name).unlink(missing_ok=True)
    audit=ROOT/'docs/pvp/data-audit.json';report_text=json.dumps(report,ensure_ascii=False,indent=2)+'\n'
    if '--check' in sys.argv:
        assert gzip.decompress(output.read_bytes())==body,'PvP catalog drift'
        assert audit.read_text(encoding='utf-8')==report_text,'PvP audit drift'
    else: output.write_bytes(packed);audit.write_text(report_text,encoding='utf-8',newline='\n')
    print(report_text, 'Compressed bytes:',len(packed))
if __name__=='__main__':build()
