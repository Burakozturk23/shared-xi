import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../models/leaderboard_models.dart';

import '../services/daily_challenge_service.dart';
import '../services/daily_leaderboard_service.dart';

/// One client-facing leaderboard gateway.
///
/// Important security boundary:
/// - Daily is already server-authoritative and can be exposed.
/// - Global Elo is NOT exposed yet because the current ranked Elo write path
///   still lives in the client profile transaction.
/// - Weekly is NOT exposed until a trusted server aggregate exists.
///
/// Later phases fill the pending boards behind this same API instead of
/// introducing mode-specific leaderboard services.
class LeaderboardService {
  LeaderboardService._();

  static final FirebaseDatabase _db = FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL:
        'https://sharedix-default-rtdb.europe-west1.firebasedatabase.app',
  );

  static const int defaultLimit = 50;
  static const int maxLimit = 100;
  static const Duration cacheTtl = Duration(minutes: 3);

  static final Map<String, ({LeaderboardSnapshot snapshot, DateTime expiresAt})>
  _cache = {};

  static void clearCache() => _cache.clear();

  static LeaderboardSnapshot? _cached(String key) {
    final hit = _cache[key];
    if (hit == null) return null;
    if (DateTime.now().isAfter(hit.expiresAt)) {
      _cache.remove(key);
      return null;
    }
    return hit.snapshot;
  }

  static LeaderboardSnapshot _store(String key, LeaderboardSnapshot snap) {
    _cache[key] = (snapshot: snap, expiresAt: DateTime.now().add(cacheTtl));
    return snap;
  }

  static int _safeLimit(int limit) => limit.clamp(1, maxLimit).toInt();

  static Future<LeaderboardSnapshot> fetchDaily({
    DateTime? date,
    int limit = defaultLimit,
    bool forceRefresh = false,
  }) async {
    final safeLimit = _safeLimit(limit);
    final day = date ?? LeaderboardPeriodKeys.istanbulNow();
    final key = 'daily:${DailyChallengeService.dateKeyFor(day)}:$safeLimit';
    if (!forceRefresh) {
      final hit = _cached(key);
      if (hit != null) return hit;
    }
    final rows = await DailyLeaderboardService.fetch(
      date: day,
      limit: safeLimit,
    );

    return _store(
      key,
      LeaderboardSnapshot(
        scope: LeaderboardScope.daily,
        periodKey: DailyChallengeService.dateKeyFor(day),
        availability: LeaderboardAvailability.available,
        entries: _fromDaily(rows),
        serverValidated: true,
      ),
    );
  }

  static Stream<LeaderboardSnapshot> watchDaily({
    DateTime? date,
    int limit = defaultLimit,
  }) {
    final day = date ?? LeaderboardPeriodKeys.istanbulNow();

    return DailyLeaderboardService.watch(
      date: day,
      limit: _safeLimit(limit),
    ).map(
      (rows) => LeaderboardSnapshot(
        scope: LeaderboardScope.daily,
        periodKey: DailyChallengeService.dateKeyFor(day),
        availability: LeaderboardAvailability.available,
        entries: _fromDaily(rows),
        serverValidated: true,
      ),
    );
  }

  /// Trusted Global Elo projection.
  ///
  /// globalLeaderboard is server-write-only. Client-written users/{uid}/elo is
  /// never used as a ranking source.
  static Future<LeaderboardSnapshot> fetchGlobal({
    int limit = defaultLimit,
    bool forceRefresh = false,
  }) async {
    final safeLimit = _safeLimit(limit);
    final key = 'global:$safeLimit';
    if (!forceRefresh) {
      final hit = _cached(key);
      if (hit != null) return hit;
    }
    final query = _db
        .ref('globalLeaderboard')
        .orderByChild('elo')
        .limitToLast(safeLimit);
    final snap = await query.get();

    return _store(
      key,
      LeaderboardSnapshot(
        scope: LeaderboardScope.global,
        periodKey: 'all-time',
        availability: LeaderboardAvailability.available,
        entries: _decodeGlobal(snap.value, limit: safeLimit),
        serverValidated: true,
      ),
    );
  }

  static Stream<LeaderboardSnapshot> watchGlobal({
    int limit = defaultLimit,
  }) => Stream.fromFuture(fetchGlobal(limit: limit));

  /// Trusted weekly aggregate of server-validated Daily scores.
  ///
  /// Each user's best accepted score for each day is counted once. The
  /// backend maintains weeklyLeaderboard; clients can only read it.
  static Future<LeaderboardSnapshot> fetchWeekly({
    String? weekKey,
    int limit = defaultLimit,
    bool forceRefresh = false,
  }) async {
    final safeLimit = _safeLimit(limit);
    final periodKey = LeaderboardPeriodKeys.normalizeWeekKey(weekKey);
    final key = 'weekly:$periodKey:$safeLimit';
    if (!forceRefresh) {
      final hit = _cached(key);
      if (hit != null) return hit;
    }
    final query = _db
        .ref('weeklyLeaderboard/$periodKey')
        .orderByChild('score')
        .limitToLast(safeLimit);
    final snap = await query.get();

    return _store(
      key,
      LeaderboardSnapshot(
        scope: LeaderboardScope.weekly,
        periodKey: periodKey,
        availability: LeaderboardAvailability.available,
        entries: _decodeWeekly(snap.value, limit: safeLimit),
        serverValidated: true,
      ),
    );
  }

  static Stream<LeaderboardSnapshot> watchWeekly({
    String? weekKey,
    int limit = defaultLimit,
  }) => Stream.fromFuture(fetchWeekly(weekKey: weekKey, limit: limit));

  static List<LeaderboardEntry> _decodeWeekly(
    Object? value, {
    required int limit,
  }) {
    if (value is! Map) return const [];

    final rows = <LeaderboardEntry>[];

    for (final rawEntry in value.entries) {
      if (rawEntry.value is! Map) continue;

      final data =
          Map<String, dynamic>.from(rawEntry.value as Map);

      if (data['serverValidated'] != true ||
          (int.tryParse('${data['validationVersion'] ?? 0}') ?? 0) < 1) {
        continue;
      }

      rows.add(
        LeaderboardEntry(
          rank: 0,
          uid: rawEntry.key.toString(),
          displayName: data['displayName']?.toString() ?? 'Oyuncu',
          normalizedName: data['normalizedName']?.toString(),
          avatarId: data['avatarId']?.toString(),
          frameId: data['frameId']?.toString(),
          kitId: data['kitId']?.toString(),
          value: int.tryParse('${data['score'] ?? 0}') ?? 0,
          daysPlayed:
              int.tryParse('${data['daysPlayed'] ?? 0}') ?? 0,
          bestDailyScore:
              int.tryParse('${data['bestDailyScore'] ?? 0}') ?? 0,
        ),
      );
    }

    rows.sort((a, b) {
      if (b.value != a.value) return b.value.compareTo(a.value);

      final aDays = a.daysPlayed ?? 0;
      final bDays = b.daysPlayed ?? 0;
      if (bDays != aDays) return bDays.compareTo(aDays);

      final aBest = a.bestDailyScore ?? 0;
      final bBest = b.bestDailyScore ?? 0;
      if (bBest != aBest) return bBest.compareTo(aBest);

      return a.displayName.toLowerCase().compareTo(
            b.displayName.toLowerCase(),
          );
    });

    final ranked = <LeaderboardEntry>[];
    final take = rows.take(limit).toList(growable: false);

    for (var i = 0; i < take.length; i++) {
      final row = take[i];
      ranked.add(
        LeaderboardEntry(
          rank: i + 1,
          uid: row.uid,
          displayName: row.displayName,
          normalizedName: row.normalizedName,
          avatarId: row.avatarId,
          frameId: row.frameId,
          kitId: row.kitId,
          value: row.value,
          daysPlayed: row.daysPlayed,
          bestDailyScore: row.bestDailyScore,
        ),
      );
    }

    return List<LeaderboardEntry>.unmodifiable(ranked);
  }

  static List<LeaderboardEntry> _decodeGlobal(
    Object? value, {
    required int limit,
  }) {
    if (value is! Map) return const [];

    final rows = <LeaderboardEntry>[];

    for (final rawEntry in value.entries) {
      if (rawEntry.value is! Map) continue;

      final data =
          Map<String, dynamic>.from(rawEntry.value as Map);

      if (data['serverValidated'] != true ||
          (int.tryParse('${data['validationVersion'] ?? 0}') ?? 0) < 1) {
        continue;
      }

      rows.add(
        LeaderboardEntry(
          rank: 0,
          uid: rawEntry.key.toString(),
          displayName: data['displayName']?.toString() ?? 'Oyuncu',
          normalizedName: data['normalizedName']?.toString(),
          avatarId: data['avatarId']?.toString(),
          frameId: data['frameId']?.toString(),
          kitId: data['kitId']?.toString(),
          value: int.tryParse('${data['elo'] ?? 1000}') ?? 1000,
        ),
      );
    }

    rows.sort((a, b) {
      if (b.value != a.value) return b.value.compareTo(a.value);
      return a.displayName.toLowerCase().compareTo(
            b.displayName.toLowerCase(),
          );
    });

    final ranked = <LeaderboardEntry>[];
    final take = rows.take(limit).toList(growable: false);

    for (var i = 0; i < take.length; i++) {
      final row = take[i];
      ranked.add(
        LeaderboardEntry(
          rank: i + 1,
          uid: row.uid,
          displayName: row.displayName,
          normalizedName: row.normalizedName,
          avatarId: row.avatarId,
          frameId: row.frameId,
          kitId: row.kitId,
          value: row.value,
        ),
      );
    }

    return List<LeaderboardEntry>.unmodifiable(ranked);
  }

  /// Fetches the current user's server-validated row when outside the shown top 100.
  static Future<LeaderboardEntry?> fetchOwnEntry(
    LeaderboardScope scope,
    String uid, {
    DateTime? date,
  }) async {
    if (uid.isEmpty || Firebase.apps.isEmpty) return null;
    final day = date ?? DateTime.now();
    final path = switch (scope) {
      LeaderboardScope.daily =>
        'dailyLeaderboard/${DailyChallengeService.dateKeyFor(day)}/$uid',
      LeaderboardScope.weekly =>
        'weeklyLeaderboard/${LeaderboardPeriodKeys.isoWeek(day)}/$uid',
      LeaderboardScope.global => 'globalLeaderboard/$uid',
    };
    final snap = await _db.ref(path).get();
    final raw = snap.value;
    if (raw is! Map) return null;
    final data = Map<String, dynamic>.from(raw);
    if (data['serverValidated'] != true ||
        (int.tryParse('${data['validationVersion'] ?? 0}') ?? 0) < 1) {
      return null;
    }
    final value = scope == LeaderboardScope.global
        ? (int.tryParse('${data['elo'] ?? 1000}') ?? 1000)
        : (int.tryParse('${data['score'] ?? 0}') ?? 0);
    return LeaderboardEntry(
      rank: 0,
      uid: uid,
      displayName: data['displayName']?.toString() ?? 'Oyuncu',
      normalizedName: data['normalizedName']?.toString(),
      avatarId: data['avatarId']?.toString(),
      frameId: data['frameId']?.toString(),
      kitId: data['kitId']?.toString(),
      value: value,
      daysPlayed: int.tryParse('${data['daysPlayed'] ?? ''}'),
      bestDailyScore: int.tryParse('${data['bestDailyScore'] ?? ''}'),
    );
  }

  static List<LeaderboardEntry> _fromDaily(
    List<DailyLeaderboardEntry> rows,
  ) {
    return List<LeaderboardEntry>.unmodifiable(
      rows.indexed.map((indexed) {
        final rank = indexed.$1 + 1;
        final row = indexed.$2;

        return LeaderboardEntry(
          rank: rank,
          uid: row.uid,
          displayName: row.displayName,
          normalizedName: row.normalizedName,
          avatarId: row.avatarId,
          frameId: row.frameId,
          kitId: row.kitId,
          value: row.score,
          successRate: row.successRate,
          secondsLeft: row.secondsLeft,
          streak: row.streak,
          finishedAtMs: row.finishedAtMs,
        );
      }),
    );
  }
}
