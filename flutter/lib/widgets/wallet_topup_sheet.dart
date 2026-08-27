import 'package:flutter/material.dart';
import '../utils/theme.dart';
import '../utils/amount_limits.dart';
import '../widgets/fintech_components.dart';
import '../screens/wallet_topup_screen.dart';

/// Amount entry sheet → PayChangu wallet top-up flow.
Future<void> showWalletTopUpAmountSheet(BuildContext context) async {
  final amountController = TextEditingController();

  final amount = await showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Top Up Wallet', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Pay via Airtel Money, TNM Mpamba, or bank card through PayChangu',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            TextField(
              controller: amountController,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Amount (MWK)',
                prefixText: 'MWK ',
                helperText: 'Minimum MWK 100',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [10000, 25000, 50000, 100000]
                  .map(
                    (a) => FintechAmountChip(
                      amount: a,
                      onSelected: (v) => amountController.text = v.toString(),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  final parsed = double.tryParse(amountController.text.trim());
                  final amountError = AmountLimits.validateWalletAmount(parsed);
                  if (amountError != null) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text(amountError)),
                    );
                    return;
                  }
                  FocusManager.instance.primaryFocus?.unfocus();
                  Navigator.pop(ctx, parsed);
                },
                child: const Text('Continue to Payment'),
              ),
            ),
          ],
        ),
      );
    },
  );
  amountController.dispose();

  if (amount == null || !context.mounted) return;
  await WalletTopUpScreen.start(context, amount: amount);
}
