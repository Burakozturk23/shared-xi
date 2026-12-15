import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/daily_streak_service.dart';
import '../services/journey_v2_store.dart';
import '../services/manager_career_store.dart';
import '../services/player_journey_progress_service.dart';
import '../services/profile_service.dart';
import '../services/squad_challenge_progress_service.dart';
import 'manager_rating.dart';
import 'ranked_tier.dart';

@immutable
class SoloModeRecord {
  const SoloModeRecord({
    required this.id,
    required this.title,
    required this.bestLabel,
    required this.bestValue,
    required this.totalLabel,
    required this.totalValue,
    required this.icon,
  });

  final String id;
  final String title;
  final String bestLabel;
  final String bestValue;
  final String totalLabel;
  final String totalValue;
  final IconData icon;
}

@immutable
class SoloProfileSummary {
  const SoloProfileSummary({
    this.bestDailyStreak = 0,
    this.currentDailyStreak = 0,
    this.dailyPlayedToday = 0,
    this.completedJourneys = 0,
    this.totalJourneys = 40,
    this.solvedJourneyStages = 0,
    this.completedSquadThemes = 0,
    this.bestSquadScore = 0,
    this.managerWins = 0,
    this.managerSeasons = 0,
    this.managerTrophies = 0,
  });

  final int bestDailyStreak;
  final int currentDailyStreak;
  final int dailyPlayedToday;
  final int completedJourneys;
  final int totalJourneys;
  final int solvedJourneyStages;
  final int completedSquadThemes;
  final int bestSquadScore;
  final int managerWins;
  final int managerSeasons;
  final int managerTrophies;

  int get totalSoloCompleted =>
      completedJourneys +
      completedSquadThemes +
      bestDailyStreak +
      managerWins +
      managerTrophies;

  int get estimatedLocalXp =>
      completedJourneys * 120 +
      solvedJourneyStages * 25 +
      completedSquadThemes * 60 +
      bestDailyStreak * 40 +
      managerWins * 30;

  int get estimatedLocalLevel => 1 + (estimatedLocalXp ~/ 250);

  List<SoloModeRecord> get records => <SoloModeRecord>[
    SoloModeRecord(
      id: 'daily',
      title: 'Günlük Modlar',
      bestLabel: 'En İyi Seri',
      bestValue: '$bestDailyStreak gün',
      totalLabel: 'Bugün',
      totalValue: '$dailyPlayedToday / 6',
      icon: Icons.local_fire_department_outlined,
    ),
    SoloModeRecord(
      id: 'career',
      title: 'Kariyer Yolculuğu',
      bestLabel: 'Tamamlanan',
      bestValue: '$completedJourneys / $totalJourneys',
      totalLabel: 'Çözülen Bölüm',
      totalValue: '$solvedJourneyStages',
      icon: Icons.auto_stories_outlined,
    ),
    SoloModeRecord(
      id: 'squad',
      title: 'Kadro & Bulmaca',
      bestLabel: 'En İyi Skor',
      bestValue: bestSquadScore > 0 ? '$bestSquadScore' : '—',
      totalLabel: 'Çözülen Tema',
      totalValue: '$completedSquadThemes',
      icon: Icons.grid_view_rounded,
    ),
    SoloModeRecord(
      id: 'manager',
      title: 'Menajer Kariyeri',
      bestLabel: 'Kupa / Sezon',
      bestValue: managerTrophies > 0
          ? '$managerTrophies kupa'
          : '$managerSeasons sezon',
      totalLabel: 'Galibiyet',
      totalValue: '$managerWins',
      icon: Icons.emoji_events_outlined,
    ),
  ];

