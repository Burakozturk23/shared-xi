import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../controllers/journey_rewards_controller.dart';
import '../controllers/journey_v2_controller.dart';
import '../models/player.dart';
import '../services/auth_service.dart';
import '../services/journey_v2_store.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/energy_sheet.dart';
import '../widgets/hub_ui.dart';
import '../widgets/journey_reward_card.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/player_avatar.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';
import '../widgets/story_support_panel.dart';
import 'journey_passport_page.dart';

class JourneyV2Page extends StatefulWidget {
  const JourneyV2Page({
    super.key,
    required this.journeyId,
    this.chapterId = 'chapter_1_goat',
    this.controller,
  });
  final String journeyId;
  final String chapterId;
  final JourneyV2Controller? controller;
  @override
  State<JourneyV2Page> createState() => _JourneyV2PageState();
}

class _JourneyV2PageState extends State<JourneyV2Page> {
  JourneyV2Controller? _game;
  final _scroll = ScrollController();
  final _rewards = JourneyRewardsController();
  bool _failed = false;
  String? _screen;
  String? _openedTask;

  @override
  void initState() {
    super.initState();
    _rewards.addListener(_rewardChanged);
    _rewards.refresh();
    _boot();
  }

  void _rewardChanged() {
    if (!mounted) return;
    final game = _game;
    if (game != null && game.checkpoint != null && !game.locked) {
      for (final key in game.selected.where(_eliminated(game).contains).toList()) {
        game.choose(key);
      }
    }
    setState(() {});
  }

