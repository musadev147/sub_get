import 'package:flutter/material.dart';
import 'package:sub_get/theme.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sub_get/services/firestore_service.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sub_get/services/support_channels_service.dart';
import 'package:sub_get/widgets/admob_banner.dart';

class WithdrawScreen extends StatefulWidget {
  const WithdrawScreen({super.key});

  @override
  State<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends State<WithdrawScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _accountController = TextEditingController();
  final _telegramUsernameController = TextEditingController();
  final _telegramProofController = TextEditingController();

  String _selectedMethod = 'bKash';
  bool _isLoading = false;
  bool _telegramOpened = false;
  bool _proofConfirmed = false;
  final List<String> _methods = ['bKash', 'Nagad', 'BTC', 'USDT'];

  Future<void> _openTelegram() async {
    try {
      final channels = await SupportChannelsService.getChannels();
      final opened = await SupportChannelsService.launchTelegram(channels.telegram);
      if (!mounted) return;
      if (opened) {
        setState(() => _telegramOpened = true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open Telegram support.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open Telegram support.')),
        );
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _accountController.dispose();
    _telegramUsernameController.dispose();
    _telegramProofController.dispose();
    super.dispose();
  }

  void _submit() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });

      final user = await AuthService().getUser();
      if (user == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final amount = double.parse(_amountController.text.trim());

      try {
        await FirestoreService().requestWithdrawal(
          userId: user.id,
          userName: user.name,
          userEmail: user.email,
          amount: amount,
          method: _selectedMethod,
          accountDetails: _accountController.text.trim(),
          telegramUsername: _telegramUsernameController.text.trim(),
          telegramProofDetails: _telegramProofController.text.trim(),
        );

        // Deduct coins
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.id)
            .update({'coin': FieldValue.increment(-amount)});

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Withdrawal request submitted successfully!'),
              backgroundColor: AppTheme.secondary,
            ),
          );
          Navigator.pop(context);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed: ${e.toString().replaceAll('Exception: ', '')}',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Withdraw Earnings')),
      body: StreamBuilder<AppUser?>(
        stream: AuthService().getUserStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final user = snapshot.data;
          if (user == null) return const SizedBox.shrink();

          final double minWithdraw = 50.0; // 50 Cent minimum withdraw

          String formatCoins(double val) {
            if (val == val.truncateToDouble()) {
              return val.toStringAsFixed(1);
            }
            return val.toStringAsFixed(2);
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Balance Card Summary
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.cardBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'Available Balance',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.monetization_on,
                              color: AppTheme.accent,
                              size: 26,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${formatCoins(user.coin)} Cent',
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.accent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Minimum Withdraw: ${formatCoins(minWithdraw)} Cent',
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  // Dropdown Method Selection
                  DropdownButtonFormField<String>(
                    value: _selectedMethod,
                    decoration: const InputDecoration(
                      labelText: 'Select Payment Method',
                      prefixIcon: Icon(Icons.account_balance_outlined),
                    ),
                    items: _methods.map((method) {
                      return DropdownMenuItem<String>(
                        value: method,
                        child: Text(method),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedMethod = val;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  // Amount
                  TextFormField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Amount in Cents (¢)',
                      hintText: 'e.g. 50',
                      prefixIcon: Icon(Icons.monetization_on_outlined),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Please enter amount';
                      final numVal = double.tryParse(v);
                      if (numVal == null) return 'Enter a valid number';
                      if (numVal < minWithdraw)
                        return 'Below minimum withdraw limit (${formatCoins(minWithdraw)} Cent)';
                      if (numVal > user.coin) return 'Insufficient balance';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  // Account Details
                  TextFormField(
                    controller: _accountController,
                    decoration: InputDecoration(
                      labelText:
                          _selectedMethod == 'BTC' || _selectedMethod == 'USDT'
                          ? '$_selectedMethod Wallet Address'
                          : 'Mobile Account Number',
                      hintText:
                          _selectedMethod == 'BTC' || _selectedMethod == 'USDT'
                          ? 'Enter $_selectedMethod wallet address'
                          : '01XXXXXXXXX',
                      prefixIcon: Icon(
                        _selectedMethod == 'BTC' || _selectedMethod == 'USDT'
                            ? Icons.qr_code_scanner
                            : Icons.phone_iphone_outlined,
                      ),
                    ),
                    validator: (v) => v == null || v.isEmpty
                        ? 'Account details are required'
                        : null,
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.telegram, color: Color(0xFF0088CC)),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Send proof on Telegram before cash out',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Message @SocialBoosterSupport with your withdrawal proof, then return here to submit your request.',
                          style: TextStyle(color: AppTheme.textSecondary),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _openTelegram,
                          icon: const Icon(Icons.open_in_new),
                          label: Text(
                            _telegramOpened
                                ? 'Telegram opened'
                                : 'Open Telegram Support',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _telegramUsernameController,
                          decoration: const InputDecoration(
                            labelText: 'Your Telegram username',
                            hintText: '@username',
                            prefixIcon: Icon(Icons.alternate_email),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Enter the Telegram username you sent proof from'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _telegramProofController,
                          minLines: 2,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Proof sent / Telegram message details',
                            hintText:
                                'Describe the proof you sent (for example: screenshot of your task history)',
                            alignLabelWithHint: true,
                            prefixIcon: Icon(Icons.receipt_long_outlined),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Add details about the proof you sent on Telegram'
                              : null,
                        ),
                        const SizedBox(height: 8),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _proofConfirmed,
                          onChanged: _telegramOpened
                              ? (value) => setState(
                                  () => _proofConfirmed = value ?? false,
                                )
                              : null,
                          title: const Text(
                            'I have sent my proof to Telegram support.',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _isLoading
                        ? null
                        : () {
                            if (!_telegramOpened) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Open Telegram and send your proof before continuing.',
                                  ),
                                ),
                              );
                              return;
                            }
                            if (!_proofConfirmed) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Confirm that you sent your proof on Telegram.',
                                  ),
                                ),
                              );
                              return;
                            }
                            _submit();
                          },
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Request Payout'),
                  ),
                  const SizedBox(height: 24),
                  const AdMobBanner(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
