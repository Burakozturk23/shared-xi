import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/game_audio.dart';
import '../controllers/vs_bot_controller.dart' show VsBotDifficulty;
import '../controllers/vs_bot_letter_duel_controller.dart';
import '../services/bot_duel_data_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart';
import '../widgets/club_race_arena.dart';
import '../widgets/game_ui.dart';
import '../widgets/hub_ui.dart' show hubAmber;
import '../widgets/letter_duel_arena.dart';
import '../widgets/stadium_backdrop.dart';

/// Offline solo Harf Düellosu screen powered by local V4 SQLite data and
/// reusing the Option D VIP `LetterDuel*` arena widgets + `ClubRaceInputBar`.
class VsBotLetterDuelPage extends StatefulWidget {
  const VsBotLetterDuelPage({
    super.key,
    this.controllerFactory,
    this.initialDifficulty = VsBotDifficulty.medium,
  });

  final VsBotLetterDuelController Function()? controllerFactory;
  final VsBotDifficulty initialDifficulty;

  @override
  State<VsBotLetterDuelPage> createState() => _VsBotLetterDuelPageState();
}

class _VsBotLetterDuelPageState extends State<VsBotLetterDuelPage>
    with WidgetsBindingObserver {
  late final VsBotLetterDuelController _c;
  final TextEditingController _query = TextEditingController();
  Timer? _searchDebounce;
  List<BotLetterPlayer> _results = const [];
  bool _searching = false;
  bool _noMatch = false;
  int _searchEpoch = 0;

  String _lastSubPhase = '';
  int _lastRound = -1;
  bool _allowExit = false;
  bool _exitDialog = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _c = (widget.controllerFactory?.call() ??
        VsBotLetterDuelController(
          initialDifficulty: widget.initialDifficulty,
        ))
      ..addListener(_onChanged);
  }

  void _onChanged() {
    if (!mounted) return;
    if (_c.subPhase != _lastSubPhase || _c.round != _lastRound) {
      _lastSubPhase = _c.subPhase;
      _lastRound = _c.round;
      _clearSearch();
    }
    setState(() {});
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchEpoch++;
    _query.clear();
    _results = const [];
    _searching = false;
    _noMatch = false;
  }

  void _onQueryChanged(String raw) {
    _searchDebounce?.cancel();
    final trimmed = raw.trim();
    if (trimmed.length < 2) {
      _searchEpoch++;
      setState(() {
        _results = const [];
        _searching = false;
        _noMatch = false;
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 120), () {
      unawaited(_runSearch(trimmed));
    });
  }

  Future<void> _runSearch(String q) async {
    final epoch = ++_searchEpoch;
    setState(() {
      _searching = true;
      _noMatch = false;
    });
    try {
      final rows = await _c.searchPlayers(q);
      if (!mounted || epoch != _searchEpoch) return;
      setState(() {
        _results = rows;
        _searching = false;
        _noMatch = rows.isEmpty;
      });
    } catch (_) {
      if (!mounted || epoch != _searchEpoch) return;
      setState(() {
        _results = const [];
        _searching = false;
        _noMatch = true;
      });
    }
  }

  Future<void> _onPickResult(Map<String, dynamic> row) async {
    final id = int.tryParse('${row['id']}');
    if (id == null) return;
    BotLetterPlayer? target;
    for (final p in _results) {
      if (p.id == id) {
        target = p;
        break;
      }
    }
    if (target == null) return;
    AppFeedback.selection();
    final ok = await _c.submitPlayer(target);
    if (ok && mounted) {
      _clearSearch();
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground &&
        _c.phase == VsBotLetterPhase.playing &&
        _c.pausesLeft > 0) {
      _c.pause();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchDebounce?.cancel();
    _query.dispose();
    _c.removeListener(_onChanged);
    _c.dispose();
    super.dispose();
  }

  Future<void> _requestExit() async {
    if (_exitDialog) return;
    _exitDialog = true;
    final wasPlaying = _c.phase == VsBotLetterPhase.playing;
    if (wasPlaying) _c.pause();
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Maçtan çıkılsın mı?'),
        content: const Text('Bu maçın ilerlemesi kaybolur.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Maça dön'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Maçtan çık'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    _exitDialog = false;
    if (leave == true) {
      setState(() => _allowExit = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    } else if (wasPlaying && _foreground && _c.phase == VsBotLetterPhase.paused) {
      _c.resume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final inMatch = _c.isInMatch;
    final subtitle = switch (_c.phase) {
      VsBotLetterPhase.setup => 'Baş harf düellosu · hesap gerekmez',
      VsBotLetterPhase.loading => 'Tahta hazırlanıyor…',
      VsBotLetterPhase.paused => 'Oyun duraklatıldı',
      VsBotLetterPhase.finished => 'Maç sonucu · ${_c.config.label}',
      VsBotLetterPhase.error => 'Bağlantı / veri hatası',
      VsBotLetterPhase.playing =>
        '${_c.config.label} · ${_c.round + 1}. el',
    };

    return PopScope(
      canPop: _allowExit || !inMatch,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestExit());
      },
      child: MusicScene(
        track: MusicTrack.competitive,
        quiet: !inMatch,
        child: StadiumBackdrop(
          variant: StadiumBackdropVariant.match,
          showPitchLines: false,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: GameContent(
                child: Column(
                  children: [
                    ArenaHeader(
                      title: 'Harf Düellosu',
                      subtitle: subtitle,
                      tag: 'VS BOT',
                      actions: [
                        if (_c.phase == VsBotLetterPhase.playing)
                          ArenaIconButton(
                            icon: Icons.pause_rounded,
                            tooltip: 'Duraklat · ${_c.pausesLeft} hak',
                            size: 40,
                            onPressed: _c.pausesLeft > 0
                                ? () {
                                    AppFeedback.selection();
                                    _c.pause();
                                  }
                                : null,
                          ),
                      ],
                    ),
                    Expanded(
                      child: switch (_c.phase) {
                        VsBotLetterPhase.setup => _buildSetup(context, p),
                        VsBotLetterPhase.loading => _buildLoading(context, p),
                        VsBotLetterPhase.error => _buildError(context, p),
                        VsBotLetterPhase.paused => _buildPaused(context, p),
                        VsBotLetterPhase.playing => _buildLive(context, p),
                        VsBotLetterPhase.finished => _buildFinished(context, p),
                      },
                    ),
                    if (_c.phase == VsBotLetterPhase.playing &&
                        _c.subPhase == 'guess')
                      ClubRaceInputBar(
                        controller: _query,
                        onChanged: _onQueryChanged,
                        onSubmitted: (val) => unawaited(_runSearch(val.trim())),
                        results: [
                          for (final r in _results) r.toCardMap(),
                        ],
                        onPick: (row) => unawaited(_onPickResult(row)),
                        onSend: () {},
                        selected: null,
                        searching: _searching,
                        noMatch: _noMatch,
                        lockSeconds: 0,
                        outOfWrong: false,
                        sending: false,
                        showSend: false,
                        blocked: _c.secondsLeft <= 0
                            ? 'Bu elin süresi doldu'
                            : null,
                        label: 'Futbolcu ara',
                        hint: 'En az 2 harf; öneriye dokun, gitsin',
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSetup(BuildContext context, PitchColors p) {
    final text = Theme.of(context).textTheme;
    final cfg = _c.config;
    return ListView(
      key: const PageStorageKey('bot-letter-setup'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        ArenaCard(
          glow: p.accent,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              ArenaJeModeIcon(
                assetPath: kArenaJeModeLetterDuelAsset,
                fallbackIcon: Icons.spellcheck_rounded,
                accent: p.accent,
                size: 56,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BAŞ HARF KESİŞİMİ',
                      style: text.labelSmall?.copyWith(
                        color: p.accent,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'İlk 3 eli alan kazanır',
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '6 harflik gizli tahta · maks. 7 tur',
                      style: text.bodySmall?.copyWith(color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const ArenaPreMatchSummaryCard(
          bullets: [
            ArenaQuickRule(
              Icons.visibility_off_outlined,
              'Her el 6 harflik tahtandan gizli bir harf seçip kilitlersin.',
            ),
            ArenaQuickRule(
              Icons.bolt_rounded,
              'İki harf açılınca ad-soyadı bu harflerle başlayan ilk futbolcuyu gönder.',
            ),
            ArenaQuickRule(
              Icons.translate_rounded,
              'Türkçe harfler temel harfle eşleşir; aynı futbolcu tekrar kullanılamaz.',
            ),
          ],
          detailedRules:
              'Tek kelimelik yıldızların doğrulanmış 2+ kelimelik adları da kabul edilir '
              '(örn. Alisson Becker). Yanlış denemede elenmezsin; süre dolarsa el berabere '
              'biter ve 2 örnek cevap gösterilir. Maç başına 2 duraklatma hakkın vardır.',
        ),
        const SizedBox(height: 14),
        Text(
          'Bot zorluğu',
          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in VsBotDifficulty.values)
              ChoiceChip(
                key: ValueKey('bot-letter-level-${d.name}'),
                label: Text(LetterDifficultyConfig.forDifficulty(d).label),
                selected: _c.difficulty == d,
                onSelected: (_) {
                  AppFeedback.selection();
                  _c.setDifficulty(d);
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        ArenaNote(
          icon: Icons.smart_toy_outlined,
          color: p.accent,
          text: cfg.summary,
        ),
        const SizedBox(height: 12),
        const LetterDuelWaitingTips(),
        const SizedBox(height: 18),
        ArenaPrimaryButton(
          key: const ValueKey('bot-letter-start'),
          label: 'Maça Başla',
          icon: Icons.play_arrow_rounded,
          onPressed: () {
            AppFeedback.selection();
            unawaited(_c.startMatch());
          },
        ),
      ],
    );
  }

  Widget _buildLoading(BuildContext context, PitchColors p) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const SizedBox(height: 36),
      const Center(child: CircularProgressIndicator()),
      const SizedBox(height: 20),
      Text(
        'Harf tahtası hazırlanıyor',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      Text(
        'Yerel futbolcu havuzundan geçerli kesişimler seçiliyor.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.muted),
      ),
    ],
  );

  Widget _buildError(BuildContext context, PitchColors p) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      ArenaNote(
        icon: Icons.error_outline_rounded,
        color: p.error,
        text: _c.error ?? 'Harf düellosu başlatılamadı.',
      ),
      const SizedBox(height: 16),
      ArenaPrimaryButton(
        label: 'Tekrar dene',
        icon: Icons.refresh_rounded,
        onPressed: () => unawaited(_c.startMatch()),
      ),
      const SizedBox(height: 10),
      ArenaSecondaryButton(
        label: 'Geri dön',
        icon: Icons.arrow_back_rounded,
        onPressed: _c.resetToSetup,
      ),
    ],
  );

  Widget _buildPaused(BuildContext context, PitchColors p) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
    children: [
      LetterDuelScoreboard(
        meName: 'Sen',
        rivalName: VsBotLetterDuelController.botName,
        myScore: _c.myScore,
        rivalScore: _c.botScore,
        targetWins: VsBotLetterDuelController.targetWins,
        round: _c.round,
        phase: _c.subPhase,
        secondsLeft: _c.secondsLeft,
        totalSeconds: _c.totalSeconds,
        rivalTag: 'BOT',
      ),
      const SizedBox(height: 16),
      ArenaCard(
        glow: p.accent,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.pause_circle_outline_rounded, size: 42, color: p.accent),
            const SizedBox(height: 10),
            Text(
              'Oyun duraklatıldı',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Skor, tahtan ve süre korundu. Kalan duraklatma hakkı: ${_c.pausesLeft}/${VsBotLetterDuelController.maxPauses}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: p.muted,
              ),
            ),
            const SizedBox(height: 16),
            ArenaPrimaryButton(
              label: 'Devam et',
              icon: Icons.play_arrow_rounded,
              onPressed: _foreground
                  ? () {
                      AppFeedback.selection();
                      _c.resume();
                    }
                  : null,
            ),
            const SizedBox(height: 10),
            ArenaSecondaryButton(
              label: 'Maçtan çık',
              icon: Icons.logout_rounded,
              color: p.error,
              onPressed: _requestExit,
            ),
          ],
        ),
      ),
    ],
  );

  Widget _buildLive(BuildContext context, PitchColors p) {
    final snap = _c.roomSnapshot;
    return ListView(
      key: const PageStorageKey('bot-letter-live'),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
      children: [
        LetterDuelScoreboard(
          meName: 'Sen',
          rivalName: VsBotLetterDuelController.botName,
          myScore: _c.myScore,
          rivalScore: _c.botScore,
          targetWins: VsBotLetterDuelController.targetWins,
          round: _c.round,
          phase: _c.subPhase,
          secondsLeft: _c.secondsLeft,
          totalSeconds: _c.totalSeconds,
          rivalTag: 'BOT',
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ArenaPill(
              color: p.accent,
              child: Text(_c.config.label),
            ),
            ArenaPill(
              key: const ValueKey('bot-letter-pauses'),
              dot: _c.pausesLeft > 0 ? PitchColors.lime : p.error,
              child: Text(
                'Duraklatma ${_c.pausesLeft}/${VsBotLetterDuelController.maxPauses}',
              ),
            ),
          ],
        ),
        ArenaLiveTicker(
          message: _c.feedback ?? _c.liveNotice,
          tone: _c.feedback != null ? p.error : hubAmber(context),
          icon: _c.feedback != null
              ? Icons.info_outline_rounded
              : Icons.bolt_rounded,
        ),
        const SizedBox(height: 10),
        LetterDuelArena(
          room: snap,
          myUid: VsBotLetterDuelController.userUid,
          rivalName: VsBotLetterDuelController.botName,
          busy: false,
          connected: true,
          onPickLetter: (letter) {
            AppFeedback.selection();
            _c.pickLetter(letter);
          },
        ),
        if (_c.subPhase == 'reveal') ...[
          const SizedBox(height: 12),
          ArenaSecondaryButton(
            label: 'Sıradaki El',
            icon: Icons.skip_next_rounded,
            onPressed: _c.skipReveal,
          ),
        ],
        const SizedBox(height: 12),
        ArenaSecondaryButton(
          label: 'Maçtan çık',
          icon: Icons.logout_rounded,
          color: p.error,
          onPressed: _requestExit,
        ),
      ],
    );
  }

  Widget _buildFinished(BuildContext context, PitchColors p) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final snap = _c.roomSnapshot;
    final winner = _c.winnerUid;
    final won = winner == VsBotLetterDuelController.userUid;
    final draw = winner == null;
    final tone = draw
        ? p.accent
        : won
        ? (dark ? PitchColors.lime : p.limeInk)
        : hubAmber(context);
    final headline = draw
        ? 'Berabere!'
        : won
        ? 'Kazandın!'
        : 'Bot Kazandı';
    final rounds = [
      for (final raw in snap['rounds'] as List? ?? const [])
        Map<String, dynamic>.from(raw as Map),
    ];
    return ListView(
      key: const PageStorageKey('bot-letter-result'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        ArenaCard(
          glow: tone,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'MAÇ SONUCU · ${_c.config.label.toUpperCase()}',
                textAlign: TextAlign.center,
                style: text.labelSmall?.copyWith(
                  color: tone,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                headline,
                textAlign: TextAlign.center,
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: tone,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Sen ${_c.myScore} – ${_c.botScore} ${VsBotLetterDuelController.botName}',
                textAlign: TextAlign.center,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (_c.tieBreakReason != null) ...[
                const SizedBox(height: 6),
                Text(
                  _c.tieBreakReason!,
                  textAlign: TextAlign.center,
                  style: text.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        LetterDuelRecap(
          rounds: rounds,
          myUid: VsBotLetterDuelController.userUid,
          rivalName: VsBotLetterDuelController.botName,
        ),
        const SizedBox(height: 18),
        ArenaPrimaryButton(
          label: 'Yeni maç',
          icon: Icons.replay_rounded,
          onPressed: () {
            AppFeedback.selection();
            unawaited(_c.startMatch());
          },
        ),
        const SizedBox(height: 10),
        ArenaSecondaryButton(
          label: 'Zorluk değiştir',
          icon: Icons.tune_rounded,
          onPressed: _c.resetToSetup,
        ),
      ],
    );
  }
}