  Future<void> _boot() async {
    setState(() => _failed = false);
    try {
      final game =
          widget.controller ??
          JourneyV2Controller(
            journey: (await loadJourneyChapter(
              widget.chapterId,
            )).firstWhere((j) => j.id == widget.journeyId),
            store: LocalJourneyV2Store(
              scope: widget.chapterId == 'chapter_5_expansion'
                  ? 'expansion.${AuthService.uid ?? "guest"}'
                  : null,
            ),
            verify: (task, answers) =>
                _rewards.verify(widget.journeyId, task, answers),
            onSolved: (task, answers) =>
                _rewards.enqueue(widget.journeyId, task, answers),
          );
      if (!mounted) {
        if (widget.controller == null) game.dispose();
        return;
      }
      _game = game;
      game.addListener(_changed);
      await game.initialize();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _changed() {
    if (!mounted) return;
    final state = _game?.checkpoint;
    final screen = '${state?.index}:${state?.reviewing}';
    if (_screen != screen) {
      _screen = screen;
      _openedTask = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _screen == screen && _scroll.hasClients) {
          _scroll.jumpTo(0);
        }
      });
    }
    setState(() {});
  }

  @override
  void dispose() {
    _game?.removeListener(_changed);
    if (widget.controller == null) _game?.dispose();
    _rewards.removeListener(_rewardChanged);
    _rewards.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reset() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bu yolculuk yeniden başlasın mı?'),
        content: Text(
          _game?.checkpoint == null
              ? 'Okunamayan kaydın yerine yeni bir yolculuk başlatılır.'
              : 'Bu oyuncunun aşama ilerlemesi başa döner. Daha önce açtığın oyuncular açık kalır.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yeniden başla'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) await _game?.restart();
  }

  void _help() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Bir kariyer, dört görev',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            const Text(
              'Her aşamada tek görev var. Seçeneklere dokun; takım arkadaşı sorusunda iki isim seç. Rota görevinde kulüpleri sırayla ekle, gerekirse yukarı ve aşağı taşı.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Hikâyeyi okuyabilir veya doğrudan göreve geçebilirsin. Yanlış cevap hakkını bitirmez; ancak art arda 3 yanlış denemede kısa bir bekleme süresi başlar. Destek seçeneklerini görev ekranında görebilirsin. Bir aşamayı çözünce açıklaması açılır ve ilerlemen cihazına kaydedilir. Her bölümde ilk iki futbolcu açıktır; her tamamlanan kariyer yeni bir seçenek açar.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Reklam zorunlu değildir. Destek seçeneklerini görev ekranında görebilirsin. Destek kullanmadan da tüm görevleri çözebilirsin. İlk doğrulanmış kariyer bitişi 20 coin ve 40 XP verir. Bölüm ve final ödülleri de bir kez kazanılır.',
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Anladım'),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final game = _game, state = _game?.checkpoint;
    final p = PitchColors.of(context);
    return StadiumBackdrop(
      variant: StadiumBackdropVariant.match,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(game?.journey.name ?? 'Player Journey'),
          actions: [
            IconButton(
              tooltip: 'Nasıl oynanır?',
              onPressed: _help,
              icon: const Icon(Icons.help_outline_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: state == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: _failed || game?.message != null
                        ? StoryGlassPanel(
                            accent: p.error,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Yolculuk açılamadı. Tekrar yükleyebilirsin.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: game?.busy == true
                                      ? null
                                      : () => game == null
                                            ? _boot()
                                            : game.initialize(),
                                  child: const Text('Tekrar dene'),
                                ),
                                if (game != null)
                                  TextButton(
                                    onPressed: game.busy ? null : _reset,
                                    child: const Text(
                                      'Bu yolculuğun kaydını sıfırla',
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : const CircularProgressIndicator(),
                  ),
                )
              : ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  children: [
                    if (game!.busy)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                    _hero(game),
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(16) > 21
                          ? 12
                          : 18,
                    ),
                    if (game.message != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: StoryGlassPanel(
                          accent: p.accent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          borderRadius: 14,
                          showSpecular: false,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: p.accent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  game.message!,
                                  key: const ValueKey('journey-message'),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: p.accent,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (state.reviewing)
                      ..._result(game)
                    else if (game.task.introNarrative.isNotEmpty &&
                        _openedTask != game.task.id)
                      ..._intro(game)
                    else
                      ..._task(game),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _hero(JourneyV2Controller game) {
    final state = game.checkpoint!;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
    return StoryGlassPanel(
      accent: gold,
      highlighted: true,
      padding: EdgeInsets.all(largeText ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: gold.withValues(alpha: dark ? 0.72 : 0.50),
                    width: 2,
                  ),
                  boxShadow: dark
                      ? [
                          BoxShadow(
                            color: gold.withValues(alpha: 0.24),
                            blurRadius: 12,
                          ),
                        ]
                      : null,
                ),
                child: PlayerAvatar(
                  player: Player.fromJson({
                    'id': game.journey.playerId,
                    'name': game.journey.name,
                    'countries': <String>[],
                    'position': '',
                  }),
                  size: largeText ? 48 : 62,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BÖLÜM ${journeyV2Chapters[widget.chapterId]!.number}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: gold,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      game.journey.name,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${state.solved} / 4 görev tamamlandı',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: p.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: largeText ? 10 : 16),
          if (largeText)
            LinearProgressIndicator(
              value: state.solved / 4,
              minHeight: 7,
              borderRadius: BorderRadius.circular(8),
              color: gold,
              backgroundColor: dark
                  ? Colors.white.withValues(alpha: 0.12)
                  : p.raised,
              semanticsLabel: 'görev, ${state.solved} / 4',
            )
          else
            StoryArchiveProgress(
              completed: state.solved,
              total: 4,
              label: 'görev',
              accent: gold,
            ),
          SizedBox(height: largeText ? 10 : 14),
          StoryStageStepper(
            steps: largeText
                ? const ['1', '2', '3', '4']
                : const ['Aşama 1', 'Aşama 2', 'Aşama 3', 'Aşama 4'],
            currentIndex: state.index,
            completedCount: state.solved,
            accent: gold,
          ),
        ],
      ),
    );
  }

  Future<void> _openTask(String? id) async {
    if (id != null &&
        widget.controller == null &&
        !await StoryEnergyAccess.open(context, 'journey', widget.journeyId)) {
      return;
    }
    if (!mounted) return;
    setState(() => _openedTask = id);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _submit(JourneyV2Controller game) async {
    await game.submit();
    if (mounted &&
        game.checkpoint?.reviewing == true &&
        _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  List<Widget> _intro(JourneyV2Controller game) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : hubAmber(context);
    return [
      StoryGlassPanel(
        key: const ValueKey('journey-intro'),
        accent: gold,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                HubIconBox(
                  Icons.auto_stories_rounded,
                  color: gold,
                  size: 42,
                  background: gold.withValues(alpha: 0.14),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'KARİYERDEN BİR SAYFA · ${game.checkpoint!.index + 1} / 4',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: gold,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              game.task.title,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            Text(
              game.task.introNarrative,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(height: 1.6),
            ),
            const SizedBox(height: 16),
            Text(
              'Bir anı, bir görev. Süre sınırı yok; hazır olduğunda başla.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      PitchAction(
        key: const ValueKey('journey-start-task'),
        label: 'Göreve geç',
        icon: Icons.arrow_forward_rounded,
        onPressed: game.busy ? null : () => _openTask(game.task.id),
      ),
      const SizedBox(height: 10),
      Text(
        'Hikâyeyi daha sonra görev ekranından yeniden okuyabilirsin.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.muted),
      ),
    ];
  }

  List<Widget> _task(JourneyV2Controller game) {
    final task = game.task;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final selectedTone = dark ? PitchColors.lime : p.accent;
    return [
      if (task.introNarrative.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('journey-read-story'),
            onPressed: game.busy ? null : () => _openTask(null),
            icon: const Icon(Icons.auto_stories_outlined),
            label: const Text('Hikâyeyi yeniden oku'),
          ),
        ),
      Text(
        task.title,
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: HubPill(
          task.typeLabel,
          color: p.accent,
          background: p.accent.withValues(alpha: 0.14),
        ),
      ),
      const SizedBox(height: 14),
      StoryGlassPanel(
        accent: p.accent,
        padding: const EdgeInsets.all(18),
        child: Text(
          task.prompt,
          key: const ValueKey('journey-prompt'),
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(height: 1.5),
        ),
      ),
      const SizedBox(height: 16),
      if (task.isTimeline) ...[
        Text(
          'Rotan · ${game.selected.length} / ${task.requiredCount}',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 8),
        if (game.selected.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'İlk durağa dokunarak başla.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.muted),
            ),
          ),
        for (var i = 0; i < game.selected.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: StoryOrderCard(
              key: ValueKey('route-$i'),
              index: i,
              total: game.selected.length,
              label: task.option(game.selected[i]).label,
              onUp: game.busy ? null : () => game.move(i, -1),
              onDown: game.busy ? null : () => game.move(i, 1),
              onRemove: game.busy ? null : () => game.choose(game.selected[i]),
              upTooltip: 'Durağı yukarı taşı',
              downTooltip: 'Durağı aşağı taşı',
              removeTooltip: 'Durağı kaldır',
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: game.busy || game.selected.isEmpty ? null : game.clear,
            child: const Text('Rotayı temizle'),
          ),
        ),
      ],
      for (final option in game.options)
        Builder(
          builder: (context) {
            final isSelected = game.selected.contains(option.key);
            final isEliminated = _eliminated(game).contains(option.key);
            final disabled =
                game.busy ||
                isEliminated ||
                (task.isTimeline && isSelected);
            final fill = isSelected
                ? (dark
                      ? Color.alphaBlend(
                          selectedTone.withValues(alpha: 0.16),
                          PitchColors.vipGlass.withValues(alpha: 0.92),
                        )
                      : p.tint)
                : (dark
                      ? PitchColors.vipGlass.withValues(alpha: 0.86)
                      : p.surface.withValues(alpha: 0.94));
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Semantics(
                selected: isSelected,
                button: true,
                child: OutlinedButton(
                  key: ValueKey('choice-${option.key}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    backgroundColor: fill,
                    disabledBackgroundColor: fill.withValues(alpha: 0.55),
                    foregroundColor: p.text,
                    side: BorderSide(
                      color: isSelected
                          ? selectedTone
                          : (dark
                                ? Colors.white.withValues(alpha: 0.12)
                                : p.border),
                      width: isSelected ? 1.6 : 1.0,
                    ),
                  ),
                  onPressed: disabled ? null : () => game.choose(option.key),
                  child: Row(
                    children: [
                      Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : task.isTimeline
                            ? Icons.add_circle_outline_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 22,
                        color: isSelected ? selectedTone : p.muted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          option.label,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                height: 1.35,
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
      if (!task.isTimeline)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            '${game.selected.length} / ${task.requiredCount} seçildi',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: p.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      const SizedBox(height: 12),
      PitchAction(
        key: const ValueKey('journey-submit'),
        label: 'Cevabı kontrol et',
        icon: Icons.check_rounded,
        onPressed: game.busy || game.selected.length != task.requiredCount
            ? null
            : () => _submit(game),
      ),
      const SizedBox(height: 14),
      StorySupportPanel(
        mode: 'player_journey',
        targetId: task.id,
        disabled: game.busy,
        knownBasic: game.hintVisible ? task.hint : null,
        legacy: StoryGlassPanel(
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextButton.icon(
                key: const ValueKey('journey-hint'),
                onPressed: game.busy || game.hintVisible ? null : game.hint,
                icon: const Icon(Icons.lightbulb_outline_rounded),
                label: Text(
                  game.hintVisible ? 'İpucu açık' : 'İpucu · Ücretsiz',
                ),
              ),
              if (game.hintVisible)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: StoryGlassPanel(
                    accent: hubAmber(context),
                    padding: const EdgeInsets.all(14),
                    borderRadius: 14,
                    showSpecular: false,
                    child: Text(
                      task.hint,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(height: 1.5),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              if (!task.serverValidated || task.legacyHints) ...[
                OutlinedButton.icon(
                  onPressed:
                      _rewards.busy ||
                          _rewards.hints(task.id)['ad'] == true ||
                          _rewards.hints(task.id)['coin'] == true
                      ? null
                      : () => _rewards.action('story_hint', {
                          'journeyId': widget.journeyId,
                          'taskId': task.id,
                        }, ad: true),
                  icon: Icon(
                    _rewards.pro
                        ? Icons.workspace_premium
                        : Icons.play_circle_outline,
                  ),
                  label: Text(
                    _rewards.pro
                        ? 'Pro ile güçlü ipucu'
                        : 'Reklamla güçlü ipucu',
                  ),
                ),
                TextButton.icon(
                  onPressed:
                      _rewards.busy || _rewards.hints(task.id)['coin'] == true
                      ? null
                      : () => _buyHint(game),
                  icon: const Icon(Icons.toll),
                  label: const Text('Ek destek · 10 Coin'),
                ),
                if (_rewards.hints(task.id).isNotEmpty)
                  StoryGlassPanel(
                    padding: const EdgeInsets.all(12),
                    borderRadius: 12,
                    showSpecular: false,
                    child: Text(_assistance(game)),
                  ),
              ],
            ],
          ),
        ),
      ),
      if (task.serverValidated && !task.legacyHints)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: StoryGlassPanel(
            padding: const EdgeInsets.all(14),
            borderRadius: 14,
            showSpecular: false,
            child: Text(
              'Dört aşama tamamlanınca: 20 Coin + 40 XP. Sekiz kariyerin tamamında: ayrıca 80 Coin + 120 XP.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted, height: 1.45),
            ),
          ),
        ),
      if (task.legacyHints && !_rewards.linked)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: StoryGlassPanel(
            accent: hubAmber(context),
            padding: const EdgeInsets.all(14),
            borderRadius: 14,
            showSpecular: false,
            child: const Text(
              'Cevaplar sunucuda doğrulanır: bu görevi oynamak için Google hesabına bağlan. Cihazdaki ilerlemen korunur.',
            ),
          ),
        ),
      if (_rewards.message != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(_rewards.message!),
        ),
      const SizedBox(height: 14),
      Text(
        'Süre sınırı yok. Yanlış seçimde tekrar deneyebilirsin.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.muted),
      ),
    ];
  }

  Set<String> _eliminated(JourneyV2Controller game) {
    final h = _rewards.hints(game.task.id), task = game.task;
    if (task.legacyHints) {
      return (_rewards.assist(task.id)['eliminated'] as List? ?? [])
          .map((e) => '$e')
          .toSet();
    }
    if (task.serverValidated || task.isTimeline || h.isEmpty) return {};
    final wrong = task.options.where((o) => !task.answerKeys.contains(o.key));
    if (h['coin'] == true) return wrong.map((o) => o.key).toSet();
    if (task.type.name == 'missingClub') return {};
    return wrong.take(2).map((o) => o.key).toSet();
  }

  String _assistance(JourneyV2Controller game) {
    final task = game.task, coin = _rewards.hints(game.task.id)['coin'] == true;
    if (task.legacyHints) {
      return '${_rewards.assist(task.id)['text'] ?? 'Destek hazırlanıyor; birazdan yenilenir.'}';
    }
    if (task.isTimeline) {
      final count = coin ? 2 : 1;
      return 'Doğru başlangıç: ${task.answerKeys.take(count).map((k) => task.option(k).label).join(' → ')}';
    }
    if (task.type.name == 'missingClub' && !coin) {
      final label = task.option(task.answerKeys.first).label;
      return 'Kulübün ilk harfi: ${label.characters.first}';
    }
    return coin
        ? 'Yanlış seçenekler elendi. Kalan seçeneklerden cevabını oluştur.'
        : 'İki yanlış seçenek elendi.';
  }

  Future<void> _buyHint(JourneyV2Controller game) async {
    final task = game.task;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('10 Coin ile destek açılsın mı?'),
        content: const Text(
          'Bu görevdeki ek destek kalıcı olarak açılır. Reklam izlemen gerekmez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('10 Coin harca'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) {
      await _rewards.action('hint', {
        'journeyId': widget.journeyId,
        'taskId': task.id,
      });
    }
  }

  List<Widget> _result(JourneyV2Controller game) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final complete = game.checkpoint!.complete;
    final tone = complete
        ? (dark ? PitchColors.goldBright : hubAmber(context))
        : (dark ? PitchColors.lime : p.limeInk);
    return [
      StorySupportPanel(
        mode: 'player_journey',
        targetId: game.task.id,
        resultOnly: true,
        legacy: const SizedBox.shrink(),
      ),
      StoryGlassPanel(
        key: const ValueKey('journey-result'),
        accent: tone,
        highlighted: true,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                HubIconBox(
                  complete
                      ? Icons.emoji_events_rounded
                      : Icons.check_circle_rounded,
                  color: tone,
                  size: 48,
                  background: tone.withValues(alpha: 0.16),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    complete ? 'Yolculuk tamamlandı!' : 'Aşama tamamlandı!',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Bu dönemin izi',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: tone,
                fontWeight: FontWeight.w800,
              ),
            ),
            // Tasks solved before answers left the app have no local copy: use the server's.
            const SizedBox(height: 8),
            Text(
              game.explanation.isNotEmpty
                  ? game.explanation
                  : '${_rewards.result(game.task.id)['story'] ?? ''}',
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(height: 1.55),
            ),
            if (complete) ...[
              const SizedBox(height: 14),
              Text(
                'Dört görevi çözdün. Oyuncu listesinde yolculuğuna devam edebilirsin.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      if (complete) ...[
        JourneyRewardCard(
          rewards: _rewards,
          journeyId: widget.journeyId,
          chapter: journeyV2Chapters[widget.chapterId]!.number,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: () => Navigator.of(
            context,
          ).push(LinkballRoute(builder: (_) => const JourneyPassportPage())),
          icon: const Icon(Icons.collections_bookmark_outlined),
          label: const Text('Kariyer pasaportum'),
        ),
        const SizedBox(height: 12),
        PitchAction(
          key: const ValueKey('journey-finish'),
          label: 'Oyunculara dön',
          onPressed: game.busy ? null : () => Navigator.of(context).pop(),
        ),
        TextButton(
          onPressed: game.busy ? null : _reset,
          child: const Text('Bu yolculuğu tekrar oyna'),
        ),
      ] else
        PitchAction(
          key: const ValueKey('journey-next'),
          label: 'Sonraki aşama',
          icon: Icons.arrow_forward,
          onPressed: game.busy ? null : game.next,
        ),
    ];
  }
}