  static Future<SoloProfileSummary> loadLive({
    bool fetchServerStreak = false,
  }) async {
    var bestDailyStreak = 0;
    var currentDailyStreak = 0;
    var dailyPlayedToday = 0;
    if (fetchServerStreak && AuthService.isGoogleAccount) {
      try {
        final s = await DailyStreakService.fetch();
        bestDailyStreak = s.best;
        currentDailyStreak = s.streak;
        dailyPlayedToday = s.played.length;
      } catch (_) {}
    }

    var completedJourneys = 0;
    var solvedJourneyStages = 0;
    try {
      final doneIds = await PlayerJourneyProgressService.getCompletedIds();
      completedJourneys = doneIds.length;
      final summaries = await LocalJourneyV2Store.summaries();
      for (final entry in summaries.values) {
        solvedJourneyStages += entry.$1;
      }
      if (solvedJourneyStages < completedJourneys * 4) {
        solvedJourneyStages = completedJourneys * 4;
      }
    } catch (_) {}

    var completedSquadThemes = 0;
    var bestSquadScore = 0;
    try {
      final records = await SquadChallengeProgressService.instance.records();
      final legacy = await SquadChallengeProgressService.instance
          .legacyCompletedThemes();
      completedSquadThemes =
          records.length > legacy ? records.length : legacy;
      for (final score in records.values) {
        if (score > bestSquadScore) bestSquadScore = score;
      }
    } catch (_) {}

    var managerWins = 0;
    var managerSeasons = 0;
    var managerTrophies = 0;
    for (final difficulty in ManagerDifficulty.values) {
      try {
        final career = await ManagerCareerStore.instance.load(difficulty);
        managerWins += career.wins;
        managerSeasons +=
            career.archivedSeasons.length + (career.hasSeason ? 1 : 0);
        for (final season in career.archivedSeasons) {
          if (season.isComplete && season.userRank() == 1) {
            managerTrophies += 1;
          }
        }
        final activeSeason = career.season;
        if (activeSeason != null &&
            activeSeason.isComplete &&
            activeSeason.userRank() == 1) {
          managerTrophies += 1;
        }
      } catch (_) {}
    }

    return SoloProfileSummary(
      bestDailyStreak: bestDailyStreak,
      currentDailyStreak: currentDailyStreak,
      dailyPlayedToday: dailyPlayedToday,
      completedJourneys: completedJourneys,
      totalJourneys: journeyCareerCount,
      solvedJourneyStages: solvedJourneyStages,
      completedSquadThemes: completedSquadThemes,
      bestSquadScore: bestSquadScore,
      managerWins: managerWins,
      managerSeasons: managerSeasons,
      managerTrophies: managerTrophies,
    );
  }
}

@immutable
class GuestProgressSnapshot {
  const GuestProgressSnapshot({
    this.elo = ProfileService.defaultElo,
    this.level = 1,
    this.totalXp = 0,
    this.completedSoloCount = 0,
    this.solo = const SoloProfileSummary(),
  });

  final int elo;
  final int level;
  final int totalXp;
  final int completedSoloCount;
  final SoloProfileSummary solo;

  RankedTier get tier => RankedTier.fromElo(elo);
}

abstract class ProfileHubGateway {
  const ProfileHubGateway();

  bool get hasPersistentAccount;

  Future<GuestProgressSnapshot> loadGuestProgress();
}

class LiveProfileHubGateway extends ProfileHubGateway {
  const LiveProfileHubGateway();

  @override
  bool get hasPersistentAccount => AuthService.hasPersistentAccount;

  @override
  Future<GuestProgressSnapshot> loadGuestProgress() async {
    final solo = await SoloProfileSummary.loadLive(fetchServerStreak: false);
    var elo = ProfileService.defaultElo;
    try {
      if (AuthService.uid != null) {
        final profile = await ProfileService.fetchMyProfile();
        if (profile != null) elo = profile.elo;
      }
    } catch (_) {}
    return GuestProgressSnapshot(
      elo: elo,
      level: solo.estimatedLocalLevel,
      totalXp: solo.estimatedLocalXp,
      completedSoloCount: solo.totalSoloCompleted,
      solo: solo,
    );
  }
}
