import 'dart:math' as math;

import '../utils/country_names.dart';
import '../utils/letter_duel_matcher.dart';
import 'runtime_v4/game_data_v4_database.dart';
import 'runtime_v4/game_data_v4_query_service.dart';

/// Lightweight immutable club metadata used by offline bot duels.
class BotClubInfo {
  const BotClubInfo({
    required this.id,
    required this.name,
    required this.league,
    this.badgeKey = '',
    this.fame = 0,
    this.selectable = true,
    this.reserve = false,
  });

  final int id;
  final String name;
  final String league;
  final String badgeKey;
  final int fame;
  final bool selectable;
  final bool reserve;

  Map<String, dynamic> toMap() => {
    'id': '$id',
    'name': name,
    'badgeKey': badgeKey,
  };
}

/// Auction candidate with server-parity `auctionValue` and senior `primaryClub`.
class BotAuctionCandidate {
  const BotAuctionCandidate({
    required this.id,
    required this.name,
    required this.position,
    required this.country,
    required this.primaryClub,
    required this.rank,
    required this.peakM,
    required this.value,
  });

  final int id;
  final String name;
  final String position;
  final String country;
  final BotClubInfo primaryClub;
  final int rank;
  final int peakM;
  final int value;

  Map<String, dynamic> toCardMap({required bool revealValue}) => {
    'id': '$id',
    'name': name,
    'position': position,
    'country': country,
    'club': primaryClub.toMap(),
    if (revealValue) 'value': value,
  };
}

/// Local letter duel player entry.
class BotLetterPlayer {
  const BotLetterPlayer({
    required this.id,
    required this.name,
    required this.aliases,
    required this.position,
    required this.country,
    this.primaryClub,
    required this.rank,
    required this.rating,
  });

  final int id;
  final String name;
  final List<String> aliases;
  final String position;
  final String country;
  final BotClubInfo? primaryClub;
  final int rank;
  final double rating;

  Map<String, dynamic> toCardMap() => {
    'id': '$id',
    'name': name,
    'country': country,
    'position': position,
    if (primaryClub != null) 'club': primaryClub!.toMap(),
  };
}

/// Injectable data contract so controllers run cleanly offline and in unit tests.
abstract class BotDuelDataSource {
  Future<List<BotAuctionCandidate>> loadAuctionCandidates();
  Future<List<BotLetterPlayer>> loadLetterPool();
  Future<BotLetterPlayer?> hydrateLetterPlayer(int id);
  Future<List<BotLetterPlayer>> searchLetterPlayers(
    String query, {
    int limit = 24,
  });
}

/// Local V4 SQLite data gateway (100% offline, zero Firebase/account dependency).
class V4BotDuelDataSource implements BotDuelDataSource {
  V4BotDuelDataSource._();

  static final V4BotDuelDataSource instance = V4BotDuelDataSource._();

  static const int _referenceYear = 2026;
  static const String _snapshotDay = '2026-12-03';
  static const int _miamiFcId = 42814;
  static const int _interMiamiId = 69261;

  static final RegExp _reserveClubRe = RegExp(
    r'\b(B|II|U\d{2})\b|Atl[eè]tic$|Castilla|Primavera|Reserves?\b|Juvenil|Jong ',
    caseSensitive: false,
  );
  static final RegExp _yearRe = RegExp(r'\d{4}');

  Map<int, BotClubInfo>? _clubsCache;
  List<BotAuctionCandidate>? _auctionCache;
  List<BotLetterPlayer>? _letterPoolCache;
  final Map<int, BotLetterPlayer> _hydratedLetterCache = {};

  GameDataV4Database get _db => GameDataV4Database.instance;

  static int _leagueScore(String s) {
    final lower = s.toLowerCase();
    for (final (words, score) in const <(List<String>, int)>[
      (
        [
          'premier league',
          'la liga',
          'laliga',
          'serie a',
          'bundesliga',
          'ligue 1',
        ],
        95,
      ),
      (
        [
          'championship',
          'eredivisie',
          'primeira',
          'liga portugal',
          'süper lig',
          'super lig',
          'superlig',
        ],
        72,
      ),
      (
        [
          'belgian',
          'jupiler',
          'scottish',
          'austrian',
          'swiss',
          'russian premier',
          'russia',
          'liga mx',
          'mls',
          'brasileirao',
          'argentina',
        ],
        58,
      ),
    ]) {
      if (words.any(lower.contains)) return score;
    }
    return s.trim().isNotEmpty ? 42 : 25;
  }

