import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../models/community_models.dart';
import '../services/community_service.dart';
import '../theme/ortak_saha_theme.dart';
import 'bot_arena.dart';
import 'hub_ui.dart';
import 'stadium_backdrop.dart';

/// Signature matching [CommunityService.submit] for injectable testing.
typedef DataIssueSubmitter =
    Future<CommunitySubmitResult> Function({
      required CommunityRequestCategory category,
      required String subject,
      required String message,
      String contextTag,
      String modeId,
    });

/// Quick-select reason chips shown in the 1-tap data-issue bottom sheet.
enum DataIssueReason {
  missingPlayer,
  wrongClub,
  wrongInfo,
  other;

  String get label => switch (this) {
    DataIssueReason.missingPlayer => 'Doğru oyuncu kabul edilmedi',
    DataIssueReason.wrongClub => 'Kulüp / transfer bilgisi hatalı',
    DataIssueReason.wrongInfo => 'Milliyet / mevki / TD bilgisi hatalı',
    DataIssueReason.other => 'Diğer veri hatası',
  };
}

/// Auto-captured snapshot of the active board, fixture, or puzzle context.
@immutable
class DataIssueReportContext {
  const DataIssueReportContext({
    required this.modeId,
    required this.modeTitle,
    required this.summary,
    this.details,
  });

  final String modeId;
  final String modeTitle;
  final String summary;
  final String? details;

  /// Subject clamped safely to 4..80 chars to satisfy `submitCommunityRequest`.
  String buildSubject() {
    final cleanTitle = modeTitle.trim();
    final raw = cleanTitle.isEmpty
        ? 'Hatalı veri bildirimi'
        : 'Hatalı veri · $cleanTitle';
    final capped = raw.characters.take(80).toString().trim();
    if (capped.length >= 4) return capped;
    return 'Hatalı veri';
  }

  /// Structured message payload clamped safely to 10..2000 chars.
  String buildMessage(DataIssueReason reason, {String note = ''}) {
    final cleanSummary = summary.trim().isEmpty ? modeTitle.trim() : summary.trim();
    final cleanDetails = details?.trim() ?? '';
    final cleanNote = note.trim();
    final cleanMode = cleanModeId();

    final lines = <String>[
      'Neden: ${reason.label}',
      'Mod: ${modeTitle.trim().isEmpty ? 'Oyun' : modeTitle.trim()}'
          '${cleanMode.isEmpty ? '' : ' ($cleanMode)'}',
      if (cleanSummary.isNotEmpty) 'Bağlam: $cleanSummary',
      if (cleanDetails.isNotEmpty) 'Detay: $cleanDetails',
      if (cleanNote.isNotEmpty) 'Not: $cleanNote',
    ];

    var body = lines.join('\n').trim();
    if (body.length < 10) {
      body = 'Hatalı veri bildirimi: ${reason.label}';
    }
    if (body.characters.length > 2000) {
      body = body.characters.take(2000).toString().trimRight();
    }
    return body;
  }

  String cleanModeId() => modeId.trim().characters.take(64).toString().trim();
}

/// Opens the 1-tap "Hatalı Veri Bildir" bottom sheet and returns `true` if sent.
Future<bool> showDataIssueReportSheet(
  BuildContext context, {
  required DataIssueReportContext reportContext,
  DataIssueSubmitter? submitter,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _DataIssueReportSheet(
      reportContext: reportContext,
      submitter: submitter ?? CommunityService.submit,
    ),
  );
  return sent == true;
}

class _DataIssueReportSheet extends StatefulWidget {
  const _DataIssueReportSheet({
    required this.reportContext,
    required this.submitter,
  });

  final DataIssueReportContext reportContext;
  final DataIssueSubmitter submitter;

  @override
  State<_DataIssueReportSheet> createState() => _DataIssueReportSheetState();
}

