import '../app/app_feedback.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/rewarded_ad_models.dart';
import '../services/warm_up.dart';
import '../services/choice_service.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart';
import '../widgets/higher_lower_board.dart';
import '../widgets/manager_ui.dart';
import '../widgets/player_portrait.dart';
import '../widgets/game_ui.dart';
import '../widgets/hub_ui.dart';
import '../widgets/paid_hint_button.dart';
import '../widgets/hint_panel.dart';
import '../widgets/share_result.dart';
import '../widgets/stadium_backdrop.dart';
import '../services/game_error.dart';
import '../theme/ortak_saha_theme.dart';

class ChoicePage extends StatefulWidget {
  const ChoicePage({
    super.key,
    required this.mode,
    this.service,
    this.initialTheme,
    this.initialMetric,
    this.initialCategory = 'player',
    this.recordsInitially = false,
  });
  final String mode, initialCategory;
  final String? initialTheme, initialMetric;
  final ChoiceService? service;
  final bool recordsInitially;
  @override
  State<ChoicePage> createState() => _ChoicePageState();
}

class _ChoicePageState extends State<ChoicePage> with WidgetsBindingObserver {
  PitchColors get palette => PitchColors.of(context);
  Color get accent => palette.accent;
  late final ChoiceService service;
  Map<String, dynamic> data = {};
  bool busy = true, records = false, configuring = false, training = false;
  String? fatalError, actionError, themeId, metricId;
  String category = 'player', type = 'objective', personalId = 'favorites';
  int size = 16;
  int? previewSlot;
  final List<Map<String, dynamic>> older = [];
  bool get tot => widget.mode == 'this_or_that';
  bool get hl => widget.mode == 'higher_lower';
  Map<String, dynamic> get run => rewardMap(data['session']);
  Map<String, dynamic> get catalog => rewardMap(data['catalog']);
  List<Map<String, dynamic>> rows(dynamic value) =>
      (value as List? ?? []).map(rewardMap).toList();
  List<Map<String, dynamic>> get themes => rows(catalog['themes']);
  List<Map<String, dynamic>> get metrics => rows(catalog['metrics']);
  String get title => tot
      ? 'O mu Bu mu?'
      : hl
      ? 'Higher or Lower'
      : 'Blind Ranking';
  @override
  void initState() {
    super.initState();
    service = widget.service ?? ChoiceService();
    if (widget.service == null) WarmUp.functions(['prepareChoice', 'actChoice']);
    records = widget.recordsInitially;
    category = widget.initialCategory;
    themeId = widget.initialTheme;
    metricId = widget.initialMetric;
    size = tot ? 16 : 5;
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) load();
  }

  void selections() {
    if (run.isNotEmpty) {
      training = run['training'] == true;
      themeId = run['bracketId'] ?? themeId;
      metricId = run['metricId'] ?? metricId;
      if (!hl) size = (run['size'] as num? ?? size).toInt();
      if (tot) {
        category = '${run['type'] ?? category}';
      } else if (!hl) {
        type = '${run['type'] ?? type}';
        personalId = '${run['themeId'] ?? personalId}';
      }
    }
    if (run.isEmpty &&
        !tot &&
        !hl &&
        !metrics.any((m) => m['gatePassed'] == true)) {
      type = 'personal';
    }
    final available = themes.where((t) => t['type'] == category).toList();
    if (!available.any((t) => t['id'] == themeId) && available.isNotEmpty) {
      themeId = '${available.first['id']}';
    }
    if (!metrics.any((m) => m['id'] == metricId) && metrics.isNotEmpty) {
      metricId =
          '${(metrics.where((m) => m['gatePassed'] == true).firstOrNull ?? metrics.first)['id']}';
    }
  }

  Future<void> load({bool more = false}) async {
    if (mounted) {
      setState(() {
        busy = true;
        fatalError = null;
        actionError = null;
      });
    }
    try {
      final result = await service.load(
        widget.mode,
        offset: more ? (data['nextOffset'] as num? ?? 0).toInt() : 0,
      );
      if (!mounted) return;
      setState(() {
        if (more) {
          older.addAll(rows(data['archive']));
        } else {
          older.clear();
        }
        data = result;
        selections();
        previewSlot = null;
      });
    } catch (e) {
      if (mounted) setState(() => fatalError = gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> action(
    String action, [
    Map<String, dynamic> extra = const {},
  ]) async {
    if (busy || fatalError != null) return;
    setState(() {
      busy = true;
      actionError = null;
    });
    try {
      final result = await service.mutate({
        'mode': widget.mode,
        'sessionId': run['id'],
        'revision': run['revision'],
        'action': action,
        ...extra,
      });
      if (!mounted) return;
      final before = run;
      setState(() {
        data = result;
        previewSlot = null;
        configuring = false;
      });
      // Higher or Lower reveals each guess; other actions fall back to the counters.
      if (run['answered'] == true && before['answered'] != true) {
        AppFeedback.answer(correct: run['correct'] == true);
      } else {
        AppFeedback.answerFrom(before, run);
      }
    } catch (e) {
      if (mounted) setState(() => actionError = gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> prepare({bool daily = false}) async {
    if (busy || fatalError != null) return;
    setState(() {
      busy = true;
      actionError = null;
    });
    try {
      final result = await service.mutate({
        'mode': widget.mode,
        'version': data['version'],
        if (tot && daily) 'daily': true,
        if (tot && !daily) ...{'bracketId': themeId, 'size': size},
        if (!tot && (hl || type == 'objective')) 'training': training,
        if (hl) 'metricId': metricId,
        if (!tot && !hl) ...{
          'size': size,
          'type': type,
          if (type == 'personal')
            'themeId': personalId
          else
            'metricId': metricId,
        },
      }, prepare: true);
      if (mounted) {
        setState(() {
          data = result;
          configuring = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => actionError = gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> finish() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Oyunu sonlandır?'),
        content: Text(
          hl
              ? 'Serin kaydedilecek. Bu oyuna geri dönemezsin.'
              : 'Tamamlanmamış seçimlerin için bitirme ödülü verilmez. Bu oyuna geri dönemezsin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sonlandır'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await action('finish');
  }

  String get _modeAsset => tot
      ? arenaJeModeAsset('this_or_that')
      : hl
      ? arenaJeModeAsset('higher_lower')
      : arenaJeModeAsset('blind_ranking');

  IconData get _modeIcon => tot
      ? Icons.compare_arrows_rounded
      : hl
      ? Icons.swap_vert_rounded
      : Icons.format_list_numbered_rounded;

  Color get _modeAccent => tot
      ? (Theme.of(context).brightness == Brightness.dark
            ? PitchColors.goldBright
            : hubAmber(context))
      : accent;

  Widget _modeHeroCard(String headingText, String bodyText) {
    final text = Theme.of(context).textTheme;
    final tone = _modeAccent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: HubHeroCard(
        accent: tone,
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ArenaJeEmblemBadge(
              assetPath: _modeAsset,
              accent: tone,
              size: 56,
              fallback: Icon(_modeIcon, color: tone, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    headingText,
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (bodyText.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      bodyText,
                      style: text.bodyMedium?.copyWith(color: palette.muted),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _vipAppBarAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    bool active = false,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active
              ? accent.withValues(alpha: dark ? 0.22 : 0.14)
              : (dark
                    ? const Color(0xFF101E28).withValues(alpha: 0.86)
                    : palette.surface.withValues(alpha: 0.92)),
          border: Border.all(
            color: active
                ? accent.withValues(alpha: 0.65)
                : (dark
                      ? Colors.white.withValues(alpha: 0.14)
                      : palette.border),
          ),
        ),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 20, color: active ? accent : palette.text),
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          padding: EdgeInsets.zero,
        ),
      ),
    );
  }

  Widget panel(List<Widget> children, {Color? accentColor}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: MatchdayVipPanel(
      accentColor: accentColor,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    ),
  );
  Widget note(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: palette.muted),
    ),
  );
  Widget button(
    String text,
    VoidCallback? onPressed, {
    bool secondary = false,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        width: double.infinity,
        child: secondary
            ? OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  backgroundColor: dark
                      ? PitchColors.vipGlass.withValues(alpha: 0.84)
                      : palette.surface.withValues(alpha: 0.94),
                  foregroundColor: palette.text,
                  side: BorderSide(
                    color: accent.withValues(alpha: dark ? 0.48 : 0.36),
                    width: 1.2,
                  ),
                ),
                onPressed: busy ? null : onPressed,
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              )
            : FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  backgroundColor: dark ? Arena.lime : accent,
                  foregroundColor: dark ? PitchColors.onAction : Colors.white,
                  textStyle: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
                onPressed: busy ? null : onPressed,
                child: Text(text, textAlign: TextAlign.center),
              ),
      ),
    );
  }
  Widget chips(
    List<(String, String)> items,
    String current,
    void Function(String) change,
  ) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeTone = dark ? Arena.lime : accent;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: items.map((item) {
        final selected = current == item.$1;
        // Button height follows the wrapped label, including accessibility scaling.
        return Semantics(
          selected: selected,
          inMutuallyExclusiveGroup: true,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              foregroundColor: selected ? activeTone : palette.text,
              backgroundColor: selected
                  ? (dark
                        ? Color.alphaBlend(
                            activeTone.withValues(alpha: 0.16),
                            PitchColors.vipGlass.withValues(alpha: 0.92),
                          )
                        : palette.tint)
                  : (dark
                        ? PitchColors.vipGlass.withValues(alpha: 0.86)
                        : palette.surface),
              textStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              side: BorderSide(
                color: selected
                    ? activeTone
                    : (dark
                          ? Colors.white.withValues(alpha: 0.14)
                          : palette.border),
                width: selected ? 1.5 : 1,
              ),
            ),
            onPressed: busy
                ? null
                : () => setState(() {
                    actionError = null;
                    change(item.$1);
                  }),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Icon(Icons.check_rounded, size: 18, color: activeTone),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    item.$2,
                    softWrap: true,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  /// Fixed, short option sets; open-ended lists keep [chips].
  Widget segmented(
    String label,
    List<(String, String)> items,
    String current,
    void Function(String) change,
  ) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 8),
    child: HubSegmented<String>(
      label: label,
      options: {for (final i in items) i.$1: i.$2},
      value: current,
      onChanged: busy
          ? null
          : (v) => setState(() {
              actionError = null;
              change(v);
            }),
    ),
  );
  Widget rewards() => panel([
    Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        iconColor: accent,
        collapsedIconColor: palette.muted,
        title: Text(
          'Ödüller ve günlük haklar',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        children: [
          note(
            tot
                ? '16 / 32 / 64 / 128 aday: 2 / 3 / 4 / 5 coin. İstanbul gününde en fazla 2 ödüllü turnuva; aynı tema ve boyut günde bir kez. Üst sınır 10 coin + 20 XP.'
                : hl
                ? '5 / 10 / 20 seri: 1 / 2 / 3 coin. Aynı kriterde yalnızca yeni eşiğin farkı ödenir. İstanbul gününde toplam en fazla 6 coin + 12 XP.'
                : '5 / 10 oyuncu: 2 / 3 coin. UTC gününde (Türkiye saatiyle 03:00’te yenilenir) ilk 2 tam liste ödüllü; bunlardan en fazla biri kişisel liste olabilir. Üst sınır 6 coin + 12 XP.',
          ),
          note(
            tot
                ? 'İlk şampiyon, oyuncu şampiyonu, kulüp şampiyonu ve 4 farklı tema: birer kez 2 coin + 4 XP. Bir turnuva bitirme günlük görevi: ortak görev sınırı içinde 2 coin + 4 XP.'
                : hl
                ? 'İlk 5 / 10 / 20 seri ve 3 farklı kriterde 5 seri (üçten az kriter açıksa hepsinde): sırasıyla 1 / 2 / 2 / 3 coin, iki katı XP. Her koşuda bir joker. Başarımlar hesap başına bir kez.'
                : 'İlk liste 1; ilk 10’lu liste 2; 10’lu listede 80+ ya da kusursuz 5’li liste 2; kusursuz 10’lu liste 3; ilk kişisel liste 1; üç istatistik kriteri (üçten az açıksa hepsi) 2 coin. İki katı XP. Her başarım bir kez. Her listede değerleri birbirine yakın en az bir çift bulunur.',
          ),
          note(
            'Ödüller bağlı hesap ve sunucu doğrulaması gerektirir. Misafir oyunları sonradan ödüle çevrilmez.',
          ),
        ],
      ),
    ),
    note(
      'Bugün: ${rewardMap(data['daily'])['coins'] ?? 0} coin · ${data['dayZone'] ?? (tot || hl ? 'Europe/Istanbul' : 'UTC')}',
    ),
    if (rewardMap(data['availability'])['rewardsEnabled'] != true)
      note('Ödüller bu sürümde henüz açılmadı.'),
  ]);
  Widget setup() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final theme =
        themes.where((t) => t['id'] == themeId).firstOrNull ??
        <String, dynamic>{};
    final formats = rows(theme['formats']);
    final metric =
        metrics.where((m) => m['id'] == metricId).firstOrNull ??
        <String, dynamic>{};
    final approved = formats.any(
      (f) => f['size'] == size && f['approved'] == true,
    );
    final canStart =
        rewardMap(data['availability'])['enabled'] == true &&
        data['offline'] != true &&
        (tot
            ? formats.any((f) => f['size'] == size)
            : !hl && type == 'personal' || metric['gatePassed'] == true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _modeHeroCard(
          tot
              ? 'Favorini şampiyon yap'
              : hl
              ? 'Hangi istatistikte kapışalım?'
              : 'Yerini seç. Kararını kilitle.',
          tot
              ? 'Doğru cevap yok. İki adaydan favorini seç; tek şampiyona ulaş.'
              : hl
              ? 'İki oyuncu karşılaşır: gizli değer, gösterilenden çok mu az mı? Bir joker hakkın var, ikinci yanlış seriyi bitirir. Süre sınırı yok.'
              : 'Oyuncular birer birer açılır. Boş bir sıra seçip onayla. Kilitlenen sıra değişmez.',
        ),
        panel([
          if (hl && !metrics.any((m) => m['gatePassed'] == true))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ArenaNote(
                icon: Icons.hourglass_bottom_rounded,
                color: hubAmber(context),
                text:
                    'İstatistikler incelemede. Doğrulanmış bir karşılaştırma havuzu yayımlandığında bu oyun açılacak. Enerji harcanmaz.',
              ),
            ),
          if (tot) ...[
            segmented(
              'Kategori',
              const [('player', 'Oyuncular'), ('club', 'Kulüpler')],
              category,
              (v) {
                category = v;
                themeId = themes.firstWhere((t) => t['type'] == v)['id'];
                size = 16;
              },
            ),
            const SizedBox(height: 6),
            for (final t in themes.where((t) => t['type'] == category))
              Builder(
                builder: (context) {
                  final id = '${t['id']}';
                  final selected = themeId == id;
                  final tone = _modeAccent;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Semantics(
                      selected: selected,
                      inMutuallyExclusiveGroup: true,
                      button: true,
                      child: Material(
                        color: selected
                            ? (dark
                                  ? Color.alphaBlend(
                                      tone.withValues(alpha: 0.16),
                                      PitchColors.vipGlass.withValues(
                                        alpha: 0.92,
                                      ),
                                    )
                                  : tone.withValues(alpha: 0.10))
                            : (dark
                                  ? PitchColors.vipGlass.withValues(
                                      alpha: 0.84,
                                    )
                                  : palette.surface),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: selected
                                ? tone
                                : (dark
                                      ? Colors.white.withValues(alpha: 0.12)
                                      : palette.border),
                            width: selected ? 1.5 : 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: busy
                              ? null
                              : () => setState(() {
                                  actionError = null;
                                  themeId = id;
                                  size = 16;
                                }),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  selected
                                      ? Icons.radio_button_checked_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 20,
                                  color: selected ? tone : palette.muted,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${t['title']}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${t['candidateCount']} aday',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: palette.muted),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 18,
                                    color: tone,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            segmented(
              'Turnuva boyutu',
              formats
                  .map((f) => ('${f['size']}', '${f['size']} aday'))
                  .toList(),
              '$size',
              (v) => size = int.parse(v),
            ),
            if (!approved)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ArenaNote(
                  icon: Icons.science_outlined,
                  color: hubAmber(context),
                  text:
                      'Ödülsüz deneme: Bu temanın sezon bilgileri ve kısa listeleri inceleme bekliyor. Enerji harcanmaz; doğrulanmamış istatistikler gösterilmez.',
                ),
              ),
          ],
          if (!tot && !hl) ...[
            segmented(
              'Sıralama türü',
              const [
                ('objective', 'İstatistik Sıralaması'),
                ('personal', 'Benim Sıralamam'),
              ],
              type,
              (v) => type = v,
            ),
            segmented(
              'Liste',
              const [('5', '5 oyuncu'), ('10', '10 oyuncu')],
              '$size',
              (v) => size = int.parse(v),
            ),
            if (type == 'personal') ...[
              note(
                'Favorilerini sırala. Bu listede doğru sıra, puan veya rekor yok.',
              ),
              chips(
                rows(
                  catalog['personal'],
                ).map((t) => ('${t['id']}', '${t['label']}')).toList(),
                personalId,
                (v) => personalId = v,
              ),
            ],
          ],
          if (hl || !tot && type == 'objective') ...[
            ...metricPicker(),
            if (metrics.any((m) => m['gatePassed'] != true))
              Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  leading: Icon(Icons.lock_outline, color: palette.muted),
                  title: Text(
                    'İncelemedeki ölçütler (${metrics.where((m) => m['gatePassed'] != true).length})',
                  ),
                  children: metrics
                      .where((m) => m['gatePassed'] != true)
                      .map(
                        (m) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${m['label'] ?? m['id']}'),
                          subtitle: Text(
                            '${m['reason'] ?? 'Kaynak doğrulaması bekleniyor.'}',
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
          ],
          if (!tot &&
              (hl || type == 'objective') &&
              data['trainingAvailable'] == true)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Antrenman'),
              subtitle: const Text(
                'İsteğe bağlı ücretli destek. Enerji, normal rekor, ödül ve ustalık yok.',
              ),
              value: training,
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      actionError = null;
                      training = v;
                    }),
            ),
          note(
            data['linked'] != true
                ? 'Misafir denemesi: 0 enerji · Bağlı hesap olmadan ödül verilmez.'
                : 'Yeni oyun: ${training || tot && !approved ? 0 : data['energyCost'] ?? 0} enerji · Kayıtlı oyuna devam: 0 enerji',
          ),
          if (rewardMap(data['availability'])['enabled'] != true)
            note('Güncelleme henüz kullanıma açılmadı.'),
          button('Oyunu hazırla', canStart ? prepare : null),
          if (tot) ...[
            button(
              'Günün turnuvası',
              rewardMap(data['availability'])['enabled'] == true &&
                      data['offline'] != true &&
                      !busy
                  ? () => prepare(daily: true)
                  : null,
              secondary: true,
            ),
            note(
              'Herkes bugün aynı temayı aynı eşleşmelerle oynar. Sonunda şampiyonunu kaç kişinin seçtiğini görürsün.',
            ),
          ],
        ]),
        rewards(),
      ],
    );
  }

  // Statistic cards, grouped; the chosen one states its data scope right away.
  List<Widget> metricPicker() {
    final open = metrics.where((m) => m['gatePassed'] == true).toList();
    final groups = <String>{for (final m in open) '${m['group'] ?? ''}'};
    IconData icon(String group) => const {
      'Piyasa': Icons.euro_rounded,
      'Millî takım': Icons.flag_rounded,
      'Avrupa': Icons.emoji_events_outlined,
      'Ligler': Icons.sports_soccer_rounded,
      'Oyuncu': Icons.person_outline_rounded,
    }[group] ??
        Icons.bar_chart_rounded;
    final chosen = open.where((m) => m['id'] == metricId).firstOrNull;
    return [
      for (final group in groups) ...[
        if (group.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Text(
              upperTr(group),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: palette.muted,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
          ),
        for (final m in open.where((m) => '${m['group'] ?? ''}' == group))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: MetricTile(
              label: '${m['label'] ?? m['id']}',
              icon: icon(group),
              selected: metricId == m['id'],
              onTap: busy
                  ? null
                  : () => setState(() {
                      actionError = null;
                      metricId = '${m['id']}';
                    }),
            ),
          ),
      ],
      if (chosen?['scopeLabel'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: ArenaNote(text: '${chosen!['scopeLabel']}'),
        ),
    ];
  }

  Widget person(
    Map<String, dynamic> p, {
    String? caption,
    bool compact = false,
    Color? ringColor,
  }) {
    final id = int.tryParse('${p['playerId'] ?? ''}');
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = ringColor ?? accent;
    final facts = (p['verifiedFacts'] as List? ?? [])
        .map((f) => '$f'.trim())
        .where((f) => f.isNotEmpty)
        .toList();
    final metaLine = playerMeta(p);
    return Column(
      children: [
        if (!compact) ...[
          if (p['type'] == 'club')
            Container(
              width: 74,
              height: 74,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dark
                    ? PitchColors.vipGlass.withValues(alpha: 0.90)
                    : palette.raised,
                border: Border.all(
                  color: tone.withValues(alpha: dark ? 0.65 : 0.45),
                  width: 2,
                ),
                boxShadow: dark
                    ? [
                        BoxShadow(
                          color: tone.withValues(alpha: 0.24),
                          blurRadius: 14,
                        ),
                      ]
                    : null,
              ),
              child: CriterionMark(
                ArenaCriterion({'label': '${p['name'] ?? ''}', 'type': 'club'}),
                size: 54,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: tone.withValues(alpha: dark ? 0.72 : 0.48),
                  width: 2,
                ),
                boxShadow: dark
                    ? [
                        BoxShadow(
                          color: tone.withValues(alpha: 0.22),
                          blurRadius: 12,
                        ),
                      ]
                    : null,
              ),
              child: PlayerPortrait(
                playerId: id ?? -1,
                size: 72,
                fallback: Icon(Icons.person_outline, size: 44, color: tone),
              ),
            ),
          const SizedBox(height: 10),
        ],
        Text(
          '${p['name'] ?? 'Aday'}',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: compact ? 16 : 21,
            fontWeight: FontWeight.w800,
            fontFamily: 'Satoshi',
          ),
        ),
        if (p['seasonKey'] != null ||
            (p['badge'] != null && p['badge'] != '')) ...[
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              if (p['seasonKey'] != null)
                HubPill(
                  '${p['seasonKey']}',
                  color: tone,
                  background: tone.withValues(alpha: 0.14),
                ),
              if (p['badge'] != null && p['badge'] != '')
                HubPill(
                  '${p['badge']}',
                  color: palette.muted,
                  background: palette.raised,
                ),
            ],
          ),
        ],
        if (metaLine.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            metaLine,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.muted),
          ),
        ],
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in facts)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: dark
                        ? PitchColors.vipGlassHighlight.withValues(alpha: 0.84)
                        : palette.raised,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.10)
                          : palette.border,
                    ),
                  ),
                  child: Text(
                    f,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: palette.text),
                  ),
                ),
            ],
          ),
        ],
        if (caption != null) note(caption),
      ],
    );
  }

  Widget tree(Map<String, dynamic> r) {
    final candidates = rewardMap(r['candidates']);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final history = rows(r['history']);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        iconColor: accent,
        collapsedIconColor: palette.muted,
        title: Text(
          'Turnuva ağacı',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        children: [
          for (final e in history)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: dark
                      ? PitchColors.vipGlass.withValues(alpha: 0.84)
                      : palette.raised,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: dark
                        ? Colors.white.withValues(alpha: 0.10)
                        : palette.border,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.emoji_events_rounded, size: 18, color: gold),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${e['matchNumber']}. ${candidateLabel(rewardMap(candidates[e['winnerId']]))}',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${candidateLabel(rewardMap(candidates[e['leftId']]))} × ${candidateLabel(rewardMap(candidates[e['rightId']]))}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget tournament() {
    final candidates = rewardMap(run['candidates']);
    final count = rows(run['history']).length;
    final total = (run['size'] as num? ?? 16).toInt() - 1;
    final round = run['roundSize'];
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final roundLabel = round == 2
        ? 'Final'
        : round == 4
        ? 'Yarı final'
        : round == 8
        ? 'Çeyrek final'
        : 'Son $round';
    Widget duelCard(String side, Color tone) {
      final candidate = rewardMap(candidates[run[side]]);
      return MatchdayVipPanel(
        accentColor: tone,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            person(candidate, ringColor: tone),
            const SizedBox(height: 12),
            button(
              'Seç: ${candidate['name']}',
              () => action('choose', {'candidateId': run[side]}),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        panel([
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                roundLabel,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              HubPill(
                'Seçim ${count + 1} / $total',
                color: gold,
                background: gold.withValues(alpha: 0.14),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: total > 0 ? (count / total).clamp(0.0, 1.0) : 0.0,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
            color: dark ? Arena.lime : accent,
            backgroundColor: dark
                ? Colors.white.withValues(alpha: 0.12)
                : palette.raised,
          ),
        ]),
        duelCard('leftId', accent),
        SizedBox(
          height: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const ManagerAppBarHairline(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: dark
                      ? PitchColors.vipGlass.withValues(alpha: 0.94)
                      : palette.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: gold.withValues(alpha: dark ? 0.72 : 0.55),
                    width: 1.2,
                  ),
                  boxShadow: dark
                      ? [
                          BoxShadow(
                            color: gold.withValues(alpha: 0.24),
                            blurRadius: 10,
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  'VS',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: gold,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        duelCard('rightId', gold),
        const SizedBox(height: 12),
        button(
          'Son seçimi geri al',
          count > 0 ? () => action('undo') : null,
          secondary: true,
        ),
        const SizedBox(height: 6),
        panel([tree(run)]),
      ],
    );
  }

  String number(dynamic n, [String? metric]) {
    if (n == null) return '?';
    final id = metric ?? metricId ?? '';
    final known = metrics.where((m) => m['id'] == id).firstOrNull;
    final v = n as num;
    // Goals per match is a ratio: two decimals, Turkish comma.
    if (id.contains('per_match')) {
      return v.toStringAsFixed(2).replaceAll('.', ',');
    }
    if (id.contains('market_value')) {
      final millions = v / 1000000;
      final shown = millions == millions.roundToDouble()
          ? millions.toStringAsFixed(0)
          : millions.toStringAsFixed(1).replaceAll('.', ',');
      return '€${shown}M';
    }
    if (id == 'birth_year') return v.toStringAsFixed(0);
    final value = v
        .toStringAsFixed(0)
        .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');
    final unit = '${known?['unit'] ?? ''}';
    return id == 'height_cm' && unit.isNotEmpty ? '$value $unit' : value;
  }

  List<Widget> metricContext(Map<String, dynamic> r) {
    final m = rewardMap(r['metric']).isNotEmpty
        ? rewardMap(r['metric'])
        : metrics.where((m) => m['id'] == r['metricId']).firstOrNull ??
              <String, dynamic>{};
    return [
      if (m['label'] != null && r['mode'] == 'blind_ranking')
        note('${m['label']}'),
      if (m['scopeLabel'] != null ||
          m['poolLabel'] != null ||
          (m['sources'] is List && (m['sources'] as List).isNotEmpty))
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            iconColor: accent,
            collapsedIconColor: palette.muted,
            title: const Text('Kapsam ve kaynak'),
            children: [
              if (m['scopeLabel'] != null) note('${m['scopeLabel']}'),
              if (m['poolLabel'] != null) note('${m['poolLabel']}'),
              if (m['edition'] != null) note('${m['edition']}'),
              for (final source in m['sources'] as List? ?? const [])
                SelectableText('$source'),
            ],
          ),
        ),
    ];
  }

  Future<void> _watchTrainingHint(
    Map<String, dynamic> r, {
    String? itemId,
  }) async {
    if (busy || fatalError != null) return;
    setState(() {
      busy = true;
      actionError = null;
    });
    var ok = false;
    try {
      await service.watchHint(r, 'boost_basic', itemId: itemId);
      ok = true;
    } catch (e) {
      if (mounted) {
        setState(() => actionError = gameErrorMessage(e));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
    if (ok && mounted) await load();
  }

  Widget trainingSupport(Map<String, dynamic> r) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      note('Antrenman · Normal rekor, ödül ve ustalığa eklenmez.'),
      if (_isChoiceAssisted(r)) note('Yardımlı'),
      if (hintEntry(
            r,
            disabled:
                busy ||
                fatalError != null ||
                data['offline'] == true ||
                r['finished'] == true ||
                r['answered'] == true,
            send: (p) => action('hint', {
              ...p,
              'questionId': hl
                  ? rewardMap(r['question'])['id']
                  : rewardMap(r['current'])['id'],
            }),
            watch: (id) => _watchTrainingHint(r, itemId: id),
          )
          case final w?)
        w
      else if (r['trainingHint'] != null)
        note('${r['trainingHint']}')
      else if (r['finished'] != true &&
          r['answered'] != true &&
          rewardMap(r['support'])['version'] == 1)
        PaidHintButton(
          session: r,
          sku: 'boost_basic',
          label: hl ? 'İstatistik aralığı' : 'Sıra aralığı',
          disabled: busy || fatalError != null || data['offline'] == true,
          onUse: (payment) => action('hint', {
            ...payment,
            'questionId': hl
                ? rewardMap(r['question'])['id']
                : rewardMap(r['current'])['id'],
          }),
          onWatch: () => _watchTrainingHint(r),
        ),
    ],
  );
  Widget higher(Map<String, dynamic> r) {
    final q = rewardMap(r['question']);
    final metric = rewardMap(r['metric']).isNotEmpty
        ? rewardMap(r['metric'])
        : metrics.where((m) => m['id'] == r['metricId']).firstOrNull;
    final metricId = '${r['metricId']}';
    final label = '${metric?['label'] ?? 'İstatistik'}';
    // The player with the visible value stays on top.
    final knownFirst = q['knownSide'] != 1;
    final known = knownFirst ? 'left' : 'right';
    final hidden = knownFirst ? 'right' : 'left';
    final answered = r['answered'] == true;
    final offline = data['offline'] == true;
    final hiddenColor = !answered
        ? Arena.lime
        : r['correct'] == true
        ? palette.success
        : palette.error;
    void guess(String direction) => action('guess', {
      'questionId': q['id'],
      'direction': direction,
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ArenaPill(
              filled: true,
              child: Text('${r['streak'] ?? 0} doğru seri'),
            ),
            // One joker per run: the first miss keeps the streak alive.
            if (r['finished'] != true)
              HubPill(
                r['jokerUsed'] == true ? 'Joker kullanıldı' : 'Joker hazır',
                icon: r['jokerUsed'] == true
                    ? Icons.block_rounded
                    : Icons.favorite_rounded,
                color: r['jokerUsed'] == true
                    ? palette.muted
                    : hubAmber(context),
                background: r['jokerUsed'] == true
                    ? palette.raised
                    : hubAmber(context).withValues(alpha: .14),
              ),
          ],
        ),
        const SizedBox(height: 12),
        VersusCard(
          player: rewardMap(q[known]),
          color: palette.accent,
          value: number(q['${known}Value'], metricId),
          caption: label,
        ),
        const VersusBadge(),
        VersusCard(
          player: rewardMap(q[hidden]),
          color: hiddenColor,
          value: q['${hidden}Value'] == null
              ? null
              : number(q['${hidden}Value'], metricId),
          caption: label,
          footer: answered || r['finished'] == true
              ? null
              : Row(
                  children: [
                    Expanded(
                      child: ArenaSecondaryButton(
                        icon: Icons.arrow_upward_rounded,
                        color: Arena.lime,
                        label: '${metric?['higherLabel'] ?? 'Daha yüksek'}',
                        onPressed: busy || offline
                            ? null
                            : () => guess('higher'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ArenaSecondaryButton(
                        icon: Icons.arrow_downward_rounded,
                        color: Arena.lime,
                        label: '${metric?['lowerLabel'] ?? 'Daha düşük'}',
                        onPressed: busy || offline
                            ? null
                            : () => guess('lower'),
                      ),
                    ),
                  ],
                ),
        ),
        if (answered) ...[
          const SizedBox(height: 12),
          ArenaNote(
            color: hiddenColor,
            icon: r['correct'] == true
                ? Icons.check_circle_rounded
                : Icons.cancel_rounded,
            text: r['correct'] == true
                ? 'Doğru!'
                : r['finished'] == true
                ? 'Seri tamamlandı'
                : 'Yanlış · joker devrede',
          ),
          if (r['correct'] != true && r['finished'] != true)
            note('Serin korunuyor. Bir sonraki yanlışta oyun biter.'),
          if (r['finished'] != true)
            button('Sonraki çift', offline ? null : () => action('next')),
        ],
        const SizedBox(height: 8),
        ...metricContext(r),
        if (r['finished'] != true && r['training'] == true) trainingSupport(r),
        const SizedBox(height: 16),
      ],
    );
  }

  Color _medalColor(int rank, bool dark) => switch (rank) {
    1 => dark ? PitchColors.goldBright : hubAmber(context),
    2 => dark ? const Color(0xFFC8D5E0) : const Color(0xFF6B7B88),
    3 => dark ? const Color(0xFFCD8B52) : const Color(0xFF9A5B25),
    _ => palette.muted,
  };

  String _rankingDirectionHint(Map<String, dynamic> r, int count) {
    final m = rewardMap(r['metric']).isNotEmpty
        ? rewardMap(r['metric'])
        : metrics.where((x) => x['id'] == r['metricId']).firstOrNull ??
              <String, dynamic>{};
    final id = '${m['id'] ?? r['metricId'] ?? ''}';
    final high = '${m['higherLabel'] ?? ''}'.trim();
    final low = '${m['lowerLabel'] ?? ''}'.trim();
    if (id == 'birth_year') {
      return '1. sıra: ${high.isNotEmpty ? high : 'Daha genç'} (en yüksek yıl) · $count. sıra: ${low.isNotEmpty ? low : 'Daha yaşlı'}';
    }
    if (high.isNotEmpty && low.isNotEmpty) {
      return '1. sıra: $high · $count. sıra: $low';
    }
    return '1. sıra = en yüksek · $count. sıra = en düşük';
  }

  Widget ranking(Map<String, dynamic> r, {bool result = false}) {
    final placements = rows(r['placements']);
    final count = (r['size'] as num? ?? 5).toInt();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return panel([
      heading(
        result
            ? r['type'] == 'personal'
                  ? 'Benim Sıralamam'
                  : 'Senin sıralaman'
            : '${placements.length + 1} / $count oyuncu',
      ),
      if (r['type'] == 'objective') ...metricContext(r),
      if (!result && r['training'] == true) trainingSupport(r),
      if (!result) ...[
        VersusCard(
          player: rewardMap(r['current']),
          color: Arena.lime,
          value: null,
          caption: rewardMap(r['metric'])['label']?.toString(),
        ),
        if (r['type'] == 'objective')
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: ArenaNote(
              icon: Icons.swap_vert_rounded,
              color: accent,
              text: _rankingDirectionHint(r, count),
            ),
          ),
        note('Bir boş sıra seç, ardından onayla. Sonraki oyuncu henüz gizli.'),
      ],
      for (var slot = 0; slot < count; slot++)
        Builder(
          builder: (context) {
            final p = placements.where((p) => p['slot'] == slot).firstOrNull;
            final chosen = previewSlot == slot && !result;
            final rank = slot + 1;
            final isTopThree = rank <= 3;
            final medalTone = _medalColor(rank, dark);
            final fill = chosen
                ? (dark
                      ? Color.alphaBlend(
                          Arena.lime.withValues(alpha: 0.16),
                          PitchColors.vipGlass.withValues(alpha: 0.92),
                        )
                      : palette.limeTint)
                : p != null
                ? (dark
                      ? Color.alphaBlend(
                          accent.withValues(alpha: 0.14),
                          PitchColors.vipGlass.withValues(alpha: 0.90),
                        )
                      : palette.tint)
                : (dark
                      ? PitchColors.vipGlass.withValues(alpha: 0.86)
                      : palette.surface);
            final borderColor = chosen
                ? Arena.lime
                : p != null
                ? accent.withValues(alpha: dark ? 0.62 : 0.48)
                : isTopThree
                ? medalTone.withValues(alpha: dark ? 0.42 : 0.30)
                : (dark
                      ? Colors.white.withValues(alpha: 0.12)
                      : palette.border);
            final slotText =
                '${slot + 1}. ${p == null ? 'Boş sıra' : rewardMap(p['player'])['name']}'
                '${result && r['completed'] == true && r['type'] == 'objective' && p != null ? ' · ${number(rewardMap(r['values'])[p['candidateId']], '${r['metricId']}')}' : ''}';
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 56),
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      backgroundColor: fill,
                      disabledBackgroundColor: fill,
                      side: BorderSide(
                        color: borderColor,
                        width: chosen ? 1.8 : 1.15,
                      ),
                    ),
                    onPressed:
                        result || p != null || busy || data['offline'] == true
                        ? null
                        : () => setState(() {
                            actionError = null;
                            previewSlot = slot;
                          }),
                    child: Row(
                      children: [
                        Icon(
                          isTopThree
                              ? Icons.emoji_events_rounded
                              : (p != null
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.format_list_numbered_rounded),
                          size: 20,
                          color: chosen
                              ? (dark ? Arena.lime : palette.limeInk)
                              : isTopThree
                              ? medalTone
                              : (p != null ? accent : palette.muted),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            slotText,
                            style: TextStyle(
                              fontWeight: p != null || chosen
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: p == null && !chosen
                                  ? palette.muted
                                  : palette.text,
                            ),
                          ),
                        ),
                        if (chosen)
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: dark ? Arena.lime : palette.limeInk,
                          ),
                      ],
                    ),
                  ),
                  if (chosen) ...[
                    button(
                      '${slot + 1}. sıraya yerleştir',
                      data['offline'] == true
                          ? null
                          : () => action('place', {
                              'slot': slot,
                              'candidateId': rewardMap(r['current'])['id'],
                            }),
                    ),
                    button(
                      'Seçimden vazgeç',
                      () => setState(() => previewSlot = null),
                      secondary: true,
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      if (result && r['completed'] == true && r['type'] == 'objective')
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            iconColor: accent,
            collapsedIconColor: palette.muted,
            title: Text(
              'Doğru sıralama',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            children: [
              ...(() {
                final values = rewardMap(r['values']);
                final ordered = [...placements]
                  ..sort(
                    (a, b) => (values[b['candidateId']] as num).compareTo(
                      values[a['candidateId']] as num,
                    ),
                  );
                return ordered.asMap().entries.map((entry) {
                  final p = entry.value;
                  final value = values[p['candidateId']] as num;
                  final rank =
                      ordered
                          .where(
                            (x) => (values[x['candidateId']] as num) > value,
                          )
                          .length +
                      1;
                  final tone = _medalColor(rank, dark);
                  return Column(
                    children: [
                      if (entry.key > 0)
                        Divider(
                          height: 1,
                          color: dark
                              ? Colors.white.withValues(alpha: 0.08)
                              : palette.border,
                        ),
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          rank <= 3
                              ? Icons.emoji_events_rounded
                              : Icons.circle_outlined,
                          size: rank <= 3 ? 20 : 14,
                          color: tone,
                        ),
                        title: Text(
                          '$rank. ${rewardMap(p['player'])['name']}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: Text(
                          number(value, '${r['metricId']}'),
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: rank <= 3 ? tone : accent,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                    ],
                  );
                });
              })(),
              note(
                'Eşit değerler aynı sırayı paylaşır; eşit çiftler puan hesabına katılmaz.',
              ),
            ],
          ),
        ),
    ]);
  }

  Widget outcome(Map<String, dynamic> r, {bool archive = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: resultCard(r, archive: archive),
      ),
      if (tot && !archive && data['community'] != null)
        panel([communityPanel(rewardMap(data['community']), r)]),
      if (tot)
        panel([tree(r)])
      else if (hl)
        higher(r)
      else
        ranking(r, result: true),
      if (r['completed'] == true && !hl)
        button('Sonuç kartını paylaş', () => share(r), secondary: true),
      if (tot && r['completed'] == true)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ShareResultButtons(
            text: bracketShare(r, rewardMap(data['community'])),
          ),
        ),
      if (hl)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ShareResultButtons(
            text: higherLowerShare(r, metricLabel: _metricLabelFor(r)),
          ),
        ),
      if (!tot && !hl && r['completed'] == true)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ShareResultButtons(
            text: blindRankingShare(r, metricLabel: _metricLabelFor(r)),
          ),
        ),
      if (!archive)
        button(
          'Yeni oyun',
          () => setState(() {
            configuring = true;
            selections();
          }),
        ),
    ],
  );

  String? _metricLabelFor(Map<String, dynamic> r) {
    final fromRun = '${rewardMap(r['metric'])['label'] ?? ''}'.trim();
    if (fromRun.isNotEmpty) return fromRun;
    final fromCatalog =
        '${metrics.where((m) => m['id'] == r['metricId']).firstOrNull?['label'] ?? ''}'
            .trim();
    return fromCatalog.isNotEmpty ? fromCatalog : null;
  }

  /// Verdict of a finished run; detail panels (tree, pair, list) follow it.
  HubResultCard resultCard(Map<String, dynamic> r, {required bool archive}) {
    final completed = r['completed'] == true;
    final pending =
        r['rewardPending'] == true ||
        !archive && data['pendingValidation'] == true;
    final coins = (r['earnedCoins'] as num? ?? 0).toInt();
    final candidates = rewardMap(r['candidates']);
    String? finalist;
    if (tot && completed && rows(r['history']).isNotEmpty) {
      final last = rows(r['history']).last;
      finalist = candidateLabel(
        rewardMap(
          candidates[last['winnerId'] == last['leftId']
              ? last['rightId']
              : last['leftId']],
        ),
      );
    }
    return HubResultCard(
      tone: !completed && !hl
          ? HubResultTone.neutral
          : tot
          ? HubResultTone.gold
          : hl && (r['streak'] as num? ?? 0) == 0
          ? HubResultTone.neutral
          : HubResultTone.good,
      icon: tot
          ? Icons.emoji_events_rounded
          : hl
          ? Icons.trending_up_rounded
          : Icons.format_list_numbered_rounded,
      kicker: tot
          ? completed
                ? 'Şampiyonun'
                : 'Turnuva sonlandırıldı'
          : hl
          ? 'Seri tamamlandı'
          : !completed
          ? 'Liste tamamlanmadı'
          : r['type'] == 'personal'
          ? 'Benim sıralamam'
          : 'Sıralama sonucu',
      title: tot
          ? completed
                ? candidateLabel(
                    rewardMap(candidates[r['championId']]),
                    fallback: 'Şampiyon',
                  )
                : 'Turnuva yarıda kaldı'
          : hl
          ? '${r['streak'] ?? 0} doğru'
          : completed && r['type'] == 'objective'
          ? '${r['score']} / 100'
          : completed
          ? 'Liste tamamlandı'
          : 'Sıralama yarıda kaldı',
      subtitle: finalist != null
          ? 'Final rakibi: $finalist'
          : !tot && !hl && completed && r['type'] == 'objective'
          ? '${r['exactMatches']} tam sıra · ${r['comparable']} karşılaştırılabilir çift'
          : null,
      coins: pending ? null : coins,
      xp: pending ? null : coins * 2,
      notes: [
        if (pending) 'Sonuç doğrulanıyor',
        if (r['rewardReason'] != null) '${r['rewardReason']}',
        if (r['practice'] == true) 'Ödülsüz deneme oyunu.',
        if (tot && (r['undos'] as num? ?? 0) > 0)
          '${r['undos']} kez geri alındı.',
        if (tot && r['daily'] != null) 'Günün turnuvası',
      ],
    );
  }

  /// How the community crowned this bracket: the share that chose the same
  /// champion and the three most picked champions.
  Widget communityPanel(Map<String, dynamic> c, Map<String, dynamic> r) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final candidates = rewardMap(r['candidates']);
    final champion = rewardMap(candidates[r['championId']]);
    final championText = champion.isNotEmpty
        ? candidateLabel(champion, fallback: 'senin seçimin')
        : 'senin seçimin';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('TOPLULUK', style: hubCaps(context, color: gold)),
        const SizedBox(height: 6),
        Text(
          '${c['total']} turnuvanın %${c['championShare']}\'inde şampiyon $championText.',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        for (final t in rows(c['top'])) ...[
          Builder(
            builder: (context) {
              final mine = t['id'] == r['championId'];
              final barColor = mine ? gold : p.accent;
              final fallbackSeason = rewardMap(candidates[t['id']])['seasonKey'];
              final labeled = candidateLabel({
                ...t,
                if (t['seasonKey'] == null && fallbackSeason != null)
                  'seasonKey': fallbackSeason,
              });
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    if (mine) ...[
                      Icon(Icons.emoji_events_rounded, size: 16, color: gold),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        labeled,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: mine ? FontWeight.w800 : FontWeight.w600,
                          color: mine ? p.text : p.muted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 100,
                      child: LinearProgressIndicator(
                        value: ((t['share'] as num? ?? 0) / 100).clamp(
                          0.0,
                          1.0,
                        ),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                        backgroundColor: dark
                            ? Colors.white.withValues(alpha: 0.10)
                            : p.raised,
                        color: barColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 42,
                      child: Text(
                        '%${t['share']}',
                        textAlign: TextAlign.end,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              fontWeight: mine
                                  ? FontWeight.w900
                                  : FontWeight.w700,
                              color: mine ? gold : p.muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Future<void> share(Map<String, dynamic> r) async {
    try {
      final bytes = await choiceSharePng(r);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Sonuç kartın'),
          content: SingleChildScrollView(child: Image.memory(bytes)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Kapat'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await const MethodChannel(
                    'linkball/share',
                  ).invokeMethod<void>('png', bytes);
                } catch (_) {
                  try {
                    await shareResultPng(bytes);
                  } catch (_) {
                    if (mounted) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'PNG paylaşımı bu cihazda kullanılamıyor.',
                          ),
                        ),
                      );
                    }
                  }
                }
              },
              child: const Text('Paylaş / kaydet'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => actionError = 'Kart oluşturulamadı. Tekrar dene.');
      }
    }
  }

  Widget collection() {
    final best = rewardMap(
      data['records'],
    ).values.map(rewardMap).where((r) => r['mode'] == widget.mode).toList();
    final archive = [...older, ...rows(data['archive'])];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _modeHeroCard(
          'Koleksiyon ve rekorlar',
          'Hesabına ait tamamlanan oyunlar. Her veri sürümünün rekoru ayrı tutulur.',
        ),
        ...best.map(
          (r) {
            final sz = (r['size'] as num? ?? 0).toInt();
            final sessions = (r['sessions'] as num? ?? 0).toInt();
            final metricLabel =
                '${metrics.where((m) => m['id'] == r['metricId']).firstOrNull?['label'] ?? r['metricId']}';
            final amber = hubAmber(context);
            return panel([
              Row(
                children: [
                  Expanded(
                    child: Text(
                      metricLabel,
                      style: Theme.of(
                        context,
                      ).textTheme.labelLarge?.copyWith(color: palette.muted),
                    ),
                  ),
                  if (r['training'] == true) ...[
                    const SizedBox(width: 8),
                    HubPill(
                      'Antrenman',
                      color: amber,
                      background: amber.withValues(alpha: 0.16),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${r['best']} ${hl ? 'seri' : 'puan'}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: _modeAccent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              note(sz > 0 ? '$sz oyuncu · $sessions oyun' : '$sessions oyun'),
            ], accentColor: r['training'] == true ? amber : _modeAccent);
          },
        ),
        if (rewardMap(data['legacy']).isNotEmpty)
          panel([
            heading('Eski cihaz rekorları'),
            note(
              'Önceki veri sürümüne aittir; yeni kriter rekorlarına ve ödüllere dahil edilmez.',
            ),
            ...rewardMap(data['legacy']).entries.map(
              (e) => note(
                '${e.key.contains('apps')
                    ? 'Maç'
                    : e.key.contains('value')
                    ? 'Değer'
                    : 'Gol'}: ${e.value} seri',
              ),
            ),
          ]),
        if (archive.isEmpty && best.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: ArenaNote(
              icon: Icons.collections_bookmark_outlined,
              color: palette.muted,
              text: 'Henüz tamamlanmış oyun yok.',
            ),
          ),
        ...archive.map(
          (r) => panel([
            Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                iconColor: accent,
                collapsedIconColor: palette.muted,
                title: Text(
                  tot
                      ? '${themes.where((t) => t['id'] == r['bracketId']).firstOrNull?['title'] ?? 'Turnuva'}'
                      : r['type'] == 'personal'
                      ? 'Benim Sıralamam'
                      : () {
                          final label =
                              _metricLabelFor(r) ?? 'İstatistik Sıralaması';
                          return r['score'] != null
                              ? '$label · ${r['score']}/100'
                              : label;
                        }(),
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  '${r['size']} ${tot ? 'aday' : 'oyuncu'}${r['training'] == true ? ' · Antrenman' : ''} · ${choiceDate(r['completedAt'])}',
                ),
                children: [outcome(r, archive: true)],
              ),
            ),
          ]),
        ),
        if (data['nextOffset'] != null)
          button('Daha eski sonuçlar', () => load(more: true), secondary: true),
        button(
          'Oyuna dön',
          () => setState(() => records = false),
          secondary: true,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final inMatch =
        !records && !configuring && run.isNotEmpty && run['finished'] != true;
    return StadiumBackdrop(
      variant: inMatch
          ? StadiumBackdropVariant.match
          : StadiumBackdropVariant.hub,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(title, maxLines: 3, softWrap: true),
          toolbarHeight: MediaQuery.textScalerOf(context).scale(16) > 24
              ? 144
              : 64,
          bottom: const ManagerAppBarHairline(),
          actions: [
            _vipAppBarAction(
              tooltip: 'Koleksiyon',
              icon: Icons.collections_bookmark_outlined,
              active: records,
              onPressed: busy ? null : () => setState(() => records = !records),
            ),
            _vipAppBarAction(
              tooltip: 'Yenile',
              icon: Icons.refresh_rounded,
              onPressed: busy ? null : load,
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: GameContent(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (busy) const LinearProgressIndicator(minHeight: 2),
              if (data.isEmpty)
                _modeHeroCard(
                  title,
                  tot
                      ? 'Favorilerini seç ve şampiyonunu belirle.'
                      : hl
                      ? 'İstatistikleri karşılaştır ve serini büyüt.'
                      : 'Oyuncuları gör, boş sıralara yerleştir.',
                ),
              if (fatalError != null)
                GameErrorPanel(
                  message: fatalError!,
                  onRetry: busy ? null : load,
                ),
              if (actionError != null)
                Padding(
                  key: const ValueKey('choice-action-error'),
                  padding: const EdgeInsets.only(bottom: 14),
                  child: MatchdayVipPanel(
                    accentColor: palette.error,
                    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: palette.error,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            actionError!,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Uyarıyı kapat',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() => actionError = null),
                        ),
                      ],
                    ),
                  ),
                ),
              if (data['notice'] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: ArenaNote(
                    icon: Icons.info_outline_rounded,
                    color: hubAmber(context),
                    text: '${data['notice']}',
                  ),
                ),
              if (data.isNotEmpty)
                if (records)
                  collection()
                else if (configuring || run.isEmpty)
                  setup()
                else if (run['finished'] == true)
                  outcome(run)
                else if (run['phase'] == 'prepared')
                  panel([
                    heading('Oyunun hazır'),
                    note(
                      'Başlatınca ${run['practice'] == true ? 0 : data['energyCost'] ?? 0} enerji kullanılır. Devam etmek ücretsizdir.',
                    ),
                    button(
                      'Başlat',
                      data['offline'] == true ? null : () => action('confirm'),
                    ),
                    button(
                      'Vazgeç',
                      data['offline'] == true ? null : () => action('cancel'),
                      secondary: true,
                    ),
                  ], accentColor: _modeAccent)
                else ...[
                  if (tot)
                    tournament()
                  else if (hl)
                    higher(run)
                  else
                    ranking(run),
                  note(
                    'Ekrandan çıkınca oyunun saklanır. Daha sonra aynı yerden devam edebilirsin.',
                  ),
                  button(
                    'Oyunu sonlandır',
                    !tot && data['offline'] == true ? null : finish,
                    secondary: true,
                  ),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

String candidateLabel(Map<String, dynamic> c, {String fallback = 'Aday'}) {
  final name = '${c['name'] ?? fallback}'.trim();
  final season = '${c['seasonKey'] ?? ''}'.trim();
  return season.isNotEmpty ? '$name ($season)' : name;
}

bool _isChoiceAssisted(Map<String, dynamic> r) =>
    rewardMap(r['support'])['assisted'] == true ||
    rewardMap(r['hintMenu'])['assisted'] == true ||
    r['assisted'] == true;

String choiceDate(dynamic value) => value is num
    ? DateTime.fromMillisecondsSinceEpoch(
        value.toInt(),
      ).toLocal().toString().substring(0, 16)
    : '';
Future<Uint8List> choiceSharePng(Map<String, dynamic> run) async {
  final tot = run['mode'] == 'this_or_that';
  final placements = (run['placements'] as List? ?? []).map(rewardMap).toList()
    ..sort((a, b) => (a['slot'] as num).compareTo(b['slot'] as num));
  final lines = <String>[
    'LINKBALL',
    tot
        ? 'O mu Bu mu? · Şampiyonum'
        : run['type'] == 'personal'
        ? 'Benim Sıralamam'
        : 'Blind Ranking',
    choiceDate(run['completedAt']),
    if (run['training'] == true)
      'Antrenman${_isChoiceAssisted(run) ? ' · Yardımlı' : ''}',
    if (tot)
      candidateLabel(
        rewardMap(rewardMap(run['candidates'])[run['championId']]),
        fallback: 'Şampiyon',
      )
    else
      ...placements.map(
        (p) =>
            '${(p['slot'] as num).toInt() + 1}. ${rewardMap(p['player'])['name']}',
      ),
    if (!tot && run['type'] == 'objective') '${run['score']} / 100 puan',
  ];
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final painters = lines
      .asMap()
      .entries
      .map(
        (e) => TextPainter(
          text: TextSpan(
            text: e.value,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: e.key == 0
                  ? 24
                  : e.key == 1
                  ? 34
                  : 26,
              fontWeight: e.key < 2 ? FontWeight.w700 : FontWeight.w400,
              color: e.key == 0 ? const Color(0xffC8FF3D) : Colors.white,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 624),
      )
      .toList();
  final height = (96 + painters.fold<double>(0, (n, p) => n + p.height + 24))
      .ceil();
  canvas.drawRect(
    Rect.fromLTWH(0, 0, 720, height.toDouble()),
    Paint()..color = const Color(0xff0B1210),
  );
  double y = 48;
  for (final p in painters) {
    p.paint(canvas, Offset(48, y));
    y += p.height + 24;
    p.dispose();
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(720, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

/// Text share for a finished bracket, available on every platform.
String bracketShare(Map<String, dynamic> run, Map<String, dynamic> community) {
  final champion = rewardMap(rewardMap(run['candidates'])[run['championId']]);
  final day = '${run['daily'] ?? ''}'.split('-').reversed.join('.');
  return [
    'Linkball · O mu Bu mu? · ${run['size']}\'lik turnuva',
    if (run['daily'] != null) 'Günün turnuvası · $day',
    '🏆 ${candidateLabel(champion, fallback: 'Şampiyon')}',
    if (community['total'] != null)
      'Oyuncuların %${community['championShare']}\'i de aynı şampiyonu seçti',
  ].join('\n');
}

/// Text share for a finished Higher or Lower run.
String higherLowerShare(Map<String, dynamic> run, {String? metricLabel}) => [
  'Linkball · Higher or Lower',
  if (metricLabel != null && metricLabel.isNotEmpty) metricLabel,
  '${run['streak'] ?? 0} doğru seri',
  if (run['training'] == true)
    'Antrenman${_isChoiceAssisted(run) ? ' · Yardımlı' : ''}',
].join('\n');

/// Text share for a finished Blind Ranking list.
String blindRankingShare(Map<String, dynamic> run, {String? metricLabel}) => [
  'Linkball · ${run['type'] == 'personal' ? 'Benim Sıralamam' : 'Blind Ranking'} · ${run['size']} oyuncu',
  if (metricLabel != null && metricLabel.isNotEmpty) metricLabel,
  if (run['type'] == 'objective')
    '${run['score'] ?? 0} / 100 puan · ${run['exactMatches'] ?? 0} tam sıra',
  if (run['training'] == true)
    'Antrenman${_isChoiceAssisted(run) ? ' · Yardımlı' : ''}',
].join('\n');