  static String _positionGroup(String? pos, String? det) {
    final p = (pos ?? '').trim().toLowerCase();
    final d = (det ?? p).trim().toLowerCase();
    final raw = '$p $d';
    if (['goal', 'keeper', 'kaleci'].any(raw.contains) ||
        p == 'g' ||
        p == 'gk') {
      return 'GK';
    }
    if (['midfield', 'midfielder', 'orta saha', 'orta-saha'].any(raw.contains) ||
        ['cdm', 'cam', 'cm', 'dm', 'am'].any(d.contains) ||
        p == 'm' ||
        p == 'mf' ||
        p == 'mid') {
      return 'MID';
    }
    if (raw.contains(' mid') ||
        raw.startsWith('mid') ||
        raw.contains('orta')) {
      return 'MID';
    }
    if (['strik', 'forw', 'forvet', 'second striker'].any(raw.contains) ||
        ['cf', 'st'].any(d.contains) ||
        p == 'f' ||
        p == 'fw' ||
        p == 'a' ||
        p == 'att') {
      return 'ATT';
    }
    if ((raw.contains('wing') &&
            !raw.contains('back') &&
            !raw.contains('wingback') &&
            !raw.contains('wing-back')) ||
        raw.contains('winger') ||
        d == 'lw' ||
        d == 'rw') {
      return 'ATT';
    }
    if (raw.contains('attack') && !raw.contains('midfield')) return 'ATT';
    if ([
          'defen',
          'centre-back',
          'center-back',
          'center back',
          'centre back',
          'full-back',
          'fullback',
          'full back',
          'wing-back',
          'wingback',
          'wing back',
          'stoper',
          'bek',
          'stopper',
        ].any(raw.contains) ||
        ['cb', 'lb', 'rb', 'lwb', 'rwb'].any(d.contains) ||
        p == 'd' ||
        p == 'df' ||
        p == 'def') {
      return 'DEF';
    }
    if (raw.contains('back') && !raw.contains('mid')) return 'DEF';
    return 'MID';
  }

  static Iterable<List<int>> _chunks(List<int> ids, {int size = 700}) sync* {
    for (var start = 0; start < ids.length; start += size) {
      final end = (start + size < ids.length) ? start + size : ids.length;
      yield ids.sublist(start, end);
    }
  }

  static String _placeholders(int n) => List.filled(n, '?').join(',');

  static bool _isEligibleSenior(BotClubInfo club) =>
      club.selectable && !club.reserve;

  static bool _isSuspectOpenSpell(String sd, String ed, int apps) =>
      sd.compareTo('2026-07-01') >= 0 && ed.isEmpty && apps <= 0;

  Future<Map<int, BotClubInfo>> _loadClubs() async {
    final cached = _clubsCache;
    if (cached != null) return cached;
    await _db.initialize();

    final fameRows = await _db.database.rawQuery('''
      SELECT pc.club_id,
             SUM(CASE WHEN p.selection_rank <= 300 THEN 4 ELSE 0 END) +
             SUM(CASE WHEN p.selection_rank <= 1000 THEN 1 ELSE 0 END) AS fame
      FROM player_clubs pc
      JOIN players p ON p.id = pc.player_id
      WHERE p.selection_rank BETWEEN 1 AND 1000
      GROUP BY pc.club_id
    ''');
    final fameByClub = <int, int>{
      for (final row in fameRows)
        (row['club_id'] as num).toInt(): (row['fame'] as num?)?.toInt() ?? 0,
    };

    final clubRows = await _db.database.rawQuery('''
      SELECT id, name, competition, badge_key, entity_type, gameplay_eligible
      FROM clubs
    ''');
    final out = <int, BotClubInfo>{};
    for (final row in clubRows) {
      final id = (row['id'] as num).toInt();
      final name = row['name']?.toString() ?? '';
      final entityType = row['entity_type']?.toString() ?? '';
      final eligible = ((row['gameplay_eligible'] as num?)?.toInt() ?? 0) != 0;
      out[id] = BotClubInfo(
        id: id,
        name: name,
        league: row['competition']?.toString() ?? '',
        badgeKey: row['badge_key']?.toString() ?? '',
        fame: fameByClub[id] ?? 0,
        selectable: entityType == 'SENIOR' && eligible,
        reserve: _reserveClubRe.hasMatch(name),
      );
    }
    _clubsCache = out;
    return out;
  }

