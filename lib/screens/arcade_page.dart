import '../widgets/paid_hint_button.dart';
import '../widgets/hint_panel.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../app/app_feedback.dart';
import '../app/game_audio.dart';
import '../models/rewarded_ad_models.dart';
import '../services/warm_up.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart';
import '../services/arcade_service.dart';
import '../widgets/manager_ui.dart';
import '../widgets/share_result.dart';
import '../widgets/game_ui.dart';
import '../widgets/hub_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../services/game_error.dart';
import '../theme/ortak_saha_theme.dart';

int _n(Object? value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;
List<Map<String, dynamic>> _rows(Object? value) =>
    (value as List? ?? []).map(rewardMap).toList();
String _difficulty(String s) =>
    {
      'easy': 'Kolay',
      'normal': 'Normal',
      'hard': 'Zor',
      'legend': 'Efsane',
    }[s] ??
    s;

class ArcadePage extends StatefulWidget {
  const ArcadePage({
    super.key,
    required this.mode,
    this.service,
    this.recordsInitially = false,
    this.initialStyle,
  });
  final String mode;
  final ArcadeService? service;
  final bool recordsInitially;
  final String? initialStyle;
  @override
  State<ArcadePage> createState() => _ArcadePageState();
}

class _ArcadePageState extends State<ArcadePage> with WidgetsBindingObserver {
  PitchColors get palette => PitchColors.of(context);
  Color get accent => palette.accent;
  late final ArcadeService service = widget.service ?? ArcadeService();
  Map<String, dynamic> data = {};
  Map<String, dynamic> get run => rewardMap(data['session']);
  final answer = TextEditingController();
  final elapsed = Stopwatch();
  Timer? ticker;
  Timer? debounce;
  ScrollController? pyramidScroll;
  List<Map<String, dynamic>> suggestions = [];
  String difficulty = 'normal', style = 'speed', pairType = 'clubClub';
  String? slotId, fatalError, actionError;
  bool busy = true, showRecords = false, background = false;

  /// A local Burst clock save is in flight. It never sets [busy]: the save takes
  /// milliseconds on the phone, and flagging the page busy every second flashed
  /// the loading bar and locked the answer field mid-typing.
  bool checkpointing = false;
  Future<void>? _checkpointRun;
  int searchEpoch = 0;
  bool get offline =>
      data['offline'] == true && data['offlinePlayable'] != true;
  bool get local => data['offline'] == true && data['offlinePlayable'] == true;
  bool get active =>
      run.isNotEmpty && run['phase'] == 'active' && run['finished'] != true;
  String get title => {
    'burst': 'Burst',
    'pyramid': 'Bağlantı Piramidi',
    'matching': 'Kart Eşleştirme',
  }[widget.mode]!;
  bool get running =>
      active &&
      run['paused'] != true &&
      !offline &&
      !background &&
      fatalError == null;
  int get delta => running ? elapsed.elapsedMilliseconds : 0;
  @override
  void initState() {
    super.initState();
    showRecords = widget.recordsInitially;
    if (widget.initialStyle == 'speed' || widget.initialStyle == 'survival') {
      style = widget.initialStyle!;
    }
    WidgetsBinding.instance.addObserver(this);
    unawaited(load());
    // Starting and playing use other functions than this screen's status call.
    if (widget.service == null) WarmUp.functions(['prepareArcade', 'actArcade']);
    ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || !active) return;
      setState(() {});
      if (busy ||
          fatalError != null ||
          offline ||
          background ||
          run['paused'] == true) {
        return;
      }
      // Both Burst styles have a round clock; Speed also has a total clock.
      final speedExpired =
          widget.mode == 'burst' &&
          (delta >= _n(run['roundRemainingMs']) ||
              run['style'] == 'speed' && delta >= _n(run['totalRemainingMs']));
      final lockExpired =
          widget.mode == 'matching' &&
          _n(run['lockUntil']) > 0 &&
          _n(run['serverNow']) + elapsed.elapsedMilliseconds >=
              _n(run['lockUntil']);
      if (speedExpired || lockExpired) {
        unawaited(act('tick'));
      } else if (widget.mode == 'burst' &&
          rewardMap(data['burstKit']).isNotEmpty &&
          elapsed.elapsedMilliseconds >= 1000) {
        unawaited(checkpoint());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    debounce?.cancel();
    answer.dispose();
    pyramidScroll?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    background = state != AppLifecycleState.resumed;
    if (fatalError == null && background && active && run['paused'] != true && !busy) {
      unawaited(act('pause'));
    }
    if (!background && !busy) unawaited(load());
  }

  void accept(Map<String, dynamic> value) {
    data = {...data, ...value, 'offline': value['offline'] == true};
    elapsed
      ..reset()
      ..start();
    if (slotId != null && rewardMap(run['filled']).containsKey(slotId)) {
      slotId = null;
    }
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        busy = true;
        fatalError = null;
        actionError = null;
      });
    }
    try {
      final value = await service.load(widget.mode);
      if (mounted) setState(() => accept(value));
    } catch (e) {
      if (mounted) setState(() => fatalError = gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted &&
        fatalError == null &&
        showRecords &&
        active &&
        run['paused'] != true &&
        !offline) {
      unawaited(act('pause'));
    }
  }

  Future<void> act(
    String action, [
    Map<String, dynamic> more = const {},
  ]) async {
    if (busy || offline || fatalError != null) return;
    setState(() {
      busy = true;
      actionError = null;
    });
    // Both write the same local Burst journal: let a running clock save finish first.
    final pending = _checkpointRun;
    if (pending != null) await pending;
    final beforeQuestion = rewardMap(run['question'])['id'];
    int matched() => _rows(
      rewardMap(run['board'])['cards'],
    ).where((c) => c['matched'] == true).length;
    final matchedBefore = matched();
    try {
      final value = await service.mutate({
        'mode': widget.mode,
        'sessionId': run['id'],
        'revision': run['revision'],
        'action': action,
        'questionId': beforeQuestion,
        if (widget.mode == 'burst')
          'elapsedMs': run['paused'] == true ? 0 : elapsed.elapsedMilliseconds,
        ...more,
      });
      if (!mounted) return;
      final before = run;
      setState(() {
        accept(value);
        if (action == 'answer') AppFeedback.answerFrom(before, run);
        // Matching: the flip is confirmed by the server; a new pair is a combo.
        if (action == 'flip') {
          AppFeedback.sfx(
            matched() > matchedBefore ? Sfx.perfectCombo : Sfx.cardFlip,
          );
        }
        if (action == 'answer' ||
            beforeQuestion != rewardMap(run['question'])['id']) {
          answer.clear();
          suggestions = [];
          searchEpoch++;
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          if (action == 'tick') {
            fatalError = gameErrorMessage(e);
          } else {
            actionError = gameErrorMessage(e);
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (fatalError == null &&
        actionError == null &&
        background &&
        active &&
        run['paused'] != true &&
        !offline &&
        action != 'pause') {
      unawaited(act('pause'));
    }
  }

  Future<void> checkpoint() {
    if (busy || checkpointing || !running) return Future.value();
    return _checkpointRun = _checkpoint().whenComplete(() => _checkpointRun = null);
  }

  Future<void> _checkpoint() async {
    checkpointing = true;
    try {
      final value = await service.checkpoint({
        'mode': 'burst',
        'sessionId': run['id'],
        'revision': run['revision'],
        'action': 'tick',
        'questionId': rewardMap(run['question'])['id'],
        'elapsedMs': elapsed.elapsedMilliseconds,
      });
      // An answer or pass that started meanwhile has the newer state; keep it.
      if (mounted && !busy) setState(() => accept(value));
    } catch (e) {
      if (mounted) setState(() => fatalError = gameErrorMessage(e));
    } finally {
      checkpointing = false;
    }
    if (fatalError == null &&
        actionError == null &&
        background &&
        active &&
        run['paused'] != true) {
      unawaited(act('pause'));
    }
  }

  Future<void> prepare({bool daily = false}) async {
    if (busy || fatalError != null) return;
    if (data['offline'] == true) {
      setState(() => actionError = 'Yeni oyun hazırlamak için bağlantı gerekli.');
      return;
    }
    setState(() {
      busy = true;
      actionError = null;
    });
    try {
      final value = await service.mutate({
        'mode': widget.mode,
        'version': data['version'],
        'difficulty': difficulty,
        'style': style,
        'pairType': pairType,
        if (daily) 'daily': true,
      }, prepare: true);
      if (mounted) {
        setState(() {
          accept(value);
          showRecords = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => actionError = gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void search(String text) {
    debounce?.cancel();
    final epoch = ++searchEpoch;
    if (text.trim().length < 2) {
      setState(() => suggestions = []);
      return;
    }
    debounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final found = await service.search(widget.mode, '${run['id']}', text);
        if (mounted && epoch == searchEpoch) {
          setState(() => suggestions = found);
        }
      } catch (_) {
        if (mounted && epoch == searchEpoch) setState(() => suggestions = []);
      }
    });
  }

  Future<void> finish() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bu oyunu bitir?'),
        content: const Text(
          'Kayıt sonuçlandırılır. Yeni oyun açıldığında enerji kuralı yeniden uygulanır.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Devam et'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Bitir'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await act(run['phase'] == 'prepared' ? 'cancel' : 'finish');
    }
  }

  Future<void> adHint({String? boostId, String? itemId}) async {
    if (widget.mode == 'burst' && active && run['paused'] != true) {
      await act('pause');
      if (!mounted ||
          fatalError != null ||
          actionError != null ||
          run['paused'] != true) {
        return;
      }
    }
    setState(() {
      busy = true;
      actionError = null;
    });
    try {
      await service.watch('${run['id']}', boostId: boostId, itemId: itemId);
    } catch (e) {
      if (mounted) setState(() => actionError = gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted) await load();
  }

  String get _modeAsset => switch (widget.mode) {
    'burst' => kArenaJeModeBurstAsset,
    'pyramid' => kArenaJeModePyramidAsset,
    _ => arenaJeModeAsset('matching'),
  };

  IconData get _modeIcon => switch (widget.mode) {
    'burst' => Icons.bolt_rounded,
    'pyramid' => Icons.account_tree_rounded,
    _ => Icons.grid_view_rounded,
  };

  Color get _modeAccent {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (widget.mode) {
      'burst' => dark ? Arena.lime : palette.accent,
      'pyramid' => dark ? PitchColors.goldBright : hubAmber(context),
      _ => accent,
    };
  }

  Widget _modeHeroCard(String heading, String body) {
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
                    heading,
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (body.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      body,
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

  Widget _vipExpansionTile({
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: MatchdayVipPanel(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          iconColor: accent,
          collapsedIconColor: palette.muted,
          title: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          subtitle: subtitle == null
              ? null
              : Text(
                  subtitle,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.muted),
                ),
          children: children,
        ),
      ),
    ),
  );

  ButtonStyle _vipOutlinedStyle({Color? borderTone}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = borderTone ?? accent;
    return OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: dark
          ? PitchColors.vipGlass.withValues(alpha: 0.84)
          : palette.surface.withValues(alpha: 0.94),
      foregroundColor: palette.text,
      side: BorderSide(
        color: tone.withValues(alpha: dark ? 0.48 : 0.36),
        width: 1.2,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !active || fatalError != null || offline,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (busy) return;
        final nav = Navigator.of(context);
        if (run['paused'] != true) await act('pause');
        if (mounted && run['paused'] == true) nav.pop();
      },
      child: StadiumBackdrop(
        variant: active && !showRecords
            ? StadiumBackdropVariant.match
            : StadiumBackdropVariant.hub,
        showPitchLines: false,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: GameContent(
            child: Column(
              children: [
                ArenaHeader(
                  title: showRecords ? '$title Rekor Merkezi' : title,
                  subtitle: subtitle,
                  tag: tag,
                  canPop: !active || fatalError != null || offline,
                  actions: [
                    ArenaIconButton(
                      tooltip: 'Rekor Merkezi',
                      icon: Icons.emoji_events_outlined,
                      onPressed: busy
                          ? null
                          : () async {
                              if (active && run['paused'] != true && !offline) {
                                await act('pause');
                              }
                              if (mounted) {
                                setState(() => showRecords = !showRecords);
                              }
                            },
                    ),
                    ArenaIconButton(
                      tooltip: 'Yenile',
                      icon: Icons.refresh_rounded,
                      onPressed: busy ? null : load,
                    ),
                  ],
                ),
                if (busy) const LinearProgressIndicator(minHeight: 2),

                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      if (data.isEmpty)
                        _modeHeroCard(
                          title,
                          widget.mode == 'burst'
                              ? 'Ortak bağları bul, serini büyüt.'
                              : widget.mode == 'pyramid'
                              ? 'Oyuncularla bağlantıları tamamla ve zirveye ulaş.'
                              : 'Oyuncuları kulüpleriyle eşleştir.',
                        ),
                      if (fatalError != null)
                        GameErrorPanel(
                          message: fatalError!,
                          onRetry: busy ? null : load,
                        ),
                      if (actionError != null)
                        Padding(
                          key: const ValueKey('arcade-action-error'),
                          padding: const EdgeInsets.only(bottom: 12),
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
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                  onPressed: () =>
                                      setState(() => actionError = null),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (data['notice'] != null)
                        panel(
                          'Oyun durumu',
                          '${data['notice']}',
                          accentColor: hubAmber(context),
                        ),
                      if (showRecords && data.isNotEmpty)
                        ...records()
                      else if (data.isNotEmpty) ...[
                        if (run.isEmpty || run['finished'] == true) ...[
                          if (run['finished'] == true) ...result(),
                          ...setup(),
                        ] else ...[
                          if (run['phase'] == 'prepared') ...[
                            panel(
                              'Tahtan hazır',
                              'Veriler ve çözüm kontrol edildi. Başlatınca ${data['energyCost'] ?? 0} enerji kullanılır.',
                              accentColor: _modeAccent,
                            ),
                            button('Başlat', () => act('confirm')),
                            TextButton(
                              onPressed: busy ? null : finish,
                              child: const Text('Hazırlığı iptal et'),
                            ),
                          ] else if (run['paused'] == true) ...[
                            panel(
                              'Oyun duraklatıldı',
                              'Kaldığın yer ve kalan hakların hesabında saklı. 24 saat içinde ücretsiz devam edebilirsin.',
                              accentColor: hubAmber(context),
                            ),
                            button('Devam et', () => act('resume')),
                          ] else ...[
                            if (widget.mode == 'burst') ...burst(),
                            if (widget.mode == 'pyramid') ...pyramid(),
                            if (widget.mode == 'matching') ...matching(),
                          ],
                          if (run['phase'] == 'active')
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 12,
                              children: [
                                TextButton(
                                  onPressed: busy || offline
                                      ? null
                                      : () => act(
                                          run['paused'] == true
                                              ? 'resume'
                                              : 'pause',
                                        ),
                                  child: Text(
                                    run['paused'] == true
                                        ? 'Devam et'
                                        : 'Duraklat',
                                  ),
                                ),
                                TextButton(
                                  onPressed: busy || offline ? null : finish,
                                  child: const Text('Oyunu bitir'),
                                ),
                              ],
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget panel(
    String heading,
    String body, {
    Widget? child,
    Color? accentColor,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: MatchdayVipPanel(
      accentColor: accentColor,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            heading,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              body,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: palette.muted),
            ),
          ],
          ?child,
        ],
      ),
    ),
  );
  Widget button(String text, VoidCallback onPressed) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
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
          onPressed: busy || offline ? null : onPressed,
          child: Text(text, textAlign: TextAlign.center),
        ),
      ),
    );
  }
  Widget choices(
    String label,
    String current,
    Map<String, String> options,
    ValueChanged<String> change,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: HubSegmented<String>(
      label: label,
      options: options,
      value: current,
      onChanged: busy
          ? null
          : (v) => setState(() {
              actionError = null;
              change(v);
            }),
    ),
  );
  List<Widget> setup() => [
    if (widget.mode == 'burst') ...[
      _modeHeroCard(
        'Üç isim. Bir ortak bağ.',
        'Her turda 3 farklı futbolcu bul. Doğru cevap 100 puan; seriyle en fazla ×2. Tur bonusu +50.',
      ),
      choices('Oyun tarzı', style, {
        'speed': 'Hız Atağı',
        'survival': 'Dayanıklılık',
      }, (v) => style = v),
      choices('Eşleşme', pairType, {
        'clubClub': 'Kulüp × Kulüp',
        'clubCountry': 'Kulüp × Ülke',
      }, (v) => pairType = v),
      HubSpecNote(
        style == 'speed'
            ? 'Toplam 120 sn · Tur 30 sn · Yanlış −3 sn\n2 pas: her biri −5 sn · İpucu yok\nKolay çiftlerle başlar, turlar ilerledikçe zorlaşır'
            : '5 can · 12 tamamlanan tur · 2 pas · Tur 75 sn (dolarsa −1 can)\nİpucu önce milliyeti, ikincisi baş harfleri söyler\nDuraklatınca çift gizlenir\nReklam ipuçları diğer solo modlarla ortak 4/gün sınırına tabidir.',
      ),
    ] else ...[
      _modeHeroCard(
        widget.mode == 'pyramid'
            ? 'Bağları kur, zirveye ulaş.'
            : 'Hatırla. Eşleştir. Tamamla.',
        widget.mode == 'pyramid'
            ? 'Her boş hücre iki alt desteğe bağlanmalı. Zirvenin altındaki iki hücre zirveye de bağlanır. Tek bir gizli cevap yok; kalan çözümü koruyan adaylar kabul edilir.'
            : 'Tüm kartlar kapalı başlar. Bir oyuncuyu oynadığı kulüple eşleştir. Yanlış çift 1 saniye açık kalır. En az hamleyle tamamla; süre yalnızca eşitlik bozucudur.',
      ),
      choices('Zorluk', difficulty, {
        'easy': 'Kolay',
        'normal': 'Normal',
        'hard': 'Zor',
      }, (v) => difficulty = v),
      HubSpecNote(
        widget.mode == 'pyramid'
            ? '${difficulty == 'easy' ? '10 hücre · 5 boş' : '15 hücre · 9 boş'} · 5 can\n${difficulty == 'hard' ? 1 : 2} ipucu: ilki türü, aynı hücreye ikincisi bağı söyler · Süre sınırı yok\n${difficulty == 'hard' ? 'Zor tahtalarda her hücreye uyan aday daha az. ' : ''}Bağlı ama zirveye ulaşmayan aday can götürmez; başka bir bağlantı dene.\nZafer bonusu: kalan can × 100, ipucusuz +200, her geri alma −50'
            : '8 çift · 16 kart · Geri sayım yok\n${{'easy': 'Yıldız oyuncular ve en çok bilindikleri büyük kulüpler.', 'normal': 'Bilinen oyuncular ve kulüpler.', 'hard': 'Daha az hatırlanan dönemler ve kulüpler.'}[difficulty]}\n3 yıldız: en fazla 14 hamle · 2 yıldız: en fazla 20\nİpuçları (yanlış eşleşme / doğru çift) çantandan, Joker veya Coin ile açılır; bu modda reklam ipucu yoktur.\nDuraklatılan oyun süre rekoru sayılmaz.',
      ),
    ],
    const SizedBox(height: 12),
    _vipExpansionTile(
      title: 'Başarılar ve günlük görev',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Text(
            widget.mode == 'burst'
                ? style == 'speed'
                      ? '2 / 3 / 5 tur: her derece 2 Coin + 4 XP. 7 turu en fazla 1 yanlışla ve passız bitir: Ustalık 3 Coin + 6 XP. Günde bir kez 2 tur: 2 Coin + 4 XP.'
                      : '3 / 6 / 9 tur: her derece 2 Coin + 4 XP. 12 turu ipucu ve pas olmadan, en az 3 canla bitir: Ustalık 3 Coin + 6 XP. Günde bir kez 3 tur: 2 Coin + 4 XP.'
                : widget.mode == 'pyramid'
                ? 'Kolay 2, Normal 2, Zor 3 Coin. Zor tahtayı yanlış, ipucu ve geri alma olmadan bitir: Ustalık 3 Coin. XP, Coin’in iki katıdır. Normal veya Zor zafer: Matching ile ortak günde bir kez 2 Coin + 4 XP.'
                : 'Kolay 1, Normal 2, Zor 2 Coin. Zor tahtayı en fazla 12 hamlede bitir: Ustalık 3 Coin. XP, Coin’in iki katıdır. Normal veya Zor zafer: Pyramid ile ortak günde bir kez 2 Coin + 4 XP.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Text(
            'Başarı ödülleri hesap başına bir kez verilir. Günlük görevler ortak görev sınırına tabidir.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.muted),
          ),
        ),
      ],
    ),
    Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        data['linked'] == true
            ? 'Yeni oyun: ${data['energyCost'] ?? 0} enerji · Kayıtlı oyuna devam: ücretsiz'
            : 'Konuk alıştırması · Enerji ve Coin ödülü yok',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: palette.muted),
      ),
    ),
    if (rewardMap(data['availability'])['enabled'] == true) ...[
      button('Oyunu hazırla', prepare),
      if (widget.mode != 'burst') ...[
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: _vipOutlinedStyle(borderTone: _modeAccent),
            onPressed: busy ? null : () => prepare(daily: true),
            icon: Icon(Icons.today_outlined, color: _modeAccent),
            label: Text(
              widget.mode == 'pyramid' ? 'Günün piramidi' : 'Günün kartları',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.mode == 'pyramid'
              ? 'Herkes bugün aynı normal tahtayı çözer. Henüz oynamadığın tahtalar önce gelir.'
              : 'Herkes bugün aynı normal kart dizilimini çözer. Sonucu paylaşabilirsin.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.muted),
        ),
      ],
    ] else
      panel(
        'Güncelleme hazırlanıyor',
        'Bu mod henüz açılmadı. Rekorların korunuyor.',
      ),
  ];
  List<Widget> message() {
    final msg = '${run['message'] ?? ''}';
    final lower = msg.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
    final isNoLifeInfo =
        lower.contains('can kaybı yok') ||
        lower.contains('ceza yok') ||
        lower.contains('zaten buldun');
    final isNegative =
        !isNoLifeInfo &&
        (lower.contains('doğru değil') ||
            lower.contains('−3 saniye') ||
            lower.contains('-3 saniye') ||
            lower.contains('−1 can') ||
            lower.contains('-1 can') ||
            lower.contains('uymuyor') ||
            lower.contains('yanlış') ||
            lower.contains('hatalı') ||
            lower.contains('bulunamadı') ||
            lower.contains('olmadı') ||
            lower.contains('geçersiz') ||
            lower.contains('süre doldu') ||
            lower.contains('süresi doldu') ||
            lower.contains('canların bitti'));
    final isPositive =
        !isNegative &&
        !isNoLifeInfo &&
        (lower.contains('tur bonusu') ||
            lower.contains('3/3') ||
            lower.contains('ortak kulüp') ||
            lower.contains('a takım kariyeri') ||
            lower.contains('doğrulanmış milliyet') ||
            lower.contains('doğru') ||
            lower.contains('bulundu') ||
            lower.contains('tamam') ||
            lower.contains('harika') ||
            lower.contains('eşleş'));
    final noteColor = isNoLifeInfo
        ? hubAmber(context)
        : isNegative
        ? palette.error
        : isPositive
        ? palette.success
        : accent;
    final noteIcon = isNoLifeInfo
        ? Icons.info_outline_rounded
        : isNegative
        ? Icons.error_outline_rounded
        : isPositive
        ? Icons.check_circle_outline_rounded
        : Icons.info_outline_rounded;
    return [
      if (msg.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: ArenaNote(icon: noteIcon, color: noteColor, text: msg),
        ),
      if (HintMenu.fromSession(run) == null && '${run['hint'] ?? ''}'.isNotEmpty)
        panel(
          'İpucu',
          '${run['hint']}',
          accentColor: Theme.of(context).brightness == Brightness.dark
              ? PitchColors.goldBright
              : hubAmber(context),
        ),
    ];
  }

  String _searchSubtitle(Map<String, dynamic> item) {
    final type = '${item['type'] ?? ''}';
    if (type == 'club') return 'Kulüp';
    if (type == 'country') return 'Ülke';
    final country = '${item['country'] ?? ''}'.trim();
    final extra = '${item['club'] ?? item['disambiguator'] ?? item['era'] ?? ''}'
        .trim();
    if (country.isNotEmpty && extra.isNotEmpty) return '$country · $extra';
    if (extra.isNotEmpty) return extra;
    if (country.isNotEmpty) return country;
    return 'Oyuncu';
  }

  Widget input() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: answer,
          maxLength: 120,
          enabled: !busy && !offline,
          onChanged: (value) {
            setState(() => actionError = null);
            search(value);
          },
          decoration: InputDecoration(
            labelText: 'Ad yaz veya öneriden seç',
            hintText: 'En az 2 harf',
            prefixIcon: Icon(Icons.search_rounded, color: accent),
            suffixIcon: answer.text.isNotEmpty
                ? IconButton(
                    tooltip: 'Temizle',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: busy || offline
                        ? null
                        : () {
                            debounce?.cancel();
                            searchEpoch++;
                            setState(() {
                              answer.clear();
                              suggestions = [];
                            });
                          },
                  )
                : null,
            filled: true,
            fillColor: dark ? palette.glass : palette.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: accent.withValues(alpha: dark ? 0.36 : 0.28),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: accent, width: 1.6),
            ),
          ),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => submit(),
        ),
        for (final item in suggestions)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: dark
                  ? PitchColors.vipGlass.withValues(alpha: 0.90)
                  : palette.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: dark
                      ? accent.withValues(alpha: 0.24)
                      : palette.border,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                dense: true,
                minVerticalPadding: 10,
                leading: item['type'] == 'club' || item['type'] == 'country'
                    ? CriterionMark(
                        ArenaCriterion({
                          'label': '${item['name']}',
                          'type': '${item['type']}',
                        }),
                        size: 28,
                      )
                    : ArenaPlayerAvatar(
                        id: '${item['playerId'] ?? ''}'.trim().isNotEmpty
                            ? item['playerId']
                            : item['id'],
                        name: '${item['name']}',
                        size: 32,
                      ),
                title: Text(
                  '${item['name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(_searchSubtitle(item)),
                trailing: Icon(
                  Icons.north_west_rounded,
                  size: 18,
                  color: palette.muted,
                ),
                onTap: busy ? null : () => submit(entityId: '${item['id']}'),
              ),
            ),
          ),
        const SizedBox(height: 4),
        ArenaPrimaryButton(
          label: 'Cevabı kontrol et',
          icon: Icons.bolt_rounded,
          onPressed: busy || offline ? null : submit,
        ),
        const SizedBox(height: 12),
      ],
    );
  }
  void submit({String? entityId}) {
    if (widget.mode == 'pyramid' && slotId == null) {
      setState(
        () => actionError = 'Önce iki alt desteği dolu bir boş hücre seç.',
      );
      return;
    }
    unawaited(
      act('answer', {
        'query': answer.text,
        'entityId': ?entityId,
        'slotId': ?slotId,
      }),
    );
  }

  String get subtitle => switch (widget.mode) {
    'burst' => run['style'] == 'survival'
        ? 'Dayanıklılık · ortak oyuncu serisi'
        : 'Hız atağı · ortak oyuncu serisi',
    'pyramid' => 'Zincir tırmanışı · zirveye bağla',
    _ => 'Hafıza · oyuncuyu kulübüyle eşleştir',
  };
  String? get tag {
    if (run.isEmpty || run['finished'] == true) return null;
    final raw = widget.mode == 'burst'
        ? '${rewardMap(run['question'])['difficulty'] ?? ''}'
        : '${run['difficulty'] ?? ''}';
    if (raw.isEmpty) return null;
    return upperTr(_difficulty(raw));
  }

  Widget _stat(String label, Widget value) => Expanded(
    child: Column(
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: palette.muted,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        DefaultTextStyle.merge(
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          child: value,
        ),
      ],
    ),
  );

  List<Widget> burst() {
    final speed = run['style'] == 'speed';
    final q = rewardMap(run['question']);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final found = _rows(run['found']);
    final country = '${run['pairType'] ?? q['id'] ?? ''}'.toLowerCase().contains('country');
    int seconds(String key) =>
        (math.max(0, _n(run[key]) - delta) / 1000).ceil();
    Widget side(String name, String type, Color rim) => Expanded(
      child: Column(
        children: [
          Container(
            width: 66,
            height: 66,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: dark
                  ? PitchColors.vipGlass.withValues(alpha: 0.90)
                  : palette.raised,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: rim.withValues(alpha: dark ? 0.50 : 0.34),
                width: 1.3,
              ),
              boxShadow: dark
                  ? [
                      BoxShadow(
                        color: rim.withValues(alpha: 0.16),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: CriterionMark(
              ArenaCriterion({'label': name, 'type': type}),
              size: 44,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
    Widget slot(Widget leading, String title, String body, Color color, {bool done = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: dark
              ? (done
                    ? Color.alphaBlend(
                        color.withValues(alpha: 0.14),
                        PitchColors.vipGlass.withValues(alpha: 0.90),
                      )
                    : PitchColors.vipGlass.withValues(alpha: 0.86))
              : (done ? color.withValues(alpha: .08) : palette.surface),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: done
                ? color.withValues(alpha: dark ? 0.65 : 0.55)
                : (dark ? Colors.white.withValues(alpha: 0.12) : palette.border),
            width: done ? 1.4 : 1.0,
          ),
          boxShadow: done && dark
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.16),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(body, style: text.bodySmall?.copyWith(color: palette.muted)),
                ],
              ),
            ),
            if (done) Icon(Icons.verified_rounded, color: color),
          ],
        ),
      ),
    );
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ArenaPill(
            filled: true,
            color: Arena.lime,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.local_fire_department_rounded, size: 16, color: Arena.lime),
                const SizedBox(width: 4),
                Text('SERİ ${run['streak']}'),
              ],
            ),
          ),
          ArenaPill(child: Text('${run['score']} PUAN')),
          ArenaPill(child: Text('${run['rounds']} tur')),
          if (!speed) ArenaPill(dot: hubAmber(context), child: Text('♥ ${run['lives']}')),
        ],
      ),
      const SizedBox(height: 12),
      ArenaCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  speed
                      ? 'Toplam ${seconds('totalRemainingMs')} sn'
                      : 'Hedef 12 tur',
                  style: text.labelLarge?.copyWith(
                    color: palette.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  'Tur ${seconds('roundRemainingMs')} sn',
                  style: text.labelLarge?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Round clock: turns amber in the last third.
            Builder(
              builder: (context) {
                final left = math.max(0, _n(run['roundRemainingMs']) - delta);
                final total = math.max(1, _n(run['roundMs'] ?? 30000));
                final part = (left / total).clamp(0.0, 1.0);
                return Semantics(
                  label: 'Tur süresi ${(left / 1000).ceil()} saniye',
                  excludeSemantics: true,
                  child: LinearProgressIndicator(
                    value: part,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    backgroundColor: palette.border,
                    color: part < 1 / 3 ? hubAmber(context) : Arena.lime,
                  ),
                );
              },
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      ArenaCard(
        glow: accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'ORTAK OYUNCU',
                    style: text.labelLarge?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                ArenaPill(
                  filled: true,
                  color: Arena.lime,
                  child: Text('${found.length}/3 bulundu'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Semantics(
              label: '${q['left']} × ${q['right']}',
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  side(
                    '${q['left'] ?? ''}',
                    'club',
                    dark ? PitchColors.goldBright : hubAmber(context),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: dark
                                ? PitchColors.vipGlass.withValues(alpha: 0.90)
                                : palette.surface,
                            border: Border.all(
                              color: accent.withValues(alpha: .65),
                              width: 1.4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: accent.withValues(alpha: dark ? 0.34 : 0.16),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          child: Icon(Icons.close_rounded, color: accent, size: 20),
                        ),
                        const SizedBox(height: 4),
                        Text('ORTAK', style: text.labelSmall?.copyWith(color: palette.muted)),
                      ],
                    ),
                  ),
                  side(
                    '${q['right'] ?? ''}',
                    country ? 'country' : 'club',
                    accent,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${found.length}/3 oyuncu · ${_difficulty('${q['difficulty']}')}',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: palette.muted),
            ),
          ],
        ),
      ),
      ArenaSection(
        'Bulunacaklar (3)',
        icon: Icons.people_alt_outlined,
        trailing: Text(
          '${math.max(0, 3 - found.length)} oyuncu kaldı',
          style: text.labelSmall?.copyWith(color: accent),
        ),
      ),
      for (final x in found)
        slot(
          ArenaPlayerAvatar(id: x['id'], name: '${x['name']}', size: 44, ring: palette.success),
          '${x['name']}',
          'Bulundu',
          palette.success,
          done: true,
        ),
      for (var i = found.length; i < 3; i++)
        slot(
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: dark
                  ? accent.withValues(alpha: 0.10)
                  : palette.raised,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accent.withValues(alpha: dark ? 0.42 : 0.28),
                width: 1.1,
              ),
            ),
            child: Text(
              '${i + 1}',
              style: text.titleMedium?.copyWith(
                color: accent,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          '${i + 1}. oyuncu bekleniyor',
          country
              ? 'Kulüpte oynamış ve bu ülkeden bir futbolcu yaz'
              : 'Her iki kulüpte oynamış bir futbolcu yaz',
          accent,
        ),
      ...message(),
      input(),
      Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            style: _vipOutlinedStyle(),
            icon: const Icon(Icons.fast_forward_rounded, size: 18),
            onPressed: busy || offline || _n(run['passes']) >= 2
                ? null
                : () => act('pass'),
            label: Text(
              'Pas (${2 - _n(run['passes'])})${speed ? ' · −5 sn' : ''}',
            ),
          ),
          if (hintEntry(run, disabled: busy || offline || local, send: (p) => act('hint', p),
              watch: (id) => adHint(itemId: id)) case final w? when !speed)
            w
          else if (!speed && rewardMap(run['support'])['version'] == 1)
            PaidHintButton(
              session: run,
              sku: 'boost_basic',
              label: 'Ek bilgi',
              disabled: busy || offline || local,
              onUse: (payment) => act('hint', payment),
              onWatch: () => adHint(boostId: 'boost_basic'),
            )
          else if (!speed)
            OutlinedButton(
              style: _vipOutlinedStyle(),
              onPressed:
                  busy ||
                      offline ||
                      run['freeUsed'] == true && _n(run['adCredits']) == 0
                  ? null
                  : () => act('hint'),
              child: Text(
                run['freeUsed'] == true
                    ? 'İpucu (${run['adCredits']})'
                    : 'Ücretsiz ipucu',
              ),
            ),
          if (!speed &&
              HintMenu.fromSession(run) == null &&
              rewardMap(run['support'])['version'] != 1 &&
              _n(run['adGranted']) < 2)
            TextButton(
              onPressed: busy || offline || local ? null : adHint,
              child: const Text('Reklamla ipucu'),
            ),
        ],
      ),
    ];
  }

  /// One pyramid cell: a player (portrait), club (mark) or country (flag), or an
  /// open, selectable or locked slot.
  Widget _pyramidCell({
    required String id,
    required Map<String, dynamic> entity,
    required bool start,
    required bool top,
    required bool selected,
    required bool linked,
    required bool available,
    required VoidCallback? onTap,
  }) {
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final solved = entity.isNotEmpty && !start;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final baseGlass = dark
        ? PitchColors.vipGlass.withValues(alpha: 0.88)
        : palette.surface;
    final (Color edge, Color fill, double borderWidth) = selected
        ? (
            Arena.lime,
            dark
                ? Color.alphaBlend(
                    Arena.lime.withValues(alpha: 0.18),
                    PitchColors.vipGlass.withValues(alpha: 0.92),
                  )
                : palette.limeTint,
            2.0,
          )
        : top && entity.isNotEmpty
        ? (
            gold,
            dark
                ? Color.alphaBlend(
                    gold.withValues(alpha: 0.14),
                    PitchColors.vipGlass.withValues(alpha: 0.92),
                  )
                : gold.withValues(alpha: 0.12),
            1.6,
          )
        : solved
        ? (
            palette.success,
            dark
                ? Color.alphaBlend(
                    palette.success.withValues(alpha: 0.15),
                    PitchColors.vipGlass.withValues(alpha: 0.90),
                  )
                : palette.success.withValues(alpha: .10),
            1.5,
          )
        : linked
        ? (
            accent,
            dark
                ? Color.alphaBlend(
                    accent.withValues(alpha: 0.16),
                    PitchColors.vipGlass.withValues(alpha: 0.90),
                  )
                : accent.withValues(alpha: 0.12),
            1.8,
          )
        : available
        ? (
            accent.withValues(alpha: dark ? 0.62 : 0.48),
            baseGlass,
            1.2,
          )
        : (
            dark ? Colors.white.withValues(alpha: 0.10) : palette.border,
            entity.isEmpty
                ? (dark
                      ? const Color(0xFF091218).withValues(alpha: 0.72)
                      : palette.background)
                : baseGlass,
            1.0,
          );
    final type = '${entity['type'] ?? ''}';
    Widget mark() => type == 'player'
        ? ArenaPlayerAvatar(
            id: entity['playerId'],
            name: '${entity['name']}',
            size: 34,
            ring: top ? gold : (solved ? palette.success : accent),
          )
        : CriterionMark(
            ArenaCriterion({
              'label': '${entity['name']}',
              'type': type == 'country' ? 'country' : 'club',
            }),
            size: 28,
          );
    final children = entity.isNotEmpty
        ? <Widget>[
            if (top) ...[
              Icon(Icons.workspace_premium_rounded, size: 13, color: gold),
              const SizedBox(height: 2),
            ],
            mark(),
            const SizedBox(height: 4),
            Text(
              '${entity['name']}',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.labelMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (solved)
              Text(
                'Çözüldü',
                style: text.labelSmall?.copyWith(color: palette.success),
              ),
          ]
        : <Widget>[
            Icon(
              selected
                  ? Icons.edit_rounded
                  : available
                  ? Icons.add_rounded
                  : Icons.lock_outline_rounded,
              size: 20,
              color: selected
                  ? Arena.lime
                  : available
                  ? accent
                  : palette.muted,
            ),
            const SizedBox(height: 2),
            Text(
              selected
                  ? 'Aktif seçim'
                  : available
                  ? 'Seç'
                  : 'Kilitli',
              style: text.labelSmall?.copyWith(
                color: selected ? Arena.lime : palette.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ];
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: Arena.lime.withValues(alpha: dark ? 0.34 : 0.20),
                  blurRadius: 14,
                  spreadRadius: 0.5,
                ),
              ]
            : (top && entity.isNotEmpty && dark)
            ? [
                BoxShadow(
                  color: gold.withValues(alpha: 0.22),
                  blurRadius: 12,
                ),
              ]
            : (linked && dark)
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.20),
                  blurRadius: 10,
                ),
              ]
            : null,
      ),
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: edge, width: borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 84, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> pyramid() {
    final board = rewardMap(run['board']);
    final filled = rewardMap(run['filled']);
    final slots = _rows(board['slots']);
    final selected = slots.where((s) => '${s['id']}' == slotId).firstOrNull;
    final highlighted = (selected?['supports'] as List? ?? [])
        .map((x) => '$x')
        .toSet();
    if (selected?['row'] == 1) highlighted.add('0');
    final viewportWidth =
        math.min(MediaQuery.sizeOf(context).width, 640.0) - 48;
    // A five-level board fits a phone; only large text needs side scrolling.
    final boardWidth = math.max(
      viewportWidth,
      _n(board['levels']) * 70.0 * MediaQuery.textScalerOf(context).scale(1),
    );
    pyramidScroll ??= ScrollController(
      initialScrollOffset: math.max(0, (boardWidth - viewportWidth) / 2),
    );
    final initial = (board['initial'] as List? ?? []).map((x) => '$x').toSet();
    final cells = _n(board['cells'] ?? (_n(board['levels']) == 4 ? 5 : 9));
    return [
      ArenaCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Row(
          children: [
            _stat(
              'CAN',
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.favorite_rounded, size: 18, color: palette.error),
                  const SizedBox(width: 4),
                  Text('${run['lives']}'),
                ],
              ),
            ),
            _stat('HÜCRE', Text('${run['correct']}/$cells')),
            _stat(
              'PUAN',
              Text('${run['score'] ?? 0}', style: const TextStyle(color: Arena.lime)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (boardWidth > viewportWidth)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Tüm hücreleri görmek için tahtayı yatay kaydırabilirsin.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.muted),
          ),
        ),
      MatchdayVipPanel(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
        child: SingleChildScrollView(
          controller: pyramidScroll,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: boardWidth,
            child: Column(
              children: [
                for (var row = 0; row < _n(board['levels']); row++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: slots.where((s) => s['row'] == row).map((s) {
                        final id = '${s['id']}';
                        final entity = rewardMap(filled[id]);
                        final supports = (s['supports'] as List? ?? []).map(
                          (x) => '$x',
                        );
                        final available =
                            entity.isEmpty &&
                            supports.length == 2 &&
                            supports.every(filled.containsKey);
                        return Flexible(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth:
                                  135 * MediaQuery.textScalerOf(context).scale(1),
                              minWidth: 48,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: Semantics(
                                label: entity.isEmpty
                                    ? 'Boş hücre ${_n(s['id']) + 1}${available ? ', seçilebilir' : ', alt destekleri doldur'}'
                                    : '${entity['name']}',
                                button: available,
                                child: _pyramidCell(
                                  id: id,
                                  entity: entity,
                                  start: initial.contains(id),
                                  top: s['row'] == 0,
                                  selected: id == slotId,
                                  linked: highlighted.contains(id),
                                  available: available,
                                  onTap: !busy && !offline && available
                                      ? () => setState(() {
                                          slotId = id;
                                          actionError = null;
                                        })
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      if (selected != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: ArenaNote(
            icon: Icons.hub_outlined,
            text:
                'Aktif görev: ${highlighted.map((id) => rewardMap(filled[id])['name']).join(' & ')} bağlantısını bul',
          ),
        ),
      ...message(),
      input(),
      Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          if (hintEntry(run, target: slotId, disabled: busy || offline || slotId == null,
              send: (p) => act('hint', {'slotId': slotId, ...p})) case final w?)
            w
          else if (rewardMap(run['support'])['version'] == 1)
            PaidHintButton(
              session: run,
              sku: 'boost_strong',
              label: 'Bağlantı ipucu',
              disabled:
                  busy ||
                  offline ||
                  slotId == null ||
                  _n(run['hints']) >= (run['difficulty'] == 'hard' ? 1 : 2),
              onUse: (payment) => act('hint', {'slotId': slotId, ...payment}),
            )
          else
            OutlinedButton(
              style: _vipOutlinedStyle(),
              onPressed:
                  busy ||
                      offline ||
                      slotId == null ||
                      _n(run['hints']) >= (run['difficulty'] == 'hard' ? 1 : 2)
                  ? null
                  : () => act('hint', {'slotId': slotId}),
              child: Text(
                'İpucu (${(run['difficulty'] == 'hard' ? 1 : 2) - _n(run['hints'])})',
              ),
            ),
          TextButton(
            onPressed: busy || offline || run['canUndo'] != true
                ? null
                : () => act('undo'),
            child: const Text('Son hücreyi geri al'),
          ),
        ],
      ),
    ];
  }

  List<Widget> matching() {
    final board = rewardMap(run['board']);
    final cards = _rows(board['cards']);
    final suggested = _rows(
      rewardMap(run['matchingHint'])['cards'],
    ).map((c) => '${c['id']}').toSet();
    final hasUnmatchedSuggested =
        suggested.isNotEmpty &&
        cards.any(
          (c) => suggested.contains('${c['id']}') && c['matched'] != true,
        );
    final locked =
        _n(run['lockUntil']) >
        _n(run['serverNow']) + elapsed.elapsedMilliseconds;
    final seconds = ((_n(run['activeMs']) + delta) / 1000).floor();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    // Sixteen cards in four columns; older six-pair boards keep three.
    final columns = _n(run['board']?['count']) == 6 ? 3 : 4;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final availableWidth =
        math.min(MediaQuery.sizeOf(context).width, 640.0) - 32;
    final boardWidth = scale > 1.3
        ? math.max(availableWidth, columns * 100.0 * scale + (columns - 1) * 8)
        : availableWidth;
    final clockText =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return [
      ArenaCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Row(
          children: [
            _stat('HAMLE', Text('${run['moves']}')),
            _stat('SÜRE', Text(clockText, style: TextStyle(color: accent))),
            _stat(
              'ÇİFT',
              Text(
                '${run['correct']}/${board['count']}',
                style: const TextStyle(color: Arena.lime),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (hintEntry(run, disabled: busy || offline || locked || (run['open'] as List? ?? []).isNotEmpty,
          send: (p) => act('hint', p)) case final w?)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: w)
      else if (rewardMap(run['support'])['version'] == 1) ...[
        PaidHintButton(
          session: run,
          sku: 'boost_strong',
          label: 'Tek çift önerisi',
          disabled:
              busy ||
              offline ||
              locked ||
              (run['open'] as List? ?? []).isNotEmpty ||
              _n(run['hints']) >= 1,
          onUse: (payment) => act('hint', payment),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            'Oyun başına bir öneri. Yardımlı rekor ayrı tutulur.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.muted),
          ),
        ),
      ],
      if (hasUnmatchedSuggested)
        panel('Önerilen çift', '${run['hint'] ?? ''}', accentColor: gold),
      if (locked)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ArenaNote(
            icon: Icons.visibility_rounded,
            color: hubAmber(context),
            text: 'Kartları hatırla…',
          ),
        ),
      if (boardWidth > availableWidth)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            'Kartları görmek için tahtayı yatay kaydırabilirsin.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.muted),
          ),
        ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: boardWidth,
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cards.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              mainAxisExtent: math.max(
                112,
                112 * MediaQuery.textScalerOf(context).scale(1),
              ),
            ),
            itemBuilder: (context, i) {
              final c = cards[i];
              final visible = c['visible'] == true;
              final matched = visible && c['matched'] == true;
              final isSuggested = suggested.contains(c['id']);
              final showSuggested = isSuggested && !matched;
              final cardFill = matched
                  ? (dark
                        ? Color.alphaBlend(
                            palette.success.withValues(alpha: 0.16),
                            PitchColors.vipGlass.withValues(alpha: 0.92),
                          )
                        : palette.success.withValues(alpha: 0.10))
                  : visible
                  ? (dark
                        ? const Color(0xFF13242E).withValues(alpha: 0.94)
                        : palette.surface)
                  : (dark ? palette.glass : palette.raised);
              final cardBorderColor = matched
                  ? palette.success
                  : showSuggested
                  ? gold
                  : visible
                  ? accent.withValues(alpha: dark ? 0.55 : 0.42)
                  : accent.withValues(alpha: dark ? 0.28 : 0.22);
              final cardBorderWidth = matched
                  ? 1.8
                  : showSuggested
                  ? 2.0
                  : 1.15;
              // Hidden cards have no face text, image, tooltip or semantic identity.
              return Semantics(
                label:
                    '${visible ? '${c['name']}${c['matched'] == true ? ', eşleşti' : ''}' : 'Kapalı kart ${i + 1}'}${showSuggested ? ', önerilen çift' : ''}',
                button: !visible,
                child: ExcludeSemantics(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      backgroundColor: cardFill,
                      disabledBackgroundColor: cardFill,
                      side: BorderSide(
                        color: cardBorderColor,
                        width: cardBorderWidth,
                      ),
                    ),
                    onPressed: busy || offline || locked || visible
                        ? null
                        : () => act('flip', {'cardId': c['id']}),
                    child: visible
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (c['type'] == 'club')
                                CriterionMark(
                                  ArenaCriterion({
                                    'label': '${c['name']}',
                                    'type': 'club',
                                  }),
                                  size: 32,
                                )
                              else
                                ArenaPlayerAvatar(
                                  id: c['playerId'] ?? c['entityId'],
                                  name: '${c['name']}',
                                  size: 34,
                                  ring: matched ? palette.success : accent,
                                ),
                              const SizedBox(height: 6),
                              Flexible(
                                child: Text(
                                  '${c['name']}',
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    height: 1.15,
                                    color: palette.text,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.sports_soccer,
                                size: 24,
                                color: showSuggested
                                    ? gold
                                    : (dark
                                          ? accent.withValues(alpha: 0.72)
                                          : palette.muted),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  color: showSuggested
                                      ? gold.withValues(alpha: 0.18)
                                      : (dark
                                            ? accent.withValues(alpha: 0.14)
                                            : palette.surface.withValues(
                                                alpha: 0.9,
                                              )),
                                  border: Border.all(
                                    color: showSuggested
                                        ? gold.withValues(alpha: 0.55)
                                        : accent.withValues(alpha: 0.28),
                                  ),
                                ),
                                child: Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: showSuggested ? gold : palette.muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ];
  }

  List<Widget> result() => [
    Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: HubResultCard(
        tone: run['won'] == true ? HubResultTone.win : HubResultTone.neutral,
        icon: run['won'] == true
            ? Icons.emoji_events_rounded
            : Icons.flag_rounded,
        kicker: run['won'] == true ? 'Tamamlandı' : 'Oyun sonucu',
        title: widget.mode == 'matching'
            ? '${run['moves']} hamle'
            : '${run['score']} puan',
        subtitle: '${run['reason'] ?? ''}'.isEmpty ? null : '${run['reason']}',
        coins: _n(run['earnedCoins']),
        xp: _n(run['earnedCoins']) * 2,
        notes: [
          widget.mode == 'matching'
              ? '${(_n(run['activeMs']) / 1000).round()} sn · ${'★' * _n(run['stars'])}${'☆' * (3 - _n(run['stars'])).clamp(0, 3)}${run['daily'] != null ? ' · Günün kartları' : ''}'
              : '${run['correct']} doğru · ${_n(run['wrong'])} yanlış · ${_n(run['hints'])} ipucu'
                    '${widget.mode == 'burst' ? ' · ${run['rounds']} tur · ${_n(run['passes'])} pas' : ''}'
                    '${widget.mode == 'pyramid' ? ' · ${_n(run['undos'])} geri alma' : ''}',
          if (widget.mode == 'pyramid' &&
              run['won'] == true &&
              run['bonus'] != null)
            'Zafer bonusu +${_n(run['bonus'])}: ${_n(run['lives'])} can${_n(run['hints']) == 0 ? ', ipucusuz' : ''}${_n(run['undos']) > 0 ? ', ${_n(run['undos'])} geri alma' : ''}',
          if (run['assisted'] == true)
            'Yardımlı sonuç · Yardımsız rekor ve ustalığa eklenmez.',
          if (run['pendingValidation'] == true)
            'Sonuç doğrulama bekliyor. Yenile ile eşitle.',
          if (run['practice'] == true) 'Konuk alıştırması',
          _n(data['pendingCoins']) > 0
              ? 'Ödül ödemesi bekliyor; Yenile ile eşitle.'
              : rewardMap(data['availability'])['rewardsEnabled'] == true
              ? 'Ödül durumu hesabında kayıtlı.'
              : 'Bu sürümde ödüller henüz açılmadı.',
        ],
      ),
    ),
    if (widget.mode == 'burst')
      for (final h in _rows(run['history']))
        _vipExpansionTile(
          title: '${h['title']}',
          subtitle: 'Bulamadığın geçerli oyuncular',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Text((h['missed'] as List? ?? []).join(' • ')),
            ),
          ],
        ),
    if (widget.mode == 'pyramid') ShareResultButtons(text: pyramidShare(run)),
    if (widget.mode == 'matching' && run['won'] == true) ...[
      if (_n(run['pauses']) > 0)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: HubSpecNote(
            'Oyun duraklatıldığı için süre rekoru sayılmadı; hamle rekoru geçerli.',
          ),
        ),
      ShareResultButtons(text: matchingShare(run)),
    ],
    if (widget.mode == 'pyramid')
      _vipExpansionTile(
        title: 'Doğrulanmış çözüm',
        children: [
          ...rewardMap(run['solution']).entries.map(
            (e) => ListTile(
              dense: true,
              title: Text(
                'Hücre ${int.parse(e.key) + 1}: ${rewardMap(e.value)['name']}',
              ),
            ),
          ),
          ..._rows(run['solutionProof']).map(
            (p) => ListTile(
              dense: true,
              title: Text('Hücre ${_n(p['from']) + 1} → ${_n(p['to']) + 1}'),
              subtitle: Text('${p['evidence']}'),
            ),
          ),
        ],
      ),
    if (widget.mode == 'matching')
      _vipExpansionTile(
        title: 'Kariyer bağları ve kaynaklar',
        children: _rows(run['proof'])
            .map(
              (p) => ListTile(
                dense: true,
                title: Text('${p['player']} → ${p['club']}'),
                subtitle: SelectableText(
                  (p['sources'] as List? ?? []).join('\n'),
                ),
              ),
            )
            .toList(),
      ),
    button('Tekrar oyna', () {
      setState(() {
        style = '${run['style'] ?? 'speed'}';
        pairType = '${run['pairType'] ?? 'clubClub'}';
        difficulty = '${run['difficulty'] ?? 'normal'}';
      });
      unawaited(prepare());
    }),
    TextButton(
      onPressed: () => Navigator.of(context).maybePop(),
      child: const Text('Ana sayfa'),
    ),
    Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        'Yeni seçim için aşağıdaki ayarları değiştirebilirsin.',
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: palette.muted),
      ),
    ),
    const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: ManagerAppBarHairline(),
    ),
  ];
  String _medalLabel(String key) {
    const labels = {
      'burst': 'Burst',
      'pyramid': 'Pyramid',
      'matching': 'Matching',
      'speed': 'Hız Atağı',
      'survival': 'Dayanıklılık',
      'bronze': 'Bronz',
      'silver': 'Gümüş',
      'gold': 'Altın',
      'master': 'Ustalık',
      'easy': 'Bronz',
      'normal': 'Gümüş',
      'hard': 'Altın',
    };
    return key
        .split(':')
        .where((p) => p != 'v1')
        .map((p) => labels[p] ?? p)
        .join(' · ');
  }

  String _legacyLabel(String key) {
    const labels = {
      'blitz': 'Hız Atağı',
      'survival': 'Dayanıklılık',
      'blitz_clubClub': 'Hız Atağı · Kulüp × Kulüp',
      'blitz_clubCountry': 'Hız Atağı · Kulüp × Ülke',
      'survival_clubClub': 'Dayanıklılık · Kulüp × Kulüp',
      'survival_clubCountry': 'Dayanıklılık · Kulüp × Ülke',
    };
    return labels[key] ?? key;
  }

  List<Widget> records() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final records = rewardMap(data['records']).entries
        .map(
          (e) => {
            ...rewardMap(e.value),
            'assisted':
                rewardMap(e.value)['assisted'] == true ||
                e.key.endsWith('__assisted'),
          },
        )
        .where((r) => r['mode'] == widget.mode)
        .toList();
    final medals = rewardMap(
      data['medals'],
    ).entries.where((e) => e.key.startsWith(widget.mode)).toList();
    final recent = _rows(data['recent']);
    return [
      _modeHeroCard(
        'Kişisel rekorların',
        widget.mode == 'burst'
            ? 'Hız Atağı ve Dayanıklılık; Kulüp × Kulüp ve Kulüp × Ülke için dört ayrı kayıt.'
            : 'Her zorluk için ayrı kayıt. Veriler hesabına ve içerik sürümüne bağlıdır.',
      ),
      if (records.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: ArenaNote(
            icon: Icons.emoji_events_outlined,
            color: palette.muted,
            text: 'Henüz tamamlanan oyun yok.',
          ),
        ),
      for (final r in records)
        panel(
          '${widget.mode == 'burst' ? '${r['style'] == 'speed' ? 'Hız Atağı' : 'Dayanıklılık'} · ${r['pairType'] == 'clubClub' ? 'Kulüp × Kulüp' : 'Kulüp × Ülke'}' : _difficulty('${r['difficulty']}')}${r['assisted'] == true ? ' · Yardımlı' : ''}',
          widget.mode == 'matching'
              ? 'En az hamle: ${r['bestMoves'] ?? '—'}\nEn iyi süre: ${r['bestTimeMs'] == null ? '—' : (_n(r['bestTimeMs']) / 1000).round()} sn\n${r['sessions']} oyun'
              : 'En iyi skor: ${r['bestScore']}\n${widget.mode == 'burst' ? 'Tur: ${r['bestRounds']} · En uzun seri: ${r['bestStreak']}\n' : ''}Doğru: ${r['bestCorrect']} · ${r['sessions']} oyun${widget.mode == 'burst' ? '\nİpucusuz en iyi: ${r['bestNoHintScore'] ?? 0}${r['style'] == 'speed' && r['bestAverageAnswerMs'] != null ? '\nEn hızlı ortalama yanıt: ${(_n(r['bestAverageAnswerMs']) / 1000).toStringAsFixed(1)} sn' : ''}${r['style'] == 'survival' && r['bestLives'] != null ? '\nEn çok kalan can: ${r['bestLives']}' : ''}' : ''}',
          accentColor: r['assisted'] == true ? hubAmber(context) : _modeAccent,
        ),
      if (rewardMap(data['legacy']).isNotEmpty)
        panel(
          'Bu cihazın eski sürüm rekoru',
          rewardMap(
            data['legacy'],
          ).entries.map((e) => '${_legacyLabel(e.key)}: ${e.value}').join('\n'),
        ),
      for (final e in medals) ...[
        Builder(
          builder: (context) {
            final medal = rewardMap(e.value);
            final coins = medal['coins'];
            final isUnrewarded =
                medal['unrewarded'] == true || coins == null || _n(coins) == 0;
            final isPaid = rewardMap(data['paid'])[e.key] == true;
            final statusColor = isUnrewarded
                ? accent
                : isPaid
                ? palette.success
                : hubAmber(context);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: MatchdayVipPanel(
                accentColor: gold,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    HubIconBox(
                      Icons.military_tech_rounded,
                      color: gold,
                      size: 40,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _medalLabel(e.key),
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isUnrewarded ? 'Kazanıldı · Ödülsüz' : '$coins Coin',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    HubPill(
                      isUnrewarded
                          ? 'Kazanıldı'
                          : isPaid
                          ? 'Ödendi'
                          : 'Bekliyor',
                      color: statusColor,
                      background: statusColor.withValues(alpha: 0.14),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
      if (recent.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
          child: Row(
            children: [
              Icon(Icons.history_rounded, size: 18, color: accent),
              const SizedBox(width: 8),
              Text(
                'Son oyunlar',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      for (final r in recent)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: MatchdayVipPanel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                HubIconBox(_modeIcon, color: _modeAccent, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.mode == 'matching'
                            ? '${r['moves']} hamle'
                            : '${r['score']} puan',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${r['style'] == 'survival' && widget.mode == 'burst'
                            ? 'Dayanıklılık'
                            : widget.mode == 'burst'
                            ? 'Hız Atağı'
                            : _difficulty('${r['difficulty']}')} · ${(_n(r['activeMs']) / 1000).round()} sn${r['assisted'] == true ? ' · Yardımlı' : ''}',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: palette.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}

/// Share card for a finished pyramid: score and lives, never the cells.
String pyramidShare(Map<String, dynamic> run) {
  int n(Object? v) => (v as num?)?.toInt() ?? 0;
  final day = '${run['daily'] ?? ''}'.split('-').reversed.join('.');
  final level =
      {'easy': 'Kolay', 'normal': 'Normal', 'hard': 'Zor'}[run['difficulty']] ??
      '';
  return [
    'Linkball · Bağlantı Piramidi${level.isEmpty ? '' : ' · $level'}',
    if (run['daily'] != null) 'Günün piramidi · $day',
    run['won'] == true
        ? '🔺 Tamamlandı · ${n(run['score'])} puan'
        : '🧱 ${n(run['correct'])} hücre · ${n(run['score'])} puan',
    '${'❤️' * n(run['lives']).clamp(0, 5)}${'🖤' * (5 - n(run['lives'])).clamp(0, 5)} · ${n(run['hints'])} ipucu · ${n(run['undos'])} geri alma',
  ].join('\n');
}

/// Share card for a finished matching board: moves and stars, no cards.
String matchingShare(Map<String, dynamic> run) {
  int n(Object? v) => (v as num?)?.toInt() ?? 0;
  final day = '${run['daily'] ?? ''}'.split('-').reversed.join('.');
  final level =
      {'easy': 'Kolay', 'normal': 'Normal', 'hard': 'Zor'}[run['difficulty']] ??
      '';
  final pairs = n(rewardMap(run['board'])['count']);
  return [
    'Linkball · Kart Eşleştirme${level.isEmpty ? '' : ' · $level'}',
    if (run['daily'] != null) 'Günün kartları · $day',
    '${'⭐' * n(run['stars']).clamp(0, 3)}${'☆' * (3 - n(run['stars'])).clamp(0, 3)} · ${n(run['moves'])} hamle${pairs > 0 ? ' · $pairs çift' : ''}',
    '${(n(run['activeMs']) / 1000).round()} sn',
  ].join('\n');
}
