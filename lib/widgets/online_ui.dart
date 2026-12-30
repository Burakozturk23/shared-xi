import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../online/online_mode_catalog.dart';
import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'bot_arena.dart';
import 'stadium_backdrop.dart';

bool validRoomCode(String value) => RegExp(r'^[A-F0-9]{8}$').hasMatch(value.trim().toUpperCase());

class RoomCodeField extends StatelessWidget {
  const RoomCodeField({super.key, required this.controller, required this.onChanged, this.enabled = true});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    return TextField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      maxLength: 8,
      textCapitalization: TextCapitalization.characters,
      autocorrect: false,
      style: text.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 2.0,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp('[a-fA-F0-9]')),
        TextInputFormatter.withFunction(
          (oldValue, value) => value.copyWith(text: value.text.toUpperCase()),
        ),
      ],
      decoration: InputDecoration(
        labelText: 'Oda kodu',
        hintText: 'Örn. A1B2C3D4',
        helperText: 'Aynı modu seç; 8 karakterli kodu gir veya yapıştır.',
        helperMaxLines: 3,
        filled: true,
        fillColor: dark
            ? const Color(0xFF101E28).withValues(alpha: 0.92)
            : p.surface.withValues(alpha: 0.96),
        prefixIcon: Icon(
          Icons.key_rounded,
          color: enabled ? p.accent : p.muted,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: p.accent.withValues(alpha: dark ? 0.42 : 0.34),
            width: 1.1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.accent, width: 1.7),
        ),
      ),
    );
  }
}

class OnlineRoomCode extends StatelessWidget {
  const OnlineRoomCode({super.key, required this.code});
  final String code;
  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    return ArenaCard(
      glow: p.accent,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'ODA KODU',
            textAlign: TextAlign.center,
            style: text.labelMedium?.copyWith(
              color: p.muted,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: dark
                  ? const Color(0xFF0A141C).withValues(alpha: 0.84)
                  : p.raised,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: p.accent.withValues(alpha: dark ? 0.36 : 0.28),
              ),
            ),
            child: SelectableText(
              code,
              textAlign: TextAlign.center,
              style: text.headlineSmall?.copyWith(
                color: p.accent,
                fontWeight: FontWeight.w900,
                letterSpacing: 3.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Oda kodunu kopyala'),
            style: OutlinedButton.styleFrom(
              foregroundColor: p.accent,
              backgroundColor: dark
                  ? const Color(0xFF122029).withValues(alpha: 0.88)
                  : p.tint,
              side: BorderSide(
                color: p.accent.withValues(alpha: dark ? 0.50 : 0.40),
                width: 1.1,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Oda kodu kopyalandı.')),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}

class OnlineModeTile extends StatelessWidget {
  const OnlineModeTile({super.key, required this.mode, required this.ranked, required this.onTap});
  final OnlinePlayMode mode;
  final bool ranked;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final accent = ranked ? colors.accent : (dark ? PitchColors.goldBright : colors.gold);
    final actionPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: dark
            ? PitchColors.vipGlassRaised.withValues(alpha: 0.88)
            : accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accent.withValues(alpha: dark ? 0.52 : 0.40),
          width: 1.1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ranked ? Icons.public_rounded : Icons.key_rounded,
            size: 15,
            color: accent,
          ),
          const SizedBox(width: 5),
          Text(
            ranked ? 'Eşleş' : 'Oda kur',
            style: text.labelLarge?.copyWith(
              color: accent,
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(width: 3),
          Icon(Icons.arrow_forward_rounded, size: 15, color: accent),
        ],
      ),
    );
    final iconWidget = ArenaJeModeIcon(
      assetPath: arenaJeAssetForOnlineWire(mode.wireName),
      fallbackIcon: mode.icon,
      accent: accent,
      size: 48,
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          mode.title,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          mode.subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall?.copyWith(color: colors.muted),
        ),
      ],
    );

    return Semantics(
      button: true,
      label:
          '${mode.title}. ${ranked ? 'Rakip eşleştirme' : 'Oda kur veya kodla katıl'}',
      excludeSemantics: true,
      child: MatchdayGlassCard(
        borderRadius: 20,
        padding: EdgeInsets.zero,
        borderColor: accent.withValues(alpha: dark ? 0.34 : 0.24),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stacked =
                      constraints.maxWidth < 290 ||
                      MediaQuery.textScalerOf(context).scale(16) > 22;
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            iconWidget,
                            const SizedBox(width: 12),
                            Expanded(child: copy),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: actionPill,
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      iconWidget,
                      const SizedBox(width: 12),
                      Expanded(child: copy),
                      const SizedBox(width: 8),
                      actionPill,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
