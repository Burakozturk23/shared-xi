import 'dart:async';

import 'package:flutter/material.dart';

import '../models/economy_models.dart';
import '../services/economy_service.dart';

class WalletBalanceChip extends StatefulWidget {
  final bool compact;

  const WalletBalanceChip({super.key, this.compact = false});

  @override
  State<WalletBalanceChip> createState() => _WalletBalanceChipState();
}

class _WalletBalanceChipState extends State<WalletBalanceChip> {
  StreamSubscription<EconomyWallet>? _sub;
  EconomyWallet _wallet = EconomyWallet.empty;

  @override
  void initState() {
    super.initState();
    try {
      _wallet = EconomyService.walletNotifier.value;
      _sub = EconomyService.watchWallet().listen(
        (wallet) {
          if (mounted) setState(() => _wallet = wallet);
        },
        onError: (Object _) {},
      );
    } catch (_) {
      // Unlinked/guest state displays empty wallet cleanly.
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final wallet = _wallet;
    return Tooltip(
      message: '${wallet.coins} Link Coin · Harcanabilir bakiye',
      child: Semantics(
        label: '${wallet.coins} Link Coin, harcanabilir bakiye',
        excludeSemantics: true,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 4 : 8,
            vertical: compact ? 8 : 6,
          ),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 9 : 12,
              vertical: compact ? 5 : 7,
            ),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.monetization_on_rounded,
                  size: compact ? 18 : 20,
                  color: const Color(0xFFFFB300),
                ),
                const SizedBox(width: 5),
                Text(
                  compact ? '${wallet.coins}' : '${wallet.coins} Link Coin',
                  style: TextStyle(
                    fontSize: compact ? 13 : 15,
                    fontWeight: FontWeight.w900,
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