  /// Exact parity with `tools/pvp/build_catalog.py` senior `primaryClubId` logic.
  ({BotClubInfo? primary, int top5Apps}) _selectPrimaryClub(
    Map<int, BotClubInfo> clubs,
    List<(int clubId, String source)> links,
    List<(int clubId, String startDate, String endDate, int appearances)> spells,
  ) {
    final sourceByClub = <int, String>{};
    final allClubIds = <int>{};
    for (final (cid, src) in links) {
      sourceByClub[cid] = src;
      allClubIds.add(cid);
    }
    for (final (cid, _, _, _) in spells) {
      allClubIds.add(cid);
    }
    final hasBothMiami =
        allClubIds.contains(_miamiFcId) && allClubIds.contains(_interMiamiId);
    int mapMiami(int cid) =>
        hasBothMiami && cid == _miamiFcId ? _interMiamiId : cid;

    final agg = <int, _ClubSpellAgg>{};
    var top5Apps = 0;

    for (final (rawCid, sd, ed, apps) in spells) {
      final cid = mapMiami(rawCid);
      final club = clubs[cid];
      if (club == null || !_isEligibleSenior(club)) continue;
      final suspect =
          sourceByClub[rawCid] == 'roster:worldcup26:2026-09-29' ||
          _isSuspectOpenSpell(sd, ed, apps);
      final aVal = apps > 0 ? apps : 0;
      final sm = _yearRe.firstMatch(sd);
      final em = _yearRe.firstMatch(ed);
      final yrSpan = sm == null
          ? 0
          : math.max(
              1,
              (em == null ? _referenceYear : int.parse(em.group(0)!)) -
                  int.parse(sm.group(0)!) +
                  1,
            );
      final endKey = ed.isNotEmpty
          ? (ed.length >= 10 ? ed.substring(0, 10) : ed)
          : _snapshotDay;
      final ent = agg.putIfAbsent(cid, _ClubSpellAgg.new);
      if (!suspect) ent.clean = true;
      ent.apps += aVal;
      ent.years += yrSpan;
      if (endKey.compareTo(ent.latest) > 0) ent.latest = endKey;
      if (!suspect && _leagueScore(club.league) >= 90) {
        top5Apps += aVal;
      }
    }

    final cleanAgg = <int, _ClubSpellAgg>{
      for (final e in agg.entries)
        if (e.value.clean) e.key: e.value,
    };
    final chosenAgg = cleanAgg.isNotEmpty ? cleanAgg : agg;

    int? primaryCid;
    if (chosenAgg.isNotEmpty) {
      final hasApps = chosenAgg.values.any((v) => v.apps > 0);
      double bestScore = -1e18;
      int bestApps = -1;
      int bestYears = -1;
      int bestFame = -1;
      int bestLs = -1;
      String bestLatest = '';
      int bestId = 1 << 30;
      for (final entry in chosenAgg.entries) {
        final cid = entry.key;
        final v = entry.value;
        final club = clubs[cid]!;
        final cf = club.fame;
        final ls = _leagueScore(club.league);
        final score = hasApps
            ? v.apps * (1.0 + 0.002 * ls) +
                  math.min(v.years, 12) * 4 +
                  math.min(cf, 400) * 0.05
            : v.years * (ls / 50.0) + math.min(cf, 400) * 0.08;
        final better =
            score > bestScore ||
            (score == bestScore &&
                (hasApps
                    ? (v.apps > bestApps ||
                          (v.apps == bestApps &&
                              (v.years > bestYears ||
                                  (v.years == bestYears &&
                                      (cf > bestFame ||
                                          (cf == bestFame &&
                                              (v.latest.compareTo(bestLatest) >
                                                      0 ||
                                                  (v.latest == bestLatest &&
                                                      cid < bestId))))))))
                    : (cf > bestFame ||
                          (cf == bestFame &&
                              (ls > bestLs ||
                                  (ls == bestLs &&
                                      (v.years > bestYears ||
                                          (v.years == bestYears &&
                                              (v.latest.compareTo(bestLatest) >
                                                      0 ||
                                                  (v.latest == bestLatest &&
                                                      cid < bestId))))))))));
        if (better) {
          primaryCid = cid;
          bestScore = score;
          bestApps = v.apps;
          bestYears = v.years;
          bestFame = cf;
          bestLs = ls;
          bestLatest = v.latest;
          bestId = cid;
        }
      }
    } else {
      final eligibleLinks = <int>[];
      final seen = <int>{};
      for (final (rawCid, _) in links) {
        final cid = mapMiami(rawCid);
        final club = clubs[cid];
        if (club != null && _isEligibleSenior(club) && seen.add(cid)) {
          eligibleLinks.add(cid);
        }
      }
      final cleanLinks = eligibleLinks
          .where((cid) => sourceByClub[cid] != 'roster:worldcup26:2026-09-29')
          .toList(growable: false);
      final pool = cleanLinks.isNotEmpty ? cleanLinks : eligibleLinks;
      if (pool.isNotEmpty) {
        pool.sort((a, b) {
          final ca = clubs[a]!;
          final cb = clubs[b]!;
          final fameCmp = cb.fame.compareTo(ca.fame);
          if (fameCmp != 0) return fameCmp;
          final lsCmp = _leagueScore(
            cb.league,
          ).compareTo(_leagueScore(ca.league));
          if (lsCmp != 0) return lsCmp;
          return a.compareTo(b);
        });
        primaryCid = pool.first;
      }
    }

    return (
      primary: primaryCid == null ? null : clubs[primaryCid],
      top5Apps: top5Apps,
    );
  }

