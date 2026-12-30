import 'dart:async';

import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../models/history_record.dart';
import '../services/history/history_repository.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/hub_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/story_archive_ui.dart';

class HistoryArchiveButton extends StatelessWidget {
  const HistoryArchiveButton({super.key, this.scope = HistoryScope.all});
  final HistoryScope scope;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Maç ve kadro arşivi',
    icon: const Icon(Icons.history),
    onPressed: () => Navigator.of(context).push(
      LinkballRoute<void>(
        builder: (_) => HistoryArchivePage(initialScope: scope),
      ),
    ),
  );
}

AppBar _vipAppBar(String title, {List<Widget>? actions}) => AppBar(
  backgroundColor: Colors.transparent,
  surfaceTintColor: Colors.transparent,
  elevation: 0,
  scrolledUnderElevation: 0,
  title: Text(title),
  actions: actions,
);

class HistoryArchivePage extends StatefulWidget {
  const HistoryArchivePage({
    super.key,
    this.initialScope = HistoryScope.all,
    this.repository,
  });
  final HistoryScope initialScope;
  final HistoryRepository? repository;
  @override
  State<HistoryArchivePage> createState() => _HistoryArchivePageState();
}

class _HistoryArchivePageState extends State<HistoryArchivePage> {
  late final HistoryRepository _repository =
      widget.repository ?? SqliteHistoryRepository.instance;
  late HistoryScope _scope = widget.initialScope;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final List<HistoryRecord> _records = [];
  Timer? _debounce;
  bool _squads = false, _loading = true, _more = true, _error = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = false;
      if (reset) {
        _records.clear();
        _more = true;
      }
    });
    if (reset && _scroll.hasClients) _scroll.jumpTo(0);
    try {
      final records = await _repository.browse(
        squads: _squads,
        scope: _scope,
        query: _search.text,
        offset: _records.length,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _records.addAll(records);
        _more = records.length == SqliteHistoryRepository.pageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  void _changed() {
    _debounce?.cancel();
    ++_generation; // A pending request must not publish results for old input.
    setState(() {
      _records.clear();
      _loading = true;
      _error = false;
    });
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _load(reset: true),
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final amber = hubAmber(context);
    return StadiumBackdrop(
      variant: StadiumBackdropVariant.hub,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: _vipAppBar(
          'Futbol arşivi',
          actions: [
            IconButton(
              tooltip: 'Seçili 37 maç',
              icon: const Icon(Icons.bookmarks_outlined),
              onPressed: () => Navigator.of(context).push(
                LinkballRoute<void>(
                  builder: (_) => HistorySelectionPage(repository: _repository),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: StoryGlassPanel(
                  accent: amber,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  borderRadius: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _search,
                        onChanged: (_) => _changed(),
                        decoration: InputDecoration(
                          labelText: 'Takım, turnuva veya sezon ara',
                          prefixIcon: Icon(Icons.search, color: amber),
                          suffixIcon: IconButton(
                            tooltip: 'Aramayı temizle',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _search.clear();
                              _changed();
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<HistoryScope>(
                        initialValue: _scope,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Kapsam'),
                        items: [
                          const DropdownMenuItem(
                            value: HistoryScope.all,
                            child: Text('Tüm arşiv'),
                          ),
                          DropdownMenuItem(
                            value: HistoryScope.championsLeague,
                            child: Text(
                              _squads ? 'Kulüp kadroları' : 'Şampiyonlar Ligi',
                            ),
                          ),
                          const DropdownMenuItem(
                            value: HistoryScope.international,
                            child: Text('Millî takımlar'),
                          ),
                        ],
                        onChanged: (scope) {
                          if (scope == null) return;
                          _debounce?.cancel();
                          _scope = scope;
                          _load(reset: true);
                        },
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: const Text('Maçlar'),
                            selected: !_squads,
                            onSelected: (_) {
                              _debounce?.cancel();
                              _squads = false;
                              _load(reset: true);
                            },
                          ),
                          ChoiceChip(
                            label: const Text('Sezon kadroları'),
                            selected: _squads,
                            onSelected: (_) {
                              _debounce?.cancel();
                              _squads = true;
                              _load(reset: true);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: _records.length + 2,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          _squads
                              ? 'Sezon ve turnuva kadrolarıdır. Maçın ilk 11’ini göstermez.'
                              : 'Tarihsel sonuçlar ve mevcut gol kayıtları. Bazı maçlarda ayrıntılar eksiktir.',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: p.muted),
                        ),
                      );
                    }
                    if (index == _records.length + 1) {
                      if (_loading) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (_error) {
                        return StoryGlassPanel(
                          accent: p.error,
                          child: Column(
                            children: [
                              const Text(
                                'Arşiv açılamadı. Mobil uygulamada yeniden deneyebilirsin.',
                                textAlign: TextAlign.center,
                              ),
                              TextButton(
                                onPressed: () =>
                                    _load(reset: _records.isEmpty),
                                child: const Text('Yeniden dene'),
                              ),
                            ],
                          ),
                        );
                      }
                      if (_records.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('Bu aramada kayıt bulunamadı.'),
                        );
                      }
                      if (_more) {
                        return TextButton(
                          onPressed: () => _load(reset: false),
                          child: const Text('Daha fazla göster'),
                        );
                      }
                      return const SizedBox(height: 24);
                    }
                    final record = _records[index - 1];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: StoryGlassPanel(
                        padding: EdgeInsets.zero,
                        borderRadius: 16,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          title: Text(
                            record.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            _squads
                                ? record.text('context')
                                : '${record.text('date')} · ${record.text('competition')}\n${record.score}${record.conflicted ? ' · Kaynaklar çelişiyor' : ''}',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: amber,
                          ),
                          onTap: () => Navigator.of(context).push(
                            LinkballRoute<void>(
                              builder: (_) => HistoryDetailPage(
                                id: record.id,
                                squads: _squads,
                                repository: _repository,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HistoryDetailPage extends StatefulWidget {
  const HistoryDetailPage({
    super.key,
    required this.id,
    required this.squads,
    required this.repository,
    this.selection = false,
  });
  final String id;
  final bool squads;
  final HistoryRepository repository;
  final bool selection;
  @override
  State<HistoryDetailPage> createState() => _HistoryDetailPageState();
}

class _HistoryDetailPageState extends State<HistoryDetailPage> {
  late Future<HistoryDetail> _future = _fetch();

  Future<HistoryDetail> _fetch() => widget.selection
      ? widget.repository.selectionDetail(widget.id)
      : widget.repository.detail(widget.id, squads: widget.squads);

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final amber = hubAmber(context);
    final gold = dark ? PitchColors.goldBright : amber;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: p.muted, height: 1.45);

    return StadiumBackdrop(
      variant: StadiumBackdropVariant.hub,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: _vipAppBar(widget.squads ? 'Sezon kadrosu' : 'Maç kaydı'),
        body: FutureBuilder<HistoryDetail>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: StoryGlassPanel(
                    accent: p.error,
                    child: TextButton(
                      onPressed: () => setState(() => _future = _fetch()),
                      child: const Text('Kayıt açılamadı. Yeniden dene'),
                    ),
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final detail = snapshot.data!;
            final record = detail.record;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.selection) ...[
                  StoryGlassPanel(
                    accent: amber,
                    highlighted: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.title,
                          style: text.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${record.text('date')} · ${record.text('status') == 'independent_result' ? 'Arşiv sonucu mevcut' : 'Yalnızca katalog kaydı'}',
                          style: text.bodyMedium?.copyWith(
                            color: amber,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'StatsBomb ilk 11 kaydı. Oyuncu adları kaynakta geçtiği biçimde korunur; mevcut oyuncu kimliklerine otomatik eşleştirme yapılmaz.',
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                  _lineupSection(context, detail.lineups),
                ] else if (widget.squads) ...[
                  StoryGlassPanel(
                    accent: amber,
                    highlighted: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.title,
                          style: text.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(record.text('context')),
                        const SizedBox(height: 10),
                        Text(
                          'Bu liste sezon veya turnuva kadrosudur; ilk 11, forma giyme ya da güncel transfer bilgisi olarak kullanılamaz.',
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                  for (final status in ['listed', 'past']) ...[
                    const SizedBox(height: 16),
                    StoryGlassPanel(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status == 'listed'
                                ? 'Kadrodaki oyuncular'
                                : 'Kaynakta eski oyuncular',
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          for (final player in detail.players.where(
                            (pl) => pl.text('status') == status,
                          ))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '${player.text('shirt')}  ${player.text('name')}'
                                    .trim(),
                              ),
                              subtitle: Text(
                                [
                                  [
                                    player.text('nationality'),
                                    player.text('position'),
                                    player.text('birth_date_text'),
                                  ].where((x) => x.isNotEmpty).join(' · '),
                                  if (player.text('related_club').isNotEmpty)
                                    '${_relation(player.text('relation'))}: ${player.text('related_club')}',
                                ].where((x) => x.isNotEmpty).join('\n'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ] else ...[
                  StoryGlassPanel(
                    accent: gold,
                    highlighted: true,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.title,
                          style: text.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${record.text('date')} · ${record.text('competition')}',
                          style: text.bodyMedium?.copyWith(
                            color: amber,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            record.score,
                            style: text.headlineLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: gold,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          record.text('score_basis') == 'including_extra_time'
                              ? 'Sonuç uzatma dâhil, penaltı serisi hariçtir.'
                              : record.text('score_basis') == '90_minutes'
                              ? 'Normal süre sonucu'
                              : 'Kaynağın maç sonucu; normal süre / uzatma ayrımı belirtilmemiş olabilir.',
                          style: muted,
                        ),
                        if (record.has('ht_home'))
                          Text(
                            'İlk yarı: ${record.number('ht_home')}–${record.number('ht_away')}',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        if (record.has('et_home'))
                          Text(
                            'Uzatma sonu: ${record.number('et_home')}–${record.number('et_away')}',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        if (record.has('pen_home'))
                          Text(
                            'Penaltı serisi: ${record.number('pen_home')}–${record.number('pen_away')}',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        if (record.has('shootout_winner'))
                          Text(
                            'Penaltı galibi: ${record.text('shootout_winner')}',
                          ),
                        if (record.conflicted)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              'Kaynakların sonuçları çelişiyor. Bu maç otomatik soru üretimi için uygun değildir.',
                              style: text.bodySmall?.copyWith(color: p.error),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  StoryGlassPanel(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Gol kayıtları',
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (detail.goals.isEmpty)
                          Text(
                            'Bu maç için gol ayrıntısı sağlanmamış.',
                            style: muted,
                          )
                        else if (record.number('goals_complete') != 1)
                          Text(
                            'Gol listesi eksik olabilir; sonuçla tam olarak doğrulanamadı.',
                            style: muted,
                          ),
                        for (final goal in detail.goals)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.sports_soccer, color: amber),
                            title: Text(goal.text('scorer')),
                            subtitle: Text(
                              '${goal.text('team')} · ${goal.has('minute') ? "${goal.text('minute')}′" : 'Dakika bilinmiyor'}${goal.number('own_goal') == 1 ? ' · Kendi kalesine' : ''}${goal.number('penalty') == 1 ? ' · Penaltı' : ''}',
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (detail.lineups.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Bu maç için StatsBomb ilk 11 dosyası sağlanmamış.',
                        style: muted,
                      ),
                    ),
                  if (detail.lineups.isNotEmpty)
                    _lineupSection(context, detail.lineups),
                ],
                const SizedBox(height: 16),
                StoryGlassPanel(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kaynaklar',
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      for (final source in detail.sources)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: SelectableText(
                            '${source.text('name')} · ${source.text('license')}\n${source.text('url')}',
                            style: muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _relation(String relation) => switch (relation) {
    'Previous Club' => 'Önceki kulüp',
    'New Club' => 'Sonraki kulüp',
    'Current Club' => 'Kaydın kulübü',
    _ => 'Kulüp',
  };

  Widget _lineupSection(BuildContext context, List<HistoryRecord> lineups) {
    final p = PitchColors.of(context);
    final amber = hubAmber(context);
    if (lineups.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 16),
        child: Text('İlk 11 kaydı bulunmuyor.'),
      );
    }
    final teams = <String>{for (final row in lineups) row.text('team_name')};
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: StoryGlassPanel(
        accent: amber,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'İlk 11',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            for (final team in teams) ...[
              const SizedBox(height: 12),
              Text(
                team,
                style: TextStyle(fontWeight: FontWeight.bold, color: amber),
              ),
              for (final player in lineups.where(
                (pl) => pl.text('team_name') == team && pl.number('starter') == 1,
              ))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Text(
                    player.text('jersey_number'),
                    style: TextStyle(
                      color: p.muted,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  title: Text(player.text('player_name')),
                  subtitle: Text(
                    [
                      player.text('position'),
                      player.text('country'),
                    ].where((x) => x.isNotEmpty).join(' · '),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class HistorySelectionPage extends StatefulWidget {
  const HistorySelectionPage({super.key, required this.repository});
  final HistoryRepository repository;
  @override
  State<HistorySelectionPage> createState() => _HistorySelectionPageState();
}

class _HistorySelectionPageState extends State<HistorySelectionPage> {
  late Future<List<HistoryRecord>> _future = widget.repository.selections();
  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final amber = hubAmber(context);
    return StadiumBackdrop(
      variant: StadiumBackdropVariant.hub,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: _vipAppBar('Seçili 37 maç'),
        body: FutureBuilder<List<HistoryRecord>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(
                    () => _future = widget.repository.selections(),
                  ),
                  child: const Text('Yeniden dene'),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: StoryGlassPanel(
                    accent: amber,
                    padding: const EdgeInsets.all(14),
                    borderRadius: 16,
                    child: Text(
                      'StatsBomb seçkisindeki maçlar. Yedi maç için kaynak ilk 11 dosyası da mevcut; diğer maçlarda yalnızca katalog veya bağımsız sonuç gösterilir.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: p.muted,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
                for (final record in snapshot.data!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: StoryGlassPanel(
                      padding: EdgeInsets.zero,
                      borderRadius: 16,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        title: Text(
                          record.text('title'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${record.text('date')} · ${record.has('match_id') ? 'Arşiv sonucu mevcut' : 'Yalnızca katalog kaydı'} · ${record.number('lineup_entries') > 0 ? '${record.number('lineup_entries')} kadro kaydı' : 'İlk 11 yok'}',
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: amber,
                        ),
                        onTap: () => Navigator.of(context).push(
                          LinkballRoute<void>(
                            builder: (_) => HistoryDetailPage(
                              id: record.id,
                              squads: false,
                              selection: true,
                              repository: widget.repository,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