class _DataIssueReportSheetState extends State<_DataIssueReportSheet> {
  DataIssueReason _reason = DataIssueReason.missingPlayer;
  final TextEditingController _note = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String _friendlyError(Object e) {
    if (e is FirebaseFunctionsException) {
      if (e.code == 'resource-exhausted') {
        return 'Çok sık bildirim gönderildi. Bir süre sonra tekrar dene.';
      }
      if (e.code == 'unauthenticated') {
        return 'Bildirim göndermek için oturum açmış olman gerekir.';
      }
    }
    if (e is StateError && e.message.toLowerCase().contains('oturum')) {
      return 'Bildirim göndermek için oturum açmış olman gerekir.';
    }
    return 'Bildirim gönderilemedi. Bağlantını kontrol edip tekrar dene.';
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.submitter(
        category: CommunityRequestCategory.bugReport,
        subject: widget.reportContext.buildSubject(),
        message: widget.reportContext.buildMessage(_reason, note: _note.text),
        contextTag: 'data_issue',
        modeId: widget.reportContext.cleanModeId(),
      );
      unawaited(AppFeedback.selection());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _friendlyError(e);
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final gold = dark ? PitchColors.goldBright : p.gold;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: p.goldSoft,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: gold.withValues(alpha: dark ? 0.55 : 0.40),
                          ),
                        ),
                        child: Icon(Icons.flag_rounded, color: gold, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Hatalı Veri Bildir',
                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.reportContext.modeTitle.trim().isNotEmpty)
                    HubPill(
                      widget.reportContext.modeTitle.trim(),
                      color: p.accent,
                      background: p.tint,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              MatchdayGlassCard(
                borderRadius: 16,
                padding: const EdgeInsets.all(12),
                borderColor: p.accent.withValues(alpha: dark ? 0.36 : 0.24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'EKLENECEK MAÇ BAĞLAMI',
                      style: hubCaps(context, color: p.accent),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.reportContext.summary,
                      style: text.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Sorun neyle ilgili?',
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final reason in DataIssueReason.values)
                    ChoiceChip(
                      label: Text(reason.label),
                      selected: _reason == reason,
                      selectedColor: p.limeTint,
                      side: BorderSide(
                        color: _reason == reason ? p.limeInk : p.border,
                      ),
                      onSelected: _submitting
                          ? null
                          : (_) => setState(() => _reason = reason),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('data-issue-note-field'),
                controller: _note,
                enabled: !_submitting,
                maxLength: 300,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'İstersen futbolcu/kulüp adı yaz (isteğe bağlı)',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: ArenaNote(
                    text: _error!,
                    icon: Icons.warning_amber_rounded,
                    color: p.error,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              MatchdayActionButton(
                key: const ValueKey('data-issue-submit-btn'),
                label: 'Bildirimi gönder',
                leadingIcon: Icons.flag_rounded,
                busy: _submitting,
                onPressed: _submit,
              ),
              const SizedBox(height: 8),
              Text(
                'Bildirimlerin Topluluk Merkezi’nde takip edilebilir.',
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Entry point button for 1-tap in-game or post-match "Hatalı veri bildir".
class DataIssueReportButton extends StatelessWidget {
  const DataIssueReportButton.icon({
    super.key,
    required this.reportContext,
    this.enabled = true,
    this.size = 44,
    this.submitter,
  }) : _isPill = false;

  const DataIssueReportButton.pill({
    super.key,
    required this.reportContext,
    this.enabled = true,
    this.submitter,
  }) : size = 40,
       _isPill = true;

  final DataIssueReportContext reportContext;
  final bool enabled;
  final double size;
  final DataIssueSubmitter? submitter;
  final bool _isPill;

  Future<void> _open(BuildContext context) async {
    final sent = await showDataIssueReportSheet(
      context,
      reportContext: reportContext,
      submitter: submitter,
    );
    if (sent && context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Hatalı veri bildirimin alındı. İncelenecek!'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isPill) {
      return ArenaIconButton(
        key: key == null ? const ValueKey('data-issue-report-btn') : null,
        icon: Icons.flag_outlined,
        tooltip: 'Hatalı veri bildir',
        size: size,
        onPressed: enabled ? () => _open(context) : null,
      );
    }
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? PitchColors.goldBright : p.gold;

    return Semantics(
      button: true,
      label: 'Hatalı veri bildir',
      child: Material(
        key: key == null ? const ValueKey('data-issue-report-pill') : null,
        color: p.glass,
        shape: StadiumBorder(
          side: BorderSide(color: gold.withValues(alpha: dark ? 0.50 : 0.35)),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: enabled ? () => _open(context) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.flag_outlined, size: 17, color: gold),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Hatalı veri bildir',
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: p.text,
                      fontWeight: FontWeight.w700,
                    ),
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
