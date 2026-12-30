import 'dart:convert';

import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../controllers/anagram_controller.dart';
import '../models/anagram.dart';
import '../models/player.dart';
import '../services/anagram_store.dart';
import '../services/auth_service.dart';
import '../services/daily_words_service.dart';
import '../services/session_energy_access.dart';
import '../services/warm_up.dart';
import '../theme/ortak_saha_theme.dart';
import '../utils/country_names.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/bot_arena.dart' show ArenaNote;
import '../widgets/energy_sheet.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/player_avatar.dart';
import '../widgets/stadium_backdrop.dart';
import 'daily_words_page.dart';

class AnagramPage extends StatefulWidget {
  const AnagramPage({super.key, this.controller, this.practice = false});
  final AnagramController? controller;
  final bool practice;
  @override
  State<AnagramPage> createState() => _AnagramPageState();
}

class _AnagramPageState extends State<AnagramPage> with WidgetsBindingObserver {
  AnagramController? _game;
  final _answer = TextEditingController();
  final _scroll = ScrollController();
  bool _failed = false, _serverPractice = false;
  int? _shownPlayer;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      WarmUp.functions([
        widget.practice ? 'actAnagramPractice' : 'actDailyWords',
      ]);
    }
    WidgetsBinding.instance.addObserver(this);
    if (widget.practice || widget.controller != null) _boot();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _game?.revalidate();
  }

  Future<void> _boot() async {
    setState(() => _failed = false);
    try {
      AnagramController? game = widget.controller;
      if (game == null) {
        final catalog = await loadAnagramCatalog();
        final user = await AuthService.ensureGuestSignedIn();
        final store = LocalAnagramStore(
          userId: user.uid,
          currentUser: () => AuthService.uid,
        );
        final saved = await store.read();
        final unfinished =
            saved != null &&
            !AnagramSession.fromJson(
              jsonDecode(saved) as Map<String, dynamic>,
              catalog,
            ).finished(catalog);
        final status = await DailyWordsService().load('anagram_practice');
        if (status['legacy'] == false &&
            (!unfinished || status['session'] != null)) {
          if (mounted) setState(() => _serverPractice = true);
          return;
        }
        game = AnagramController(
          catalog: catalog,
          store: store,
          energyAccess: ServerSessionEnergyAccess('anagram'),
        );
      }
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
    final id = _game?.session?.current.playerId;
    if (_shownPlayer != id) {
      _shownPlayer = id;
      _answer.clear();
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _game?.removeListener(_changed);
    if (widget.controller == null) _game?.dispose();
    _answer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _confirm({required bool restart}) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(restart ? 'Yeni seri başlatılsın mı?' : 'Cevabı açalım mı?'),
        content: Text(
          restart
              ? 'Bu serinin yerini yeni 8 futbolcu alacak. Enerji sistemi etkinse yeni seri 1 enerji kullanır; her soru ayrıca ücretlenmez.'
              : 'Bu tur 0 puanla bitecek. Sonraki futbolcuyla devam edebilirsin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(restart ? 'Yeni seri' : 'Cevabı göster'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    FocusScope.of(context).unfocus();
    if (restart) {
      if (widget.controller == null) {
        try {
          final status = await DailyWordsService().load('anagram_practice');
          if (status['legacy'] == false) {
            if (mounted) setState(() => _serverPractice = true);
            return;
          }
        } catch (_) {
          if (mounted) setState(() => _failed = true);
          return;
        }
      }
      _answer.clear();
      await _game?.restart();
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    } else {
      await _game?.reveal();
    }
  }

  void _help() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => MatchdaySheetFrame(
      accentColor: PitchColors.of(ctx).accent,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Harflerden sahaya.',
              style: Theme.of(
                ctx,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 14),
            const Text(
              '8 farklı futbolcu, her turda 3 tahmin. Karışık harfler futbolcunun bilinen adı veya soyadıdır. Harflere dokun veya cevabı yaz; tam adı da kabul edilir.',
            ),
            const SizedBox(height: 10),
            const Text(
              'Türkçe ve aksanlı harfler eşdeğer sayılır: GÜLER → GULER. Boşluk kullanmak zorunda değilsin. Aynı yanlış cevap tekrar hak tüketmez.',
            ),
            const SizedBox(height: 10),
            const Text(
              'Doğru tur 100 puan. Her önceki yanlış −10; İpucu v2 modlarında hafif ipuçları (milliyet, mevki, son harf, bir kulübü) −10, ilk harf −25 puan (çevrimdışı pratikte ülke/mevki −15, ilk harf −25). Karıştırmak ücretsiz. Cevabı açmak veya üç yanlış turu 0 puanla bitirir.',
            ),
            const SizedBox(height: 10),
            const Text(
              'Sorularda süre baskısı yok. Enerji sistemi etkinse 8 soruluk yeni seri 1 enerji kullanır. Aynı hesap ve cihazda 24 saat içinde kaldığın yerden ek enerji harcamadan devam edebilirsin. Seri puanı yalnızca bu oyuna aittir; Link Coin veya lig puanı değildir.',
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hadi çözelim'),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _submit() async {
    final game = _game!;
    final before = game.session!.current.guesses.length;
    FocusScope.of(context).unfocus();
    await game.guess(_answer.text);
    if (mounted && game.ready && game.session!.current.guesses.length > before) {
      setState(_answer.clear);
    }
  }

  Widget _vipActionButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark
              ? PitchColors.vipGlassRaised.withValues(alpha: 0.84)
              : p.surface.withValues(alpha: 0.92),
          border: Border.all(
            color: dark ? Colors.white.withValues(alpha: 0.14) : p.border,
          ),
        ),
        child: IconButton(
          padding: EdgeInsets.zero,
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 20),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    if (_serverPractice) return const DailyWordsPage(mode: 'anagram_practice');
    if (!widget.practice && widget.controller == null) {
      return ManagerVipScaffold(
        variant: StadiumBackdropVariant.hub,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Anagram'),
          bottom: const ManagerAppBarHairline(),
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            children: [
              HubHeroCard(
                accent: p.gold,
                padding: const EdgeInsets.all(18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ArenaJeEmblemBadge(
                      assetPath: kArenaJeModeAnagramAsset,
                      size: 58,
                      accent: p.gold,
                      fallback: HubIconBox(
                        Icons.shuffle_rounded,
                        size: 52,
                        color: p.gold,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Harflerden futbolcuya',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Karışık harfleri doğru sıraya koy. Günlük üçlemeye katıl ya da sekizli pratik yap.',
                            style: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.copyWith(color: p.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              MatchdayVipPanel(
                accentColor: PitchColors.goldBright,
                padding: const EdgeInsets.all(16),
                onTap: () => Navigator.of(context).push(
                  LinkballRoute(
                    builder: (_) => const DailyWordsPage(mode: 'daily_anagram'),
                  ),
                ),
                child: Row(
                  children: [
                    HubIconBox(
                      Icons.today_rounded,
                      color: PitchColors.goldBright,
                      size: 46,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Günün Anagramı',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '3 sabit futbolcu · 0 enerji · Günlük üçleme',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(color: p.muted),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: p.muted),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              MatchdayVipPanel(
                accentColor: p.accent,
                padding: const EdgeInsets.all(16),
                onTap: () => Navigator.of(context).push(
                  LinkballRoute(
                    builder: (_) => const AnagramPage(practice: true),
                  ),
                ),
                child: Row(
                  children: [
                    HubIconBox(
                      Icons.shuffle_rounded,
                      color: p.accent,
                      size: 46,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sekizli Pratik',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '8 futbolcu · Kişisel puan · Doğrudan Coin / XP yok',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(color: p.muted),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: p.muted),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Pratikte enerji sistemi etkinse oturum başına 1 enerji kullanılır. Günlük oyun her zaman ücretsizdir.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
      );
    }

    final game = _game, session = _game?.session;
    return ManagerVipScaffold(
      variant: StadiumBackdropVariant.match,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Anagram'),
        bottom: const ManagerAppBarHairline(),
        actions: [
          if (widget.controller == null)
            _vipActionButton(
              tooltip: 'Oyun enerjin',
              icon: Icons.bolt_rounded,
              onPressed: () => showEnergySheet(context),
            ),
          _vipActionButton(
            tooltip: 'Nasıl oynanır?',
            icon: Icons.help_outline_rounded,
            onPressed: _help,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: session == null || game?.ready != true
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: _failed || game?.message != null
                      ? MatchdayVipPanel(
                          accentColor: p.error,
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                game?.message ??
                                    'Anagram hazırlanamadı. Kaydını yeniden yükleyebilirsin.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 14),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: game?.busy == true
                                    ? null
                                    : () => game == null
                                          ? _boot()
                                          : game.initialize(),
                                child: const Text('Tekrar dene'),
                              ),
                              if (widget.controller == null)
                                TextButton(
                                  onPressed: () => showEnergySheet(context),
                                  child: const Text('Enerji seçenekleri'),
                                ),
                              if (game != null)
                                TextButton(
                                  onPressed: game.busy
                                      ? null
                                      : () => _confirm(restart: true),
                                  child: const Text('Yeni 8 futbolcuyla başla'),
                                ),
                            ],
                          ),
                        )
                      : const CircularProgressIndicator(),
                ),
              )
            : ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  if (game!.busy) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: const LinearProgressIndicator(minHeight: 4),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      HubPill(
                        'TUR ${session.rounds.length} / 8',
                        color: p.accent,
                        background: p.accent.withValues(alpha: 0.14),
                      ),
                      HubPill(
                        '${session.score(game.catalog)} / 800 puan',
                        icon: Icons.stars_rounded,
                        color: p.limeInk,
                        background: p.limeTint,
                      ),
                    ],
                  ),
                  if (session.energy?.confirmed == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '8 soruluk seri açıldı · Bu seride ek enerji harcanmaz.',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: p.muted),
                      ),
                    ),
                  const SizedBox(height: 10),
                  if (game.message != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ArenaNote(
                        key: const ValueKey('anagram-message'),
                        icon: Icons.info_outline_rounded,
                        text: game.message!,
                        color: p.accent,
                      ),
                    ),
                  if (session.finished(game.catalog))
                    _summary(game, session)
                  else
                    ..._round(game, session),
                ],
              ),
      ),
    );
  }

  List<Widget> _round(AnagramController game, AnagramSession session) {
    final r = session.current, player = game.catalog.player(r.playerId);
    final p = PitchColors.of(context), ended = r.ended(player);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return [
      Text(
        ended ? 'Futbolcu ortaya çıktı.' : 'Harfler karıştı. Sıra sende.',
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 4),
      Text(
        ended
            ? 'Bu tur tamamlandı.'
            : '${player.answer.length} harf · Bilinen adı veya soyadı · ${3 - r.guesses.length} hak',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: p.muted),
      ),
      const SizedBox(height: 12),
      if (ended)
        _result(game, r)
      else ...[
        MatchdayVipPanel(
          accentColor: p.accent,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('HARF HAVUZU', style: hubCaps(context, color: p.accent)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 0; i < r.letters.length; i++) _tile(game, r, i),
                ],
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                key: const ValueKey('anagram-shuffle'),
                onPressed: game.busy ? null : game.shuffle,
                icon: const Icon(Icons.shuffle_rounded),
                label: const Text('Yeniden karıştır · Ücretsiz'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('anagram-answer'),
          controller: _answer,
          enabled: !game.busy,
          maxLength: 80,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Cevabın',
            hintText: 'Harfleri seç veya ismi yaz',
            counterText: '',
            filled: true,
            fillColor: dark
                ? PitchColors.vipGlassDeep.withValues(alpha: 0.92)
                : p.surface,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: dark ? Colors.white.withValues(alpha: 0.16) : p.border,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: p.accent, width: 1.5),
            ),
            suffixIcon: IconButton(
              tooltip: 'Cevabı temizle',
              onPressed: game.busy ? null : () => setState(_answer.clear),
              icon: const Icon(Icons.backspace_outlined),
            ),
          ),
        ),
        const SizedBox(height: 12),
        PitchAction(
          key: const ValueKey('anagram-submit'),
          label: 'Cevabı kontrol et',
          icon: Icons.check_rounded,
          onPressed: game.busy ? null : _submit,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('anagram-bio'),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: game.busy || r.bioHint
                  ? null
                  : () => game.hint(letter: false),
              icon: const Icon(Icons.public_rounded),
              label: Text(
                r.bioHint ? 'Oyuncu ipucu açık' : 'Ülke + mevki · −15',
              ),
            ),
            OutlinedButton.icon(
              key: const ValueKey('anagram-letter'),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: game.busy || r.letterHint
                  ? null
                  : () => game.hint(letter: true),
              icon: const Icon(Icons.lightbulb_outline_rounded),
              label: Text(r.letterHint ? 'İlk harf açık' : 'İlk harf · −25'),
            ),
          ],
        ),
        if (r.bioHint || r.letterHint)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: MatchdayVipPanel(
              accentColor: PitchColors.goldBright,
              padding: const EdgeInsets.all(12),
              child: Text(
                [
                  if (r.bioHint)
                    '${countryNameTr(player.country)} · ${player.positionLabel}',
                  if (r.letterHint) 'İlk harf: ${player.answer[0]}',
                ].join('\n'),
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
      ],
      if (r.guesses.isNotEmpty) ...[
        const SizedBox(height: 18),
        MatchdayVipPanel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Denemelerin',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final guess in r.guesses.reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Icon(
                        player.accepts(guess)
                            ? Icons.check_circle_rounded
                            : Icons.close_rounded,
                        color: player.accepts(guess) ? p.success : p.muted,
                        size: 19,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(guess)),
                      Text(
                        player.accepts(guess) ? 'Doğru' : 'Olmadı',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: player.accepts(guess) ? p.success : p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 16),
      if (ended)
        PitchAction(
          key: const ValueKey('anagram-next'),
          label: 'Sonraki futbolcu',
          onPressed: game.busy ? null : game.next,
        )
      else
        TextButton.icon(
          key: const ValueKey('anagram-reveal'),
          onPressed: game.busy ? null : () => _confirm(restart: false),
          icon: const Icon(Icons.flag_outlined),
          label: const Text('Bu turu geç · Cevabı gör'),
        ),
      const SizedBox(height: 8),
      Text(
        session.energy?.confirmed == true
            ? 'Serine 24 saat içinde ücretsiz devam edebilirsin.'
            : 'Süre yok. Seri burada seni bekler.',
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: p.muted),
      ),
    ];
  }

  Widget _tile(AnagramController game, AnagramRound round, int index) {
    final char = round.letters[index];
    final typed = anagramKey(
      _answer.text,
    ).split('').where((c) => c == char).length;
    final occurrence = round.letters
        .substring(0, index + 1)
        .split('')
        .where((c) => c == char)
        .length;
    final used = occurrence <= typed;
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Semantics(
      label: '$char harfi${used ? ', kullanıldı' : ''}',
      child: SizedBox(
        width: 48 * scale,
        height: 52 * scale,
        child: OutlinedButton(
          key: ValueKey('anagram-tile-$index'),
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            backgroundColor: used
                ? (dark
                      ? const Color(0xFF0A141B).withValues(alpha: 0.65)
                      : p.raised)
                : (dark
                      ? const Color(0xFF10222E).withValues(alpha: 0.94)
                      : p.tint),
            foregroundColor: used ? p.muted : (dark ? Colors.white : p.accent),
            side: BorderSide(
              color: used
                  ? (dark ? Colors.white.withValues(alpha: 0.08) : p.border)
                  : p.accent.withValues(alpha: dark ? 0.68 : 0.55),
              width: used ? 1.0 : 1.35,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: game.busy || used || _answer.text.length >= 80
              ? null
              : () => setState(() {
                  final value = _answer.text + char;
                  _answer.value = TextEditingValue(
                    text: value,
                    selection: TextSelection.collapsed(offset: value.length),
                  );
                }),
          child: Text(
            char,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  Widget _result(AnagramController game, AnagramRound r) {
    final p = PitchColors.of(context);
    final player = game.catalog.player(r.playerId);
    final won = r.won(player);
    return MatchdayVipPanel(
      key: const ValueKey('anagram-result'),
      accentColor: won ? p.success : p.error,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PlayerAvatar(
                player: Player.fromJson({
                  'id': player.id,
                  'name': player.name,
                  'countries': [player.country],
                  'position': player.position,
                }),
                size: 64,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      player.name,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${countryNameTr(player.country)} · ${player.positionLabel}',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            player.answer,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: p.accent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            won
                ? 'Çözüldü! +${r.points(player)} puan'
                : 'Bu tur 0 puan. Bir sonraki isimde görüşürüz.',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: won ? p.success : p.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(AnagramController game, AnagramSession session) {
    final p = PitchColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MatchdayVipPanel(
          accentColor: PitchColors.goldBright,
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              HubIconBox(
                Icons.emoji_events_outlined,
                color: PitchColors.goldBright,
                size: 56,
              ),
              const SizedBox(height: 12),
              Text(
                'Seri tamamlandı!',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${session.solved(game.catalog)} / 8 futbolcu · ${session.score(game.catalog)} puan',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: p.accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Yeni bir seri, yeni bir harf oyunu.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final r in session.rounds)
          Builder(
            builder: (_) {
              final pl = game.catalog.player(r.playerId);
              final won = r.won(pl);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: MatchdayVipPanel(
                  accentColor: won ? p.success : null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        won ? Icons.check_circle_rounded : Icons.flag_outlined,
                        color: won ? p.success : p.muted,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pl.name,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            Text(
                              '${pl.answer} · ${r.points(pl)} puan',
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall?.copyWith(color: p.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: 12),
        PitchAction(
          key: const ValueKey('anagram-restart'),
          label: 'Yeni 8 futbolcu',
          onPressed: game.busy ? null : () => _confirm(restart: true),
        ),
      ],
    );
  }
}