  @override
  Future<List<BotAuctionCandidate>> loadAuctionCandidates() async {
    final cached = _auctionCache;
    if (cached != null) return cached;

    await _db.initialize();
    final clubs = await _loadClubs();

    final playerRows = await _db.database.rawQuery('''
      SELECT p.id, p.name, p.country, p.position, p.selection_rank,
             p.peak_market_value, pr.detailed_position
      FROM players p
      LEFT JOIN profiles pr ON pr.player_id = p.id
      WHERE p.id NOT IN (34601, 111961)
        AND TRIM(p.name) <> ''
        AND (p.selection_rank BETWEEN 1 AND 6000
             OR p.peak_market_value >= 20000000)
      ORDER BY p.selection_rank IS NULL, p.selection_rank, p.id
    ''');

    final ids = <int>[
      for (final row in playerRows) (row['id'] as num).toInt(),
    ];
    final linksByPlayer = <int, List<(int, String)>>{};
    final spellsByPlayer = <int, List<(int, String, String, int)>>{};
    final countriesByPlayer = <int, List<String>>{};

    for (final chunk in _chunks(ids)) {
      final marks = _placeholders(chunk.length);
      final linkRows = await _db.database.rawQuery(
        'SELECT player_id, club_id, source FROM player_clubs WHERE player_id IN ($marks)',
        chunk,
      );
      for (final r in linkRows) {
        final pid = (r['player_id'] as num).toInt();
        linksByPlayer.putIfAbsent(pid, () => []).add((
          (r['club_id'] as num).toInt(),
          r['source']?.toString() ?? '',
        ));
      }

      final spellRows = await _db.database.rawQuery(
        '''
        SELECT player_id, club_id, start_date, end_date, appearances
        FROM career_spells
        WHERE player_id IN ($marks)
        ORDER BY player_id, sequence
        ''',
        chunk,
      );
      for (final r in spellRows) {
        final pid = (r['player_id'] as num).toInt();
        spellsByPlayer.putIfAbsent(pid, () => []).add((
          (r['club_id'] as num).toInt(),
          r['start_date']?.toString() ?? '',
          r['end_date']?.toString() ?? '',
          (r['appearances'] as num?)?.toInt() ?? 0,
        ));
      }

      final countryRows = await _db.database.rawQuery(
        '''
        SELECT player_id, country
        FROM player_countries
        WHERE player_id IN ($marks)
        ORDER BY player_id, ord
        ''',
        chunk,
      );
      for (final r in countryRows) {
        final pid = (r['player_id'] as num).toInt();
        final raw = r['country']?.toString().trim() ?? '';
        if (raw.isEmpty) continue;
        final cName = CountryNames.canonical(raw);
        if (cName.isNotEmpty) {
          countriesByPlayer.putIfAbsent(pid, () => []).add(cName);
        }
      }
    }

    final candidates = <BotAuctionCandidate>[];
    for (final row in playerRows) {
      final pid = (row['id'] as num).toInt();
      final links = linksByPlayer[pid] ?? const <(int, String)>[];
      final spells = spellsByPlayer[pid] ?? const <(int, String, String, int)>[];
      final resolved = _selectPrimaryClub(clubs, links, spells);
      final primary = resolved.primary;
      if (primary == null) continue;

      final rank = (row['selection_rank'] as num?)?.toInt() ?? 999999;
      final peak = (row['peak_market_value'] as num?)?.toDouble() ?? 0.0;
      final peakM = (peak / 1e6).round();

      final ns = <String>[];
      final seenN = <String>{};
      final rawCountries = countriesByPlayer[pid];
      if (rawCountries != null && rawCountries.isNotEmpty) {
        for (final c in rawCountries) {
          if (seenN.add(c)) ns.add(c);
        }
      } else {
        final fallback = CountryNames.canonical(
          row['country']?.toString() ?? '',
        );
        if (fallback.isNotEmpty) ns.add(fallback);
      }

      final allIds = <int>{
        for (final (cid, _) in links) cid,
        for (final (cid, _, _, _) in spells) cid,
      };
      final dated = <(int, int, int)>[];
      for (final (cid, sd, ed, _) in spells) {
        final sm = _yearRe.firstMatch(sd);
        if (sm == null) continue;
        final em = _yearRe.firstMatch(ed);
        dated.add((
          cid,
          int.parse(sm.group(0)!),
          em == null ? _referenceYear : int.parse(em.group(0)!),
        ));
      }

      double cs;
      double length;
      if (dated.isNotEmpty) {
        var wSum = 0.0;
        var wTot = 0.0;
        var maxLig = 0.0;
        var minY = dated.first.$2;
        var maxY = dated.first.$3;
        for (final (cid, sy, ey) in dated) {
          final lig = _leagueScore(clubs[cid]?.league ?? '').toDouble();
          final w = math.max(1, ey - sy + 1).toDouble();
          wSum += lig * w;
          wTot += w;
          if (lig > maxLig) maxLig = lig;
          if (sy < minY) minY = sy;
          if (ey > maxY) maxY = ey;
        }
        cs = math.max(wSum / wTot, 0.85 * maxLig).clamp(10.0, 100.0);
        length = ((maxY - minY) * 5.0).clamp(10.0, 100.0);
      } else {
        if (allIds.isNotEmpty) {
          var sum = 0.0;
          for (final cid in allIds) {
            sum += _leagueScore(clubs[cid]?.league ?? '').toDouble();
          }
          cs = (sum / allIds.length).clamp(10.0, 100.0);
        } else {
          cs = 25.0;
        }
        length = (allIds.length * 8.0).clamp(10.0, 100.0);
      }

      final national = ns.isEmpty
          ? 15.0
          : peak >= 20e6
          ? 70.0 + 20.0 * ((peak - 20e6) / 80e6).clamp(0.0, 1.0)
          : 45.0 + 20.0 * (peak / 20e6).clamp(0.0, 1.0);
      final peakScore = peak > 0
          ? (12.0 * (math.log(peak + 1.0) / math.ln10)).clamp(5.0, 100.0)
          : 5.0;
      final leagues = <String>{
        for (final cid in allIds)
          if ((clubs[cid]?.league ?? '').trim().isNotEmpty)
            clubs[cid]!.league.trim().toLowerCase(),
      };
      final variety = (allIds.length * 12.0 + leagues.length * 8.0).clamp(
        10.0,
        100.0,
      );
      final rating =
          0.35 * cs +
          0.20 * national +
          0.15 * length +
          0.20 * peakScore +
          0.10 * variety;

      final maxLg = allIds
          .where((cid) => clubs[cid] != null && _isEligibleSenior(clubs[cid]!))
          .fold<int>(
            0,
            (acc, cid) => math.max(acc, _leagueScore(clubs[cid]!.league)),
          );
      int peakFloor = 0;
      if (peak >= 180e6) {
        peakFloor =
            92 +
            (((peak - 180e6) / 20e6 * 1.5) + (maxLg >= 90 ? 1 : 0))
                .clamp(0.0, 3.0)
                .round();
      } else if (peak >= 130e6) {
        peakFloor = 88 + ((peak - 130e6) / 50e6 * 3.0).round();
      } else if (peak >= 90e6) {
        peakFloor = 85 + ((peak - 90e6) / 40e6 * 3.0).round();
      } else if (peak >= 60e6) {
        peakFloor = 81 + ((peak - 60e6) / 30e6 * 3.0).round();
      } else if (peak >= 35e6) {
        peakFloor = 78 + ((peak - 35e6) / 25e6 * 2.0).round();
      }
      final appsFloor = peak <= 0 && resolved.top5Apps >= 100 && rank <= 2500
          ? (78 +
                    math.min(10.0, (resolved.top5Apps - 100) / 22.0) +
                    (primary.fame >= 150 ? 1 : 0))
                .round()
                .clamp(78, 89)
          : 0;
      final auctionValue = math
          .max(rating, math.max(peakFloor, appsFloor).toDouble())
          .round()
          .clamp(55, 97);

      if (auctionValue < 65) continue;
      candidates.add(
        BotAuctionCandidate(
          id: pid,
          name: row['name']?.toString() ?? '',
          position: _positionGroup(
            row['position']?.toString(),
            row['detailed_position']?.toString(),
          ),
          country: ns.join(' / '),
          primaryClub: primary,
          rank: rank,
          peakM: peakM >= 20 ? peakM : 0,
          value: auctionValue,
        ),
      );
    }

    _auctionCache = List<BotAuctionCandidate>.unmodifiable(candidates);
    return _auctionCache!;
  }

