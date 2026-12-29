import 'package:flutter/material.dart';

import '../models/grid_club_pool.dart';
import '../theme/ortak_saha_theme.dart';
import 'hub_ui.dart';

class GridClubPoolPicker extends StatefulWidget {
  const GridClubPoolPicker({super.key});
  @override
  State<GridClubPoolPicker> createState() => _GridClubPoolPickerState();
}

class _GridClubPoolPickerState extends State<GridClubPoolPicker> {
  GridClubPool? _pool;

  @override
  void initState() {
    super.initState();
    GridClubPoolStore.load().then((value) {
      if (mounted) setState(() => _pool = value);
    });
  }

  Future<void> _edit() async {
    final selected = await showModalBottomSheet<GridClubPool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (_) => _PoolSheet(initial: _pool!),
    );
    if (selected != null && mounted) setState(() => _pool = selected);
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    return MatchdayVipPanel(
      accentColor: p.accent,
      borderRadius: 18,
      padding: const EdgeInsets.all(14),
      topHighlightColors: [
        Colors.transparent,
        PitchColors.goldBright.withValues(alpha: dark ? 0.55 : 0.30),
        p.accent.withValues(alpha: dark ? 0.65 : 0.36),
        Colors.transparent,
      ],
      onTap: _pool == null ? null : _edit,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          HubIconBox(Icons.tune_rounded, size: 46, color: p.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Kulüp havuzu',
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (_pool != null)
                      HubPill(
                        _pool!.label,
                        color: p.accent,
                        background: p.tint,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _pool == null
                      ? 'Yükleniyor…'
                      : 'Üç Grid modunda, yeni oyunlarda geçerli.',
                  style: text.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Değiştir',
                style: text.labelSmall?.copyWith(
                  color: p.accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.accent, size: 20),
            ],
          ),
        ],
      ),
    );
  }
}

class _PoolSheet extends StatefulWidget {
  const _PoolSheet({required this.initial});
  final GridClubPool initial;
  @override
  State<_PoolSheet> createState() => _PoolSheetState();
}

class _PoolSheetState extends State<_PoolSheet> {
  late GridPoolKind _kind = widget.initial.kind;
  late final Set<String> _leagues = {...widget.initial.leagues};
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final pool = GridClubPool(kind: _kind, leagues: Set.unmodifiable(_leagues));
    try {
      await GridClubPoolStore.save(pool);
      if (mounted) Navigator.pop(context, pool);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Kaydedilemedi. Tekrar dene.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final canApply =
        !_saving && !(_kind == GridPoolKind.leagues && _leagues.isEmpty);
    final limeTone = dark ? PitchColors.lime : p.limeInk;

    return PopScope(
      canPop: !_saving,
      child: FractionallySizedBox(
        heightFactor: .85,
        child: MatchdaySheetFrame(
          accentColor: p.accent,
          child: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Text(
                  'Kulüp havuzunu seç',
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text(
                  'Seçimin sorulardaki kulüpleri belirler. Kriterleri sağlayan tüm futbolcu cevapları geçerlidir.',
                  style: text.bodySmall?.copyWith(color: p.muted),
                ),
                const SizedBox(height: 16),
                for (final entry in const {
                  GridPoolKind.popular: 'Popüler kulüpler',
                  GridPoolKind.leagues: 'Lig seç',
                  GridPoolKind.broad: 'Geniş havuz',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MatchdayVipPanel(
                      accentColor: _kind == entry.key ? p.accent : null,
                      borderRadius: 16,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onTap: _saving
                          ? null
                          : () => setState(() => _kind = entry.key),
                      child: Row(
                        children: [
                          Icon(
                            _kind == entry.key
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: _kind == entry.key ? p.accent : p.muted,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.value,
                                  style: text.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: _kind == entry.key
                                        ? p.text
                                        : p.text.withValues(alpha: 0.90),
                                  ),
                                ),
                                if (entry.key == GridPoolKind.broad) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Daha az bilinen kulüpler de çıkabilir.',
                                    style: text.bodySmall?.copyWith(
                                      color: p.muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (_kind == entry.key)
                            Icon(
                              Icons.check_circle_rounded,
                              color: p.accent,
                              size: 20,
                            ),
                        ],
                      ),
                    ),
                  ),
                if (_kind == GridPoolKind.leagues) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Bir veya daha fazla lig seç.',
                    style: text.labelLarge?.copyWith(
                      color: p.muted,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final entry in GridClubPool.labels.entries)
                        FilterChip(
                          label: Text(entry.value),
                          selected: _leagues.contains(entry.key),
                          backgroundColor: dark
                              ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                              : p.surface,
                          selectedColor: dark
                              ? Color.lerp(
                                  PitchColors.vipGlassRaised,
                                  p.accent,
                                  0.24,
                                )!.withValues(alpha: 0.94)
                              : p.tint,
                          checkmarkColor: p.accent,
                          side: BorderSide(
                            color: _leagues.contains(entry.key)
                                ? p.accent.withValues(alpha: 0.80)
                                : (dark
                                      ? Colors.white.withValues(alpha: 0.14)
                                      : p.border),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                          onSelected: _saving
                              ? null
                              : (value) => setState(() {
                                  value
                                      ? _leagues.add(entry.key)
                                      : _leagues.remove(entry.key);
                                }),
                        ),
                    ],
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: text.bodySmall?.copyWith(
                      color: p.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: limeTone,
                      foregroundColor: PitchColors.onAction,
                      disabledBackgroundColor: limeTone.withValues(
                        alpha: dark ? 0.18 : 0.25,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      textStyle: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    onPressed: canApply ? _save : null,
                    child: Text(_saving ? 'Kaydediliyor…' : 'Uygula'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
