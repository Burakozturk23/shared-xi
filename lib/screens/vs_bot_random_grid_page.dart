import 'supported_grid_page.dart';
import 'package:flutter/material.dart';

import 'dart:async';

import '../app/route_appearance.dart';
import '../controllers/vs_bot_controller.dart';
import '../controllers/vs_bot_random_grid_controller.dart';
import '../models/club.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/grid_player_identity.dart';

/// Bot'a karşı rastgele grid — sheet yok, sayfa içi input.
class _LegacyVsBotRandomGridPage extends StatefulWidget {
  const _LegacyVsBotRandomGridPage({this.controllerFactory});
  final VsBotRandomGridController Function()? controllerFactory;

  @override
  State<_LegacyVsBotRandomGridPage> createState() => __LegacyVsBotRandomGridPageState();
}

class __LegacyVsBotRandomGridPageState extends State<_LegacyVsBotRandomGridPage> {
  late final VsBotRandomGridController _c;
  final TextEditingController _pendingNameCtrl = TextEditingController();
  final TextEditingController _cellNameCtrl = TextEditingController();
  final FocusNode _pendingFocus = FocusNode();
  final FocusNode _cellFocus = FocusNode();

  int? _selectedCell;
  int? _pendingAnchor;
  Club? _pendingA;
  Club? _pendingB;
  bool _allowExit = false;
  bool _exitDialog = false;

  @override
  void initState() {
    super.initState();
    _c = (widget.controllerFactory?.call() ?? VsBotRandomGridController())..addListener(_onChanged);
    _c.initialize();
  }

  void _onChanged() {
    if (!mounted) return;
    if (_c.turn != VsBotRandomTurn.user) {
      _selectedCell = null;
      _pendingAnchor = null;
      _pendingA = null;
      _pendingB = null;
      _cellNameCtrl.clear();
      _pendingNameCtrl.clear();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_onChanged);
    _c.dispose();
    _pendingNameCtrl.dispose();
    _cellNameCtrl.dispose();
    _pendingFocus.dispose();
    _cellFocus.dispose();
    super.dispose();
  }

  void _selectCell(int index) {
    if (_c.turn != VsBotRandomTurn.user) return;
    if (_c.owners[index] != 0) return;
    final row = _c.puzzle.rowClubs[index ~/ 3];
    final col = _c.puzzle.colClubs[index % 3];
    if (row == null || col == null) return;

    setState(() {
      _selectedCell = index;
      _pendingAnchor = null;
      _cellNameCtrl.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cellFocus.requestFocus();
    });
  }

  void _submitCell() {
    final index = _selectedCell;
    if (index == null) return;
    final text = _cellNameCtrl.text;
    _cellNameCtrl.clear();
    _selectedCell = null;
    _cellFocus.unfocus();
    _c.userSubmitCell(index, text);
  }

  void _cancelCell() {
    setState(() {
      _selectedCell = null;
      _cellNameCtrl.clear();
    });
    _cellFocus.unfocus();
  }

  void _submitPendingPlayer() {
    final text = _pendingNameCtrl.text;
    _pendingNameCtrl.clear();
    _c.userSubmitPendingPlayer(text);
  }

  void _startAnchorPick(int anchor, Club a, Club b) {
    setState(() {
      _pendingAnchor = anchor;
      _pendingA = a;
      _pendingB = b;
      _selectedCell = null;
    });
  }

  void _confirmOrientation({required Club row, required Club col}) {
    final anchor = _pendingAnchor;
    if (anchor == null) return;
    setState(() {
      _pendingAnchor = null;
      _pendingA = null;
      _pendingB = null;
    });
    _c.userPlaceAtAnchor(anchor, rowClub: row, colClub: col);
  }

