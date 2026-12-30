import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/game_audio.dart';
import '../controllers/vs_bot_controller.dart' show VsBotDifficulty;
import '../controllers/vs_bot_player_auction_controller.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart';
import '../widgets/game_ui.dart';
import '../widgets/hub_ui.dart' show hubAmber;
import '../widgets/player_auction_arena.dart';
import '../widgets/stadium_backdrop.dart';

/// Offline solo Açık Artırma screen powered by local V4 SQLite data and
/// reusing the Option D VIP `PlayerAuction*` arena widgets.
class VsBotPlayerAuctionPage extends StatefulWidget {
  const VsBotPlayerAuctionPage({
    super.key,
    this.controllerFactory,
    this.initialDifficulty = VsBotDifficulty.medium,
  });

  final VsBotPlayerAuctionController Function()? controllerFactory;
  final VsBotDifficulty initialDifficulty;

  @override
  State<VsBotPlayerAuctionPage> createState() => _VsBotPlayerAuctionPageState();
}

class _VsBotPlayerAuctionPageState extends State<VsBotPlayerAuctionPage>
    with WidgetsBindingObserver {
  late final VsBotPlayerAuctionController _c;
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
        VsBotPlayerAuctionController(
          initialDifficulty: widget.initialDifficulty,
        ))
      ..addListener(_onChanged);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground &&
        _c.phase == VsBotAuctionPhase.playing &&
        _c.pausesLeft > 0) {
      _c.pause();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.removeListener(_onChanged);
    _c.dispose();
    super.dispose();
  }

  Future<void> _requestExit() async {
    if (_exitDialog) return;
    _exitDialog = true;
    final wasPlaying = _c.phase == VsBotAuctionPhase.playing;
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
    } else if (wasPlaying && _foreground && _c.phase == VsBotAuctionPhase.paused) {
      _c.resume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final inMatch = _c.isInMatch;
    final subtitle = switch (_c.phase) {
      VsBotAuctionPhase.setup => 'Transfer masası · hesap gerekmez',
      VsBotAuctionPhase.loading => 'Oyuncular hazırlanıyor…',
      VsBotAuctionPhase.paused => 'Oyun duraklatıldı',
      VsBotAuctionPhase.finished => 'Maç sonucu · ${_c.config.label}',
      VsBotAuctionPhase.error => 'Bağlantı / veri hatası',
      VsBotAuctionPhase.playing =>
        '${_c.config.label} · ${_c.lotIndex + 1}/${_c.totalLots}. futbolcu',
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
                      title: 'Açık Artırma',
                      subtitle: subtitle,
                      tag: 'VS BOT',
                      actions: [
                        if (_c.phase == VsBotAuctionPhase.playing)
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
                        VsBotAuctionPhase.setup => _buildSetup(context, p),
                        VsBotAuctionPhase.loading => _buildLoading(context, p),
                        VsBotAuctionPhase.error => _buildError(context, p),
                        VsBotAuctionPhase.paused => _buildPaused(context, p),
                        VsBotAuctionPhase.playing => _buildLive(context, p),
                        VsBotAuctionPhase.finished => _buildFinished(context, p),
                      },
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cfg = _c.config;
    return ListView(
      key: const PageStorageKey('bot-auction-setup'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        ArenaCard(
          glow: PitchColors.goldBright,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              ArenaJeModeIcon(
                assetPath: kArenaJeModePlayerAuctionAsset,
                fallbackIcon: Icons.sell_outlined,
                accent: dark ? PitchColors.goldBright : p.gold,
                size: 56,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TRANSFER MASASI',
                      style: text.labelSmall?.copyWith(
                        color: dark ? PitchColors.goldBright : p.gold,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '20 bütçe · 14 futbolcu',
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'En değerli 5’li kadroyu kur.',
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
              Icons.account_balance_wallet_outlined,
              'İki taraf 20 birim bütçeyle başlar; her boş slot için 1 birim ayrılır.',
            ),
            ArenaQuickRule(
              Icons.visibility_off_outlined,
              'Futbolcuların değer puanı maç sonuna kadar gizli kalır.',
            ),
            ArenaQuickRule(
              Icons.balance_rounded,
              '5’li toplamı yüksek olan kazanır; eşitlikte kalan bütçe belirler.',
            ),
          ],
          detailedRules:
              '14 dengeli futbolcu (4 elit, 5 güçlü, 5 orta) sırayla sahneye gelir. '
              'Her yeni teklif süreyi en az 5 sn’ye tazeler. Rakip 5/5 dolduğunda '
              'istemediğin futbolcuyu geçebilir ya da 1 birime anında alabilirsin. '
              'Maç başına 2 duraklatma hakkın vardır.',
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
                key: ValueKey('bot-auction-level-${d.name}'),
                label: Text(AuctionDifficultyConfig.forDifficulty(d).label),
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
        const PlayerAuctionWaitingTips(),
        const SizedBox(height: 18),
        ArenaPrimaryButton(
          key: const ValueKey('bot-auction-start'),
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
        'Transfer masası hazırlanıyor',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      Text(
        '14 futbolcu ve kulüp verileri yerel veritabanından yükleniyor.',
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
        text: _c.error ?? 'Açık artırma başlatılamadı.',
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

  Widget _buildPaused(BuildContext context, PitchColors p) {
    final snap = _c.roomSnapshot;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        PlayerAuctionScoreboard(
          meName: 'Sen',
          rivalName: VsBotPlayerAuctionController.botName,
          myBudget: _c.myBudget,
          rivalBudget: _c.botBudget,
          mySquad: [
            for (final raw in snap['mySquad'] as List? ?? const [])
              Map<String, dynamic>.from(raw as Map),
          ],
          rivalSquad: [
            for (final raw in snap['rivalSquad'] as List? ?? const [])
              Map<String, dynamic>.from(raw as Map),
          ],
          squadTarget: VsBotPlayerAuctionController.squadTarget,
          lotIndex: _c.lotIndex,
          totalLots: _c.totalLots,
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
                'Bütçen, kadron ve süre korundu. Kalan duraklatma hakkı: ${_c.pausesLeft}/${VsBotPlayerAuctionController.maxPauses}',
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
  }

  Widget _buildLive(BuildContext context, PitchColors p) {
    final snap = _c.roomSnapshot;
    return ListView(
      key: const PageStorageKey('bot-auction-live'),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
      children: [
        PlayerAuctionScoreboard(
          meName: 'Sen',
          rivalName: VsBotPlayerAuctionController.botName,
          myBudget: _c.myBudget,
          rivalBudget: _c.botBudget,
          mySquad: [
            for (final raw in snap['mySquad'] as List? ?? const [])
              Map<String, dynamic>.from(raw as Map),
          ],
          rivalSquad: [
            for (final raw in snap['rivalSquad'] as List? ?? const [])
              Map<String, dynamic>.from(raw as Map),
          ],
          squadTarget: VsBotPlayerAuctionController.squadTarget,
          lotIndex: _c.lotIndex,
          totalLots: _c.totalLots,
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
              key: const ValueKey('bot-auction-pauses'),
              dot: _c.pausesLeft > 0 ? PitchColors.lime : p.error,
              child: Text(
                'Duraklatma ${_c.pausesLeft}/${VsBotPlayerAuctionController.maxPauses}',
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
        PlayerAuctionArena(
          room: snap,
          myUid: VsBotPlayerAuctionController.userUid,
          rivalName: VsBotPlayerAuctionController.botName,
          secondsLeft: _c.secondsLeft,
          busy: false,
          connected: true,
          onBid: (amount) {
            AppFeedback.selection();
            _c.placeBid(amount);
          },
          onPass: () {
            AppFeedback.selection();
            _c.passLot();
          },
        ),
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
    final won = winner == VsBotPlayerAuctionController.userUid;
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
    return ListView(
      key: const PageStorageKey('bot-auction-result'),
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
              const SizedBox(height: 10),
              Text(
                'Sen: ${_c.myTotalValue} puan (kalan ${_c.myBudget}) · '
                '${VsBotPlayerAuctionController.botName}: ${_c.botTotalValue} puan (kalan ${_c.botBudget})',
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        PlayerAuctionRecap(
          myName: 'Sen',
          rivalName: VsBotPlayerAuctionController.botName,
          mySquad: [
            for (final raw in snap['mySquad'] as List? ?? const [])
              Map<String, dynamic>.from(raw as Map),
          ],
          rivalSquad: [
            for (final raw in snap['rivalSquad'] as List? ?? const [])
              Map<String, dynamic>.from(raw as Map),
          ],
          myTotalValue: _c.myTotalValue,
          rivalTotalValue: _c.botTotalValue,
          myBudget: _c.myBudget,
          rivalBudget: _c.botBudget,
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
