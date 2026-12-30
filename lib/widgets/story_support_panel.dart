import 'dart:async';
import 'package:flutter/material.dart';
import '../models/rewarded_ad_models.dart';
import '../services/auth_service.dart';
import '../services/game_error.dart';
import '../services/story_support_service.dart';
import '../theme/ortak_saha_theme.dart';
import 'hint_panel.dart';
import 'hub_ui.dart';
import 'paid_hint_button.dart';
import 'story_archive_ui.dart';

/// The server chooses the pinned offer or preserved legacy/Pro entitlement.
class StorySupportPanel extends StatefulWidget {
  const StorySupportPanel({
    super.key,
    required this.mode,
    required this.targetId,
    required this.legacy,
    this.disabled = false,
    this.resultOnly = false,
    this.knownBasic,
    this.service,
  });
  final String mode, targetId;
  final Widget legacy;
  final bool disabled, resultOnly;
  final String? knownBasic;
  final StorySupportService? service;
  @override
  State<StorySupportPanel> createState() => _StorySupportPanelState();
}

class _StorySupportPanelState extends State<StorySupportPanel> {
  late StorySupportService _service;
  Map<String, dynamic>? _value;
  String? _loadError;
  String? _actionError;
  bool _busy = false;
  int _generation = 0;
  StreamSubscription<dynamic>? _auth;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? StorySupportService();
    if (widget.service == null) {
      _auth = AuthService.authStateChanges.listen((_) {
        _service = StorySupportService();
        _load();
      });
    }
    _load();
  }

  @override
  void didUpdateWidget(covariant StorySupportPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode ||
        oldWidget.targetId != widget.targetId ||
        oldWidget.service != widget.service) {
      _service = widget.service ?? StorySupportService();
      _load();
    }
  }

  bool _active(int generation, String? uid) =>
      mounted && generation == _generation && uid == _service.currentUser;

  Future<void> _load() async {
    final generation = ++_generation, uid = _service.currentUser;
    setState(() {
      _busy = true;
      _loadError = null;
      _actionError = null;
      _value = null;
    });
    try {
      final value = uid == null
          ? <String, dynamic>{'legacy': true}
          : await _service.load(widget.mode, widget.targetId);
      if (_active(generation, uid)) setState(() => _value = value);
    } catch (_) {
      if (_active(generation, uid)) {
        setState(() {
          _loadError =
              'Destek bilgisi yüklenemedi. Yenileyebilir veya oynamaya devam edebilirsin.';
        });
      }
    } finally {
      if (_active(generation, uid)) setState(() => _busy = false);
    }
  }

  Map<String, dynamic> _input() => {
    'mode': widget.mode,
    'targetId': widget.targetId,
    'contentVersion': _value!['contentVersion'],
    'sessionId': rewardMap(_value!['session'])['id'],
    'revision': rewardMap(_value!['session'])['revision'],
  };

  Future<void> _act(Map<String, dynamic> payment, {bool watch = false}) async {
    if (_busy || widget.disabled) return;
    final generation = _generation, uid = _service.currentUser;
    final input = {..._input(), ...payment};
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      if (watch) {
        await _service.watch(input);
        if (!_active(generation, uid)) return;
        final value = await _service.load(widget.mode, widget.targetId);
        if (_active(generation, uid)) setState(() => _value = value);
      } else {
        final value = await _service.use(input);
        if (_active(generation, uid)) setState(() => _value = value);
      }
    } catch (e) {
      if (_active(generation, uid)) {
        setState(() {
          _actionError = gameErrorMessage(e);
        });
      }
    } finally {
      if (_active(generation, uid)) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _generation++;
    _auth?.cancel();
    super.dispose();
  }

  Widget _assistedBadge(BuildContext context) {
    final amber = hubAmber(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: StoryGlassPanel(
        accent: amber,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        borderRadius: 12,
        showSpecular: false,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_fix_high_rounded, size: 16, color: amber),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Bu bölüm: Yardımlı',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: amber,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorSection(BuildContext context) {
    final p = PitchColors.of(context);
    final text = _loadError ?? _actionError!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.error),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy ? null : _load,
              child: const Text('Destekleri yenile'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hintTextBox(BuildContext context, String text) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: dark
              ? const Color(0xFF132530).withValues(alpha: 0.86)
              : p.raised,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: p.accent.withValues(alpha: dark ? 0.35 : 0.25),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.lightbulb_rounded,
              size: 18,
              color: hubAmber(context),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v2 = HintMenu.fromSession(rewardMap(_value?['session']));
    if (widget.resultOnly) {
      return rewardMap(rewardMap(_value?['session'])['support'])['assisted'] ==
                  true ||
              v2?.assisted == true
          ? _assistedBadge(context)
          : const SizedBox.shrink();
    }
    if (_value?['legacy'] == true) return widget.legacy;
    final p = PitchColors.of(context);

    if (v2 != null) {
      final shown = v2.items
          .where((i) => i.used && (i.result?.isNotEmpty ?? false))
          .map((i) => i.result!)
          .toSet();
      final basic = widget.knownBasic?.trim();
      final showKnownBasic =
          basic != null && basic.isNotEmpty && !shown.contains(basic);
      return StoryGlassPanel(
        padding: const EdgeInsets.all(14),
        borderRadius: 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (_loadError != null || _actionError != null)
              _errorSection(context),
            if (v2.assisted) _assistedBadge(context),
            if (showKnownBasic) _hintTextBox(context, basic),
            hintEntry(
              rewardMap(_value?['session']),
              disabled:
                  _busy ||
                  widget.disabled ||
                  _loadError != null ||
                  _value!['completed'] == true,
              send: _act,
              watch: (id) => _act({'itemId': id}, watch: true),
            )!,
          ],
        ),
      );
    }

    final session = rewardMap(_value?['session']);
    final support = rewardMap(rewardMap(_value?['session'])['support']);
    final products = support['products'] as List? ?? const [];
    final hints = rewardMap(_value?['hints']);
    if (widget.knownBasic != null) hints['boost_basic'] = widget.knownBasic;

    return StoryGlassPanel(
      padding: const EdgeInsets.all(14),
      borderRadius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (_loadError != null || _actionError != null)
            _errorSection(context),
          if (_value != null) ...[
            if (support['assisted'] == true) _assistedBadge(context),
            if (support['recoveryPending'] == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Kullanılmayan reklam hakkın korunuyor. Çantanda yer açınca yenile.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ),
            for (final raw in products)
              Builder(
                builder: (context) {
                  final prod = rewardMap(raw);
                  final sku = '${prod['id']}';
                  if (hints[sku] != null) {
                    return _hintTextBox(context, '${hints[sku]}');
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: PaidHintButton(
                      session: session,
                      sku: sku,
                      label: sku == 'boost_strong'
                          ? 'Güçlü bilgi'
                          : 'Bağlam ipucu',
                      currentUser: () => _service.currentUser,
                      disabled:
                          _busy ||
                          widget.disabled ||
                          _loadError != null ||
                          _value!['completed'] == true ||
                          session['finished'] == true,
                      onUse: _act,
                      onWatch: prod['ads'] == true
                          ? () => _act({'boostId': sku}, watch: true)
                          : null,
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}
