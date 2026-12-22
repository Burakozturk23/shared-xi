import 'package:flutter/material.dart';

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

String arenaJeModeAsset(String modeId) => 'assets/arena_je/mode_$modeId.webp';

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
              ? const Color(0xFF10202A).withValues(alpha: 0.88)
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
