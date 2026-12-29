import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';

/// Shared asset paths and widgets for Hibrit J/E & Seçenek D (VIP Stadyum
/// Tüneli & Loca) 3D WebP art.
const String kArenaJeSkyboxBgAsset = 'assets/arena_je/skybox_vip_bg.webp';
const String kArenaJeTunnelBgAsset = 'assets/arena_je/tunnel_hub_bg.webp';
const String kArenaJeHudCrestAsset = 'assets/arena_je/hud_crest_gold.webp';
const String kArenaJeHudCoinAsset = 'assets/arena_je/hud_coin.webp';
const String kArenaJeHudEnergyAsset = 'assets/arena_je/hud_energy.webp';
const String kArenaJeHudGiftAsset = 'assets/arena_je/hud_gift.webp';
const String kArenaJeModeGridAsset = 'assets/arena_je/mode_grid.webp';
const String kArenaJeModeCinkoAsset = 'assets/arena_je/mode_cinko.webp';
const String kArenaJeModeLotoAsset = 'assets/arena_je/mode_loto.webp';
const String kArenaJeModeDuelAsset = 'assets/arena_je/mode_duel.webp';
const String kArenaJeModeManagerAsset = 'assets/arena_je/mode_manager.webp';
const String kArenaJeModeLetterDuelAsset = 'assets/arena_je/mode_letter_duel.webp';
const String kArenaJeModePlayerAuctionAsset = 'assets/arena_je/mode_player_auction.webp';
const String kArenaJeModeSquadChallengeAsset = 'assets/arena_je/mode_squad_challenge.webp';
const String kArenaJeModeKadroKasasiAsset = 'assets/arena_je/mode_kadro_kasasi.webp';
const String kArenaJeModeHarf11Asset = 'assets/arena_je/mode_harf_11.webp';
const String kArenaJeModeCareerPuzzleAsset = 'assets/arena_je/mode_career_puzzle.webp';
const String kArenaJeModeTransferDetectiveAsset = 'assets/arena_je/mode_transfer_detective.webp';
const String kArenaJeModeMysteryPlayerAsset = 'assets/arena_je/mode_mystery_player.webp';
const String kArenaJeModeCareerChainAsset = 'assets/arena_je/mode_career_chain.webp';
const String kArenaJeModeFakeClubAsset = 'assets/arena_je/mode_fake_club.webp';
const String kArenaJeModeFutbolLingoAsset = 'assets/arena_je/mode_futbol_lingo.webp';
const String kArenaJeModePassaparolaAsset = 'assets/arena_je/mode_passaparola.webp';
const String kArenaJeModeAnagramAsset = 'assets/arena_je/mode_anagram.webp';
const String kArenaJeModeBurstAsset = 'assets/arena_je/mode_burst.webp';
const String kArenaJeModePyramidAsset = 'assets/arena_je/mode_pyramid.webp';

/// Feature flag for Batch 2 3D WebP emblems (stories + remaining choice modes).
const bool kArenaJeBatch2IconsReady = true;

String arenaJeModeAsset(String modeId) => 'assets/arena_je/mode_$modeId.webp';

/// Maps a catalog game title to its 3D WebP emblem when available.
String? arenaJeAssetForGameTitle(String title) => switch (title) {
  'Club Manager' => kArenaJeModeManagerAsset,
  'Squad Challenge' => kArenaJeModeSquadChallengeAsset,
  'Kadro Kasası' => kArenaJeModeKadroKasasiAsset,
  'Harf 11' => kArenaJeModeHarf11Asset,
  'Açık Artırma' => kArenaJeModePlayerAuctionAsset,
  'Career Puzzle' => kArenaJeModeCareerPuzzleAsset,
  'Transfer Detective' => kArenaJeModeTransferDetectiveAsset,
  'Gizemli Futbolcu' => kArenaJeModeMysteryPlayerAsset,
  'Kariyer Zinciri' => kArenaJeModeCareerChainAsset,
  'Sahte Kulüp' => kArenaJeModeFakeClubAsset,
  'Futbol Lingo' => kArenaJeModeFutbolLingoAsset,
  'Passaparola' => kArenaJeModePassaparolaAsset,
  'Anagram' => kArenaJeModeAnagramAsset,
  'Harf Düellosu' => kArenaJeModeLetterDuelAsset,
  'Burst' => kArenaJeModeBurstAsset,
  'Pyramid' => kArenaJeModePyramidAsset,
  'Matching' =>
    kArenaJeBatch2IconsReady ? 'assets/arena_je/mode_matching.webp' : null,
  'O mu Bu mu?' =>
    kArenaJeBatch2IconsReady ? 'assets/arena_je/mode_this_or_that.webp' : null,
  'Higher or Lower' =>
    kArenaJeBatch2IconsReady ? 'assets/arena_je/mode_higher_lower.webp' : null,
  'Blind Ranking' =>
    kArenaJeBatch2IconsReady ? 'assets/arena_je/mode_blind_ranking.webp' : null,
  _ => null,
};

/// Maps a Story sub-mode title to its Batch 2 3D WebP emblem when enabled.
String? arenaJeAssetForStoryTitle(String title) {
  if (!kArenaJeBatch2IconsReady) return null;
  return switch (title) {
    'Player Journey' => 'assets/arena_je/story_player_journey.webp',
    'WHAT IF' => 'assets/arena_je/story_what_if.webp',
    'UCL Moments' => 'assets/arena_je/story_ucl_moments.webp',
    'Türk Futbolu: Nostalji' => 'assets/arena_je/story_turkish_nostalgia.webp',
    'International Glory' => 'assets/arena_je/story_international_glory.webp',
    'Dynasties' => 'assets/arena_je/story_dynasties.webp',
    'Football Docu-Series' => 'assets/arena_je/story_docu_series.webp',
    'Derby Day' => 'assets/arena_je/story_derby_day.webp',
    _ => null,
  };
}

