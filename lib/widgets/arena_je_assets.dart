import 'package:flutter/material.dart';

/// Shared asset paths and widgets for Hibrit J/E & Seçenek D (VIP Stadyum
/// Tüneli & Loca) 3D WebP art.
const String kArenaJeSkyboxBgAsset = 'assets/arena_je/skybox_vip_bg.webp';
const String kArenaJeTunnelBgAsset = 'assets/arena_je/tunnel_hub_bg.webp';
const String kArenaJeHudCrestAsset = 'assets/arena_je/hud_crest_gold.webp';
const String kArenaJeHudCoinAsset = 'assets/arena_je/hud_coin.webp';
const String kArenaJeHudEnergyAsset = 'assets/arena_je/hud_energy.webp';
const String kArenaJeHudGiftAsset = 'assets/arena_je/hud_gift.webp';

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
