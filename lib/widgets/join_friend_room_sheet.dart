import 'dart:async';

import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../online/online_mode_catalog.dart';
import '../online/online_mode_route.dart';
import '../online/online_mode_selection_page.dart';
import '../screens/sign_in_page.dart';
import '../services/auth_service.dart';
import '../services/friends_service.dart';
import '../services/game_error.dart';
import '../theme/ortak_saha_theme.dart';
import 'online_ui.dart';
import 'stadium_backdrop.dart';

Future<void> showJoinFriendRoomSheet(
  BuildContext context, {
  Future<ResolvedFriendRoom> Function(String code)? resolveCode,
  bool? persistentAccount,
}) async {
  final linked = persistentAccount ?? AuthService.hasPersistentAccount;
  if (!linked) {
    await Navigator.of(context).push(
      LinkballRoute(
        builder: (_) => const LinkballSignInPage(allowSkip: false),
        modern: true,
      ),
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: false,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _JoinFriendRoomSheet(
      resolveCode: resolveCode ?? FriendsService.resolveFriendRoomCode,
    ),
  );
}

class _JoinFriendRoomSheet extends StatefulWidget {
  const _JoinFriendRoomSheet({required this.resolveCode});
  final Future<ResolvedFriendRoom> Function(String code) resolveCode;

  @override
  State<_JoinFriendRoomSheet> createState() => _JoinFriendRoomSheetState();
}

class _JoinFriendRoomSheetState extends State<_JoinFriendRoomSheet> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final clean = _controller.text.trim().toUpperCase();
    if (!validRoomCode(clean)) {
      setState(() => _error = '8 karakterli geçerli oda kodunu gir.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final resolved = await widget.resolveCode(clean);
      final mode = OnlinePlayModeX.fromWire(resolved.mode);
      if (mode == null) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'Bu oda modu bu sürümde desteklenmiyor.';
        });
        return;
      }
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop();
      unawaited(
        nav.push(
          LinkballRoute(
            modern: true,
            builder: (_) => onlineModePage(
              mode,
              playKind: 'friend',
              joinCode: resolved.code,
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is FormatException
            ? e.message
            : gameErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: dark
              ? PitchColors.vipGlass.withValues(alpha: 0.96)
              : p.surface.withValues(alpha: 0.98),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(
              color: p.accent.withValues(alpha: dark ? 0.36 : 0.28),
            ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 1.8,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        PitchColors.goldBright.withValues(
                          alpha: dark ? 0.65 : 0.45,
                        ),
                        p.accent.withValues(alpha: dark ? 0.85 : 0.6),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: (dark ? Colors.white : Colors.black)
                              .withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Oda Koduyla Katıl',
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '8 karakterli kodu gir; seni doğrudan arkadaşının maçına bağlayalım.',
                      style: text.bodyMedium?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 16),
                    RoomCodeField(
                      controller: _controller,
                      enabled: !_busy,
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                        else setState(() {});
                      },
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: text.bodySmall?.copyWith(
                          color: p.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    MatchdayActionButton(
                      label: _busy ? 'Oda aranıyor…' : 'Odaya Katıl',
                      leadingIcon: Icons.login_rounded,
                      busy: _busy,
                      onPressed: _busy || !validRoomCode(_controller.text)
                          ? null
                          : _submit,
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              final nav = Navigator.of(context);
                              nav.pop();
                              unawaited(
                                nav.push(
                                  LinkballRoute(
                                    modern: true,
                                    builder: (_) =>
                                        const OnlineModeSelectionPage(
                                          ranked: false,
                                        ),
                                  ),
                                ),
                              );
                            },
                      child: const Text('Mod seçerek katıl'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