/// Maps an online mode `wireName` to its 3D WebP emblem.
String? arenaJeAssetForOnlineWire(String wireName) => switch (wireName) {
  'club_club' => kArenaJeModeDuelAsset,
  'grid_classic' || 'grid_random' || 'grid_reverse' => kArenaJeModeGridAsset,
  'random_five' => kArenaJeHudCrestAsset,
  'cinko' => kArenaJeModeCinkoAsset,
  'loto' => kArenaJeModeLotoAsset,
  'club_manager' => kArenaJeModeManagerAsset,
  'letter_duel' => kArenaJeModeLetterDuelAsset,
  'player_auction' => kArenaJeModePlayerAuctionAsset,
  'career_race' => kArenaJeModeCareerPuzzleAsset,
  'transfer_duel' => kArenaJeModeTransferDetectiveAsset,
  'mystery_duel' => kArenaJeModeMysteryPlayerAsset,
  'fake_club_duel' => kArenaJeModeFakeClubAsset,
  'club_country' =>
    kArenaJeBatch2IconsReady ? 'assets/arena_je/mode_club_country.webp' : null,
  _ => null,
};

String? arenaJeCrateAsset(String? crateId) {
  final clean = crateId?.trim();
  if (clean == null || clean.isEmpty) return null;
  return 'assets/arena_je/crate_$clean.webp';
}

/// Renders a Hibrit J/E 3D Match Crate WebP asset with memory-safe [cacheWidth]
/// and a guaranteed fallback widget when the asset is missing or unavailable.
class ArenaJeCrateImage extends StatelessWidget {
  const ArenaJeCrateImage({
    super.key,
    required this.crateId,
    required this.size,
    this.cacheWidth = 256,
    this.fallback,
    this.fallbackIconColor,
  });

  final String? crateId;
  final double size;
  final int cacheWidth;
  final Widget? fallback;
  final Color? fallbackIconColor;

  @override
  Widget build(BuildContext context) {
    final fallbackWidget =
        fallback ??
        Icon(
          Icons.inventory_2_rounded,
          size: size * 0.56,
          color: fallbackIconColor,
        );
    final path = arenaJeCrateAsset(crateId);
    if (path == null) return fallbackWidget;
    return Image.asset(
      path,
      width: size,
      height: size,
      cacheWidth: cacheWidth,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => fallbackWidget,
    );
  }
}

/// Renders a 3D WebP mode/category emblem seated on a smoky glass radial stage,
/// falling back cleanly to [fallback] when the asset is missing.
class ArenaJeEmblemBadge extends StatelessWidget {
  const ArenaJeEmblemBadge({
    super.key,
    required this.assetPath,
    required this.accent,
    required this.fallback,
    this.size = 52,
    this.cacheWidth = 160,
  });

  final String assetPath;
  final Color accent;
  final Widget fallback;
  final double size;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(size * 0.28);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.08),
        decoration: BoxDecoration(
          borderRadius: radius,
          color: dark
              ? PitchColors.vipGlassRaised.withValues(alpha: 0.88)
              : accent.withValues(alpha: 0.10),
          gradient: RadialGradient(
            center: const Alignment(0, -0.2),
            radius: 0.95,
            colors: [
              accent.withValues(alpha: dark ? 0.30 : 0.18),
              Colors.transparent,
            ],
          ),
          border: Border.all(
            color: accent.withValues(alpha: dark ? 0.44 : 0.30),
            width: 1.15,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: dark ? 0.22 : 0.10),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Image.asset(
          assetPath,
          width: size * 0.84,
          height: size * 0.84,
          cacheWidth: cacheWidth,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Center(child: fallback),
        ),
      ),
    );
  }
}

/// Displays a 3D WebP mode emblem via [ArenaJeEmblemBadge] when [assetPath] is
/// available, or gracefully renders [fallback] (or a styled metallic glass icon
/// box) when null.
class ArenaJeModeIcon extends StatelessWidget {
  const ArenaJeModeIcon({
    super.key,
    required this.assetPath,
    required this.fallbackIcon,
    required this.accent,
    this.size = 48,
    this.cacheWidth = 160,
    this.fallback,
  });

  final String? assetPath;
  final IconData fallbackIcon;
  final Color accent;
  final double size;
  final int cacheWidth;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final path = assetPath;
    if (path != null) {
      return ArenaJeEmblemBadge(
        assetPath: path,
        accent: accent,
        size: size,
        cacheWidth: cacheWidth,
        fallback: Icon(fallbackIcon, color: accent, size: size * 0.48),
      );
    }
    if (fallback != null) return fallback!;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.28),
          color: dark
              ? PitchColors.vipGlassRaised.withValues(alpha: 0.88)
              : accent.withValues(alpha: 0.10),
          gradient: RadialGradient(
            center: const Alignment(0, -0.3),
            radius: 0.95,
            colors: [
              accent.withValues(alpha: dark ? 0.24 : 0.14),
              Colors.transparent,
            ],
          ),
          border: Border.all(
            color: accent.withValues(alpha: dark ? 0.38 : 0.28),
            width: 1.05,
          ),
        ),
        child: Icon(fallbackIcon, color: accent, size: size * 0.48),
      ),
    );
  }
}
