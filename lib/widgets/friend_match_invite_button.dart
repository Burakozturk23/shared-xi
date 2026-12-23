import 'dart:async';
import 'package:flutter/material.dart';

import '../models/friend_models.dart';
import '../online/online_mode_catalog.dart';
import '../services/friends_service.dart';
import '../theme/ortak_saha_theme.dart';
import 'bot_arena.dart';
import 'cosmetic_frame.dart';

class FriendMatchInviteButton extends StatelessWidget {
  final OnlinePlayMode mode;
  final String roomCode;

  const FriendMatchInviteButton({
    super.key,
    required this.mode,
    required this.roomCode,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: 'Arkadaş davet et',
      child: OutlinedButton.icon(
        onPressed: () => _openPicker(context),
        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
        label: const Text('Arkadaş davet et'),
        style: OutlinedButton.styleFrom(
          foregroundColor: p.accent,
          backgroundColor: dark
              ? const Color(0xFF122029).withValues(alpha: 0.88)
              : p.tint,
          side: BorderSide(
            color: p.accent.withValues(alpha: dark ? 0.50 : 0.40),
            width: 1.1,
          ),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Future<void> _openPicker(BuildContext context) async {
    try {
      await FriendsService.ensureReady();
      if (!context.mounted) return;

      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: false,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (context) => _FriendInviteSheet(
          mode: mode,
          roomCode: roomCode,
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Arkadaş daveti için Google hesabına bağlı profil gerekli.',
          ),
        ),
      );
    }
  }
}

class _FriendInviteSheet extends StatefulWidget {
  final OnlinePlayMode mode;
  final String roomCode;

  const _FriendInviteSheet({
    required this.mode,
    required this.roomCode,
  });

  @override
  State<_FriendInviteSheet> createState() => _FriendInviteSheetState();
}

class _FriendInviteSheetState extends State<_FriendInviteSheet> {
  late Stream<List<FriendshipEdge>> _friends = FriendsService.watchFriends();
  final Map<String, Future<PublicFriendProfile?>> _profiles = {};
  final Set<String> _busy = <String>{};
  final Set<String> _sent = <String>{};

  Future<PublicFriendProfile?> _profile(String uid) {
    return _profiles.putIfAbsent(
      uid,
      () => FriendsService.fetchPublicProfile(uid),
    );
  }

  Future<void> _send(String uid) async {
    if (_busy.contains(uid) || _sent.contains(uid)) return;

    setState(() {
      _busy.add(uid);
    });

    try {
      await FriendsService.sendMatchInvite(
        targetUid: uid,
        mode: widget.mode.wireName,
        roomCode: widget.roomCode,
      );

      if (!mounted) return;
      setState(() {
        _sent.add(uid);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maç daveti gönderildi.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maç daveti gönderilemedi. Oda hâlâ açık mı?'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy.remove(uid);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height * 0.72;
    final limeTone = dark ? Arena.lime : p.limeInk;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: dark
            ? const Color(0xFF0E1A22).withValues(alpha: 0.96)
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
                        alpha: dark ? 0.72 : 0.42,
                      ),
                      p.accent.withValues(alpha: dark ? 0.80 : 0.50),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 10),
                    decoration: BoxDecoration(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.22)
                          : p.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Arkadaşını maça davet et',
                        style: text.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.mode.title} · Oda ${widget.roomCode}',
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 1,
                  color: dark
                      ? Colors.white.withValues(alpha: 0.08)
                      : p.border,
                ),
                Expanded(
                  child: StreamBuilder<List<FriendshipEdge>>(
                    stream: _friends,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Arkadaş listesi yüklenemedi. Oda kodunu paylaşabilir veya tekrar deneyebilirsin.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () => setState(() {
                                    _profiles.clear();
                                    _friends = FriendsService.watchFriends();
                                  }),
                                  child: const Text('Tekrar dene'),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(),
                        );
                      }

                      final rows = snapshot.data!;
                      if (rows.isEmpty) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(28),
                            child: Text(
                              'Davet gönderebilmek için önce arkadaş ekle.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: rows.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final uid = rows[index].uid;
                          final sent = _sent.contains(uid);
                          final busy = _busy.contains(uid);

                          return FutureBuilder<PublicFriendProfile?>(
                            future: _profile(uid),
                            builder: (context, profileSnapshot) {
                              final profile = profileSnapshot.data;

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: dark
                                      ? const Color(
                                          0xFF10202A,
                                        ).withValues(alpha: 0.90)
                                      : p.raised.withValues(alpha: 0.96),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: sent
                                        ? limeTone.withValues(alpha: 0.55)
                                        : (dark
                                              ? Colors.white.withValues(
                                                  alpha: 0.12,
                                                )
                                              : p.border),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        CosmeticAvatarFrame(
                                          avatarId:
                                              profile?.avatarId ??
                                              'starter_ball',
                                          frameId: profile?.frameId ?? '',
                                          radius: 20,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                profile?.displayName ??
                                                    'Linkball oyuncusu',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: text.titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                profile == null
                                                    ? (profileSnapshot
                                                                  .connectionState ==
                                                              ConnectionState
                                                                  .done
                                                          ? 'Profil yüklenemedi.'
                                                          : 'Profil hazırlanıyor…')
                                                    : '@${profile.normalizedName} · ${profile.elo} Elo',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: text.bodySmall?.copyWith(
                                                  color: p.muted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (busy)
                                          const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        else if (sent)
                                          ArenaPill(
                                            filled: true,
                                            color: limeTone,
                                            child: const Text('Gönderildi'),
                                          )
                                        else
                                          FilledButton(
                                            style: FilledButton.styleFrom(
                                              backgroundColor: Arena.lime,
                                              foregroundColor:
                                                  PitchColors.onAction,
                                              disabledBackgroundColor: Arena
                                                  .lime
                                                  .withValues(alpha: 0.20),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 8,
                                                  ),
                                              minimumSize: const Size(0, 38),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              textStyle: text.labelLarge
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                            ),
                                            onPressed: profile == null
                                                ? null
                                                : () => _send(uid),
                                            child: const Text('Davet et'),
                                          ),
                                      ],
                                    ),
                                    if (profile == null &&
                                        profileSnapshot.connectionState ==
                                            ConnectionState.done)
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton(
                                          onPressed: () => setState(
                                            () => _profiles.remove(uid),
                                          ),
                                          child: const Text(
                                            'Profili yeniden yükle',
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