  @override
  Future<List<BotLetterPlayer>> loadLetterPool() async {
    final cached = _letterPoolCache;
    if (cached != null) return cached;

    await _db.initialize();
    final rows = await _db.database.rawQuery('''
      SELECT p.id, p.name, p.country, p.position, p.selection_rank,
             p.peak_market_value, pr.detailed_position
      FROM players p
      LEFT JOIN profiles pr ON pr.player_id = p.id
      WHERE p.id NOT IN (34601, 111961)
        AND TRIM(p.name) <> ''
        AND (p.selection_rank BETWEEN 1 AND 6000
             OR p.peak_market_value >= 15000000)
      ORDER BY p.selection_rank IS NULL, p.selection_rank, p.id
    ''');

    final ids = <int>[for (final r in rows) (r['id'] as num).toInt()];
    final aliasesByPlayer = <int, List<String>>{};
    final countriesByPlayer = <int, List<String>>{};

    for (final chunk in _chunks(ids)) {
      final marks = _placeholders(chunk.length);
      final aliasRows = await _db.database.rawQuery(
        'SELECT player_id, alias FROM player_aliases WHERE player_id IN ($marks) ORDER BY player_id, ord',
        chunk,
      );
      for (final r in aliasRows) {
        final pid = (r['player_id'] as num).toInt();
        final alias = r['alias']?.toString().trim() ?? '';
        if (alias.isNotEmpty) {
          aliasesByPlayer.putIfAbsent(pid, () => []).add(alias);
        }
      }

      final countryRows = await _db.database.rawQuery(
        'SELECT player_id, country FROM player_countries WHERE player_id IN ($marks) ORDER BY player_id, ord',
        chunk,
      );
      for (final r in countryRows) {
        final pid = (r['player_id'] as num).toInt();
        final raw = r['country']?.toString().trim() ?? '';
        if (raw.isEmpty) continue;
        final cName = CountryNames.canonical(raw);
        if (cName.isNotEmpty) {
          countriesByPlayer.putIfAbsent(pid, () => []).add(cName);
        }
      }
    }

    final pool = <BotLetterPlayer>[];
    for (final row in rows) {
      final pid = (row['id'] as num).toInt();
      final name = row['name']?.toString() ?? '';
      final aliases = aliasesByPlayer[pid] ?? const <String>[];
      if (letterPlayerPairs(name, aliases).isEmpty) continue;

      final rank = (row['selection_rank'] as num?)?.toInt() ?? 999999;
      final peak = (row['peak_market_value'] as num?)?.toDouble() ?? 0.0;
      final rating = peak >= 20e6
          ? 80.0
          : rank <= 3500
          ? 74.0
          : 68.0;
      final rawCountries = countriesByPlayer[pid];
      final country = (rawCountries != null && rawCountries.isNotEmpty)
          ? rawCountries.toSet().join(' / ')
          : CountryNames.canonical(row['country']?.toString() ?? '');
      pool.add(
        BotLetterPlayer(
          id: pid,
          name: name,
          aliases: aliases,
          position: _positionGroup(
            row['position']?.toString(),
            row['detailed_position']?.toString(),
          ),
          country: country,
          rank: rank,
          rating: rating,
        ),
      );
    }

    _letterPoolCache = List<BotLetterPlayer>.unmodifiable(pool);
    return _letterPoolCache!;
  }