  Future<void> _requestExit() async {
    if (_exitDialog) return;
    _exitDialog = true;
    final wasInMatch = _c.isInMatch;
    _c.pause();
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Oyundan çıkılsın mı?'),
        content: const Text('Bu tahtadaki ilerlemen kaybolur.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Oyuna dön'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Çık'),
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
    } else if (wasInMatch) {
      _c.resume();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_c.isLoading) {
      return Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_c.turn == VsBotRandomTurn.gameOver) {
      return _result();
    }

    final s = _c.puzzle;

    return PopScope(
      canPop: _allowExit || !_c.isInMatch,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_requestExit());
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text('Bot · Rastgele Grid'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                      child:
                          _chip('Sen', _c.userScore, PitchColors.of(context).accent)),
                  Expanded(flex: 2, child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      _c.busy ? 'Hazırlanıyor…' : (_c.turn == VsBotRandomTurn.user ? 'Sıra sende' : 'Bot…'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _c.turn == VsBotRandomTurn.user
                            ? PitchColors.of(context).accent
                            : Colors.orangeAccent,
                      ),
                    ),
                  )),
                  Expanded(
                      child: _chip('Bot', _c.botScore, PitchColors.of(context).error)),
                ],
              ),
              if (_c.canChangeDifficulty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final d in VsBotDifficulty.values)
                      ChoiceChip(
                        label: Text(switch (d) {
                          VsBotDifficulty.easy => 'Kolay',
                          VsBotDifficulty.medium => 'Orta',
                          VsBotDifficulty.hard => 'Zor',
                        }),
                        selected: _c.difficulty == d,
                        onSelected: (_) => _c.setDifficulty(d),
                      ),
                  ],
                ),
              ],
              if (_c.feedback != null)
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    _c.feedback!,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _c.feedbackOk
                          ? PitchColors.of(context).success
                          : PitchColors.of(context).error,
                    ),
                  ),
                ),
              SizedBox(height: 8),
              if (_c.turn == VsBotRandomTurn.user &&
                  !_c.busy && !s.hasPendingPair &&
                  s.roundsUsed < 3)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _c.userGeneratePair,
                    icon: Icon(Icons.casino),
                    label: Text('Çift üret (${3 - s.roundsUsed} hak)'),
                  ),
                ),
              if (s.hasPendingPair) _pendingPanel(),
              if (_pendingAnchor != null &&
                  _pendingA != null &&
                  _pendingB != null)
                _orientationPanel(_pendingA!, _pendingB!),
              if (_selectedCell != null && _c.turn == VsBotRandomTurn.user)
                _cellGuessBar(),
              SizedBox(height: 8),
              LayoutBuilder(builder: (context, bounds) => SizedBox(
                height: bounds.maxWidth + 24, child: _board())),
            ],
          ),
        ),
      ),
    ),
    );
  }

  Widget _pendingPanel() {
    final s = _c.puzzle;
    final a = s.pendingClubA!;
    final b = s.pendingClubB!;

    if (s.hasPendingPlayer) {
      return Card(
        color: PitchColors.of(context).surface,
        child: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Oyuncu: ${s.pendingPlayer!.name}',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: PitchColors.of(context).text)),
              SizedBox(height: 6),
              Text('${a.name} × ${b.name}',
                  style:
                      TextStyle(color: PitchColors.of(context).muted, fontSize: 13)),
              SizedBox(height: 8),
              Text('Bir çapa seç (köşegen hücreler):',
                  style: TextStyle(fontSize: 12, color: PitchColors.of(context).muted)),
              SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: s.availableAnchors.map((anchor) {
                  return ElevatedButton(
                    onPressed: () => _startAnchorPick(anchor, a, b),
                    child: Text('Çapa ${anchor + 1}'),
                  );
                }).toList(),
              ),
              TextButton(
                onPressed: () {
                  _c.userCancelPending();
                  _pendingNameCtrl.clear();
                },
                child: Text('İptal'),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      color: PitchColors.of(context).surface,
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          children: [
            Text('${a.name}  ×  ${b.name}',
                style: TextStyle(
                    fontWeight: FontWeight.bold, color: PitchColors.of(context).text)),
            SizedBox(height: 8),
            TextField(
              controller: _pendingNameCtrl,
              onChanged: (q) => _c.updateSuggestions(q),
              focusNode: _pendingFocus,
              style: TextStyle(color: PitchColors.of(context).text),
              textInputAction: TextInputAction.done,
              decoration:
                  InputDecoration(hintText: 'Ortak oyuncu adı'),
              onSubmitted: (_) => _submitPendingPlayer(),
            ),

            if (_c.suggestions.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: 140),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _c.suggestions.length,
                  itemBuilder: (context, i) {
                    final p = _c.suggestions[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(p.name),
                      subtitle: Text('${p.position} • ${p.countryLabel}'),
                      onTap: () {
                        _c.userSubmitPendingPlayerObj(p);
                        _pendingNameCtrl.clear();
                        _c.clearSuggestions();
                        setState(() {});
                      },
                    );
                  },
                ),
              ),
            SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      _c.userCancelPending();
                      _pendingNameCtrl.clear();
                    },
                    child: Text('İptal'),
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _submitPendingPlayer,
                    child: Text('ONAYLA'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _orientationPanel(Club a, Club b) {
    return Card(
      color: PitchColors.of(context).surface,
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Yön seç',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: PitchColors.of(context).text,
              ),
            ),
            SizedBox(height: 8),
            ElevatedButton(
              onPressed: () => _confirmOrientation(row: a, col: b),
              child: Text('Satır: ${a.name} / Sütun: ${b.name}'),
            ),
            SizedBox(height: 6),
            ElevatedButton(
              onPressed: () => _confirmOrientation(row: b, col: a),
              child: Text('Satır: ${b.name} / Sütun: ${a.name}'),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _pendingAnchor = null;
                  _pendingA = null;
                  _pendingB = null;
                });
              },
              child: Text('Vazgeç'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cellGuessBar() {
    final index = _selectedCell!;
    final row = _c.puzzle.rowClubs[index ~/ 3];
    final col = _c.puzzle.colClubs[index % 3];
    return Card(
      color: PitchColors.of(context).surface,
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${row?.name ?? '?'} × ${col?.name ?? '?'}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: PitchColors.of(context).text,
              ),
            ),
            SizedBox(height: 8),
            TextField(
              controller: _cellNameCtrl,
              onChanged: (q) => _c.updateSuggestions(q),
              focusNode: _cellFocus,
              autofocus: true,
              style: TextStyle(color: PitchColors.of(context).text),
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(hintText: 'Oyuncu adı'),
              onSubmitted: (_) => _submitCell(),
            ),

            if (_c.suggestions.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: 140),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _c.suggestions.length,
                  itemBuilder: (context, i) {
                    final p = _c.suggestions[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(p.name),
                      subtitle: Text('${p.position} • ${p.countryLabel}'),
                      onTap: () {
                        final idx = _selectedCell;
                        if (idx == null) return;
                        _c.userSubmitCellPlayer(idx, p);
                        _cellNameCtrl.clear();
                        _c.clearSuggestions();
                        setState(() {});
                      },
                    );
                  },
                ),
              ),
            SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cancelCell,
                    child: Text('İptal'),
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: _submitCell,
                    child: Text(
                      'ONAYLA',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _board() {
    final s = _c.puzzle;
    return Column(
      children: [
        Row(
          children: [
            SizedBox(width: 56),
            for (var c = 0; c < 3; c++)
              Expanded(
                child: Text(
                  s.colClubs[c]?.name ?? '—',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: PitchColors.of(context).muted),
                ),
              ),
          ],
        ),
        for (var r = 0; r < 3; r++)
          Expanded(
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child: Text(
                    s.rowClubs[r]?.name ?? '—',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: PitchColors.of(context).muted),
                  ),
                ),
                for (var c = 0; c < 3; c++)
                  Expanded(child: _cell(r * 3 + c)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(int index) {
    final owner = _c.owners[index];
    final cell = _c.puzzle.cells[index];
    final row = _c.puzzle.rowClubs[index ~/ 3];
    final col = _c.puzzle.colClubs[index % 3];
    final canFill = _c.turn == VsBotRandomTurn.user &&
        owner == 0 &&
        row != null &&
        col != null;
    final selected = _selectedCell == index;

    Color border = PitchColors.of(context).border;
    Color bg = PitchColors.of(context).surface;
    if (owner == 1) {
      border = PitchColors.of(context).accent;
      bg = PitchColors.of(context).accent.withValues(alpha: 0.2);
    } else if (owner == 2) {
      border = PitchColors.of(context).error;
      bg = PitchColors.of(context).error.withValues(alpha: 0.2);
    } else if (selected) {
      border = PitchColors.of(context).accent;
      bg = PitchColors.of(context).accent.withValues(alpha: 0.12);
    }

    return Padding(
      padding: EdgeInsets.all(3),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: canFill ? () => _selectCell(index) : null,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: border,
                width: selected ? 2.5 : 1,
              ),
            ),
            alignment: Alignment.center,
            padding: EdgeInsets.all(4),
            child: cell.isFilled
                ? GridPlayerIdentity(player: cell.player!)
                : Icon(
                    canFill
                        ? (selected ? Icons.edit : Icons.add)
                        : Icons.remove,
                    size: 18,
                    color: selected
                        ? PitchColors.of(context).accent
                        : PitchColors.of(context).muted,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, int score, Color color) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: PitchColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w600)),
          Text('$score',
              style: TextStyle(
                  color: color, fontSize: 20, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _result() {
    final String title;
    if (_c.lineWinner == 1) {
      title = 'Üçlü! Kazandın 🏆';
    } else if (_c.lineWinner == 2) {
      title = 'Bot üçlü yaptı';
    } else if (_c.userScore == _c.botScore) {
      title = 'Berabere';
    } else if (_c.userScore > _c.botScore) {
      title = 'Kazandın! 🏆';
    } else {
      title = 'Bot Kazandı';
    }
    return Scaffold(
      appBar: AppBar(title: Text('Rastgele Grid Bitti')),
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: PitchColors.of(context).text)),
              SizedBox(height: 12),
              Text('Sen ${_c.userScore}  –  Bot ${_c.botScore}',
                  style:
                      TextStyle(fontSize: 18, color: PitchColors.of(context).muted)),
              SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () => Navigator.pushReplacement(
                    context,
                    LinkballRoute(
                        modern: false,
                        builder: (_) => _LegacyVsBotRandomGridPage()),
                  ),
                  child: Text('YENİDEN OYNA',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.popUntil(context, (r) => r.isFirst),
                  child: Text('ANA MENÜ'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VsBotRandomGridPage extends StatelessWidget {
  const VsBotRandomGridPage({super.key, this.controllerFactory});
  final VsBotRandomGridController Function()? controllerFactory;

  @override
  Widget build(BuildContext context) {
    final legacy = _LegacyVsBotRandomGridPage(controllerFactory: controllerFactory);
    return controllerFactory != null ? legacy : SupportedGridPage(mode: 'bot_grid_random', legacy: legacy);
  }
}