  @override
  Future<BotLetterPlayer?> hydrateLetterPlayer(int id) async {
    final cached = _hydratedLetterCache[id];
    if (cached != null) return cached;

    await _db.initialize();
    final clubs = await _loadClubs();
    final rows = await _db.database.rawQuery(
      '''
      SELECT p.id, p.name, p.country, p.position, p.selection_rank,
             p.peak_market_value, pr.detailed_position
      FROM players p
      LEFT JOIN profiles pr ON pr.player_id = p.id
      WHERE p.id = ?
      LIMIT 1
      ''',
      [id],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final aliasRows = await _db.database.rawQuery(
      'SELECT alias FROM player_aliases WHERE player_id = ? ORDER BY ord',
      [id],
    );
    final countryRows = await _db.database.rawQuery(
      'SELECT country FROM player_countries WHERE player_id = ? ORDER BY ord',
      [id],
    );
    final linkRows = await _db.database.rawQuery(
      'SELECT club_id, source FROM player_clubs WHERE player_id = ?',
      [id],
    );
    final spellRows = await _db.database.rawQuery(
      'SELECT club_id, start_date, end_date, appearances FROM career_spells WHERE player_id = ? ORDER BY sequence',
      [id],
    );

    final primary = _selectPrimaryClub(
      clubs,
      [
        for (final r in linkRows)
          (
            (r['club_id'] as num).toInt(),
            r['source']?.toString() ?? '',
          ),
      ],
      [
        for (final r in spellRows)
          (
            (r['club_id'] as num).toInt(),
            r['start_date']?.toString() ?? '',
            r['end_date']?.toString() ?? '',
            (r['appearances'] as num?)?.toInt() ?? 0,
          ),
      ],
    ).primary;

    final countries = <String>[
      for (final r in countryRows)
        if (CountryNames.canonical(r['country']?.toString() ?? '').isNotEmpty)
          CountryNames.canonical(r['country']?.toString() ?? ''),
    ];
    final rank = (row['selection_rank'] as num?)?.toInt() ?? 999999;
    final peak = (row['peak_market_value'] as num?)?.toDouble() ?? 0.0;
    final player = BotLetterPlayer(
      id: id,
      name: row['name']?.toString() ?? '',
      aliases: [
        for (final r in aliasRows)
          if ((r['alias']?.toString().trim() ?? '').isNotEmpty)
            r['alias']!.toString().trim(),
      ],
      position: _positionGroup(
        row['position']?.toString(),
        row['detailed_position']?.toString(),
      ),
      country: countries.isNotEmpty
          ? countries.toSet().join(' / ')
          : CountryNames.canonical(row['country']?.toString() ?? ''),
      primaryClub: primary,
      rank: rank,
      rating: peak >= 20e6 ? 80.0 : rank <= 3500 ? 74.0 : 68.0,
    );
    _hydratedLetterCache[id] = player;
    return player;
  }

  @override
  Future<List<BotLetterPlayer>> searchLetterPlayers(
    String query, {
    int limit = 24,
  }) async {
    final rows = await GameDataV4QueryService.instance.searchPlayers(
      query,
      limit: limit + 10,
    );
    final out = <BotLetterPlayer>[];
    for (final p in rows) {
      if (letterPlayerPairs(p.name, p.aliases).isEmpty) continue;
      out.add(
        BotLetterPlayer(
          id: p.id,
          name: p.name,
          aliases: p.aliases,
          position: _positionGroup(p.position, p.detailedPosition),
          country: p.countries.join(' / '),
          rank: 9999,
          rating: p.peakMarketValue >= 20e6 ? 80.0 : 70.0,
        ),
      );
      if (out.length >= limit) break;
    }
    return out;
  }
}

class _ClubSpellAgg {
  int apps = 0;
  int years = 0;
  String latest = '';
  bool clean = false;
}
