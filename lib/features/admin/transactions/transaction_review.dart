import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/copy_text.dart';
import '../../../core/utils/currency_helper.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/primary_cta_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../admin_data.dart';

class TransactionReview extends ConsumerStatefulWidget {
  const TransactionReview({super.key, required this.item, required this.today});
  final TransactionItem item;
  final DateTime today;
  @override
  ConsumerState<TransactionReview> createState() => _TransactionReviewState();
}

class _TransactionReviewState extends ConsumerState<TransactionReview> {
  final code = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> act(String action, String label) async {
    if (busy) return;
    await HapticFeedback.lightImpact();
    if (!mounted) return;
    final item = widget.item;
    final isReject = action == 'cancelled';
    final message = switch (action) {
      'cancelled' => 'Booking akan dibatalkan dan slot dibuka kembali.',
      'dp_paid' =>
        'Pastikan transfer ${formatRupiah(item.deposit)} sudah diterima.',
      'checked_in' => 'Konfirmasi kehadiran pemain dengan kode tiket ini.',
      _ => 'Pastikan sisa ${formatRupiah(item.balance)} sudah diterima kasir.',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppTheme.border),
        ),
        scrollable: true,
        title: Text('$label?'),
        content: Text(
          '${item.player}\n${item.court}\n${item.day} · ${item.time}\n\n$message',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            style: isReject
                ? FilledButton.styleFrom(
                    backgroundColor: AppTheme.danger,
                    foregroundColor: AppTheme.white,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (!mounted ||
        confirmed != true ||
        busy ||
        widget.item.status != item.status) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(adminServiceProvider)
          .review(
            item.id,
            action,
            action == 'checked_in' ? code.text.trim() : null,
          );
      if (!mounted) return;
      await HapticFeedback.mediumImpact();
      if (!mounted) return;
      showAppSnackBar(context, 'Status transaksi diperbarui.');
      ref.invalidate(adminDataProvider);
    } catch (e) {
      if (!mounted) return;
      final failure = e is PostgrestException ? e : null;
      setState(
        () => error = switch (failure?.message) {
          'wrong_code' => 'Kode tiket tidak cocok.',
          'wrong_day' => 'Check-in hanya pada hari bermain.',
          'proof_missing' => 'Bukti DP tidak ditemukan.',
          'status_changed' => 'Status sudah berubah. Muat ulang transaksi.',
          'admin_required' => 'Akses admin diperlukan.',
          _ =>
            failure?.code == 'PGRST202'
                ? 'Migrasi transaksi admin belum aktif.'
                : 'Perubahan belum terkonfirmasi. Muat ulang sebelum mencoba lagi.',
        },
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final text = Theme.of(context).textTheme;
    final path = item.proof;
    final proof = path == null ? null : ref.watch(proofProvider(path));
    final image = proof?.asData?.value;
    final pending = item.status == 'pending_dp';

    return ListView(
      key: PageStorageKey((item.id, item.status)),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
      children: [
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: StatusBadge(label: item.label, tone: item.tone),
              ),
              const SizedBox(height: 14),
              Text(item.player, style: text.headlineMedium),
              const SizedBox(height: 4),
              Text(item.court, style: text.titleMedium),
              Text(
                '${item.day} · ${item.time}',
                style: text.bodyMedium?.copyWith(color: AppTheme.textSecondary),
              ),
              const Divider(height: 28),
              for (final row in [
                ('Total sewa', item.total),
                ('DP transfer', item.deposit),
                if (!item.cancelled) ('Sisa bayar', item.balance),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(
                        row.$1,
                        style: text.bodyMedium?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Text(
                        formatRupiah(row.$2),
                        style: text.titleMedium?.copyWith(
                          color: row.$1 == 'DP transfer'
                              ? AppTheme.primary
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.receipt_outlined,
                    size: 18,
                    color: AppTheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Bukti transfer', style: text.titleMedium),
                  ),
                  if (image != null)
                    TextButton.icon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (context) => Dialog.fullscreen(
                          backgroundColor: AppTheme.background,
                          child: SafeArea(
                            child: Column(
                              children: [
                                const Align(
                                  alignment: Alignment.centerRight,
                                  child: CloseButton(),
                                ),
                                Expanded(
                                  child: InteractiveViewer(
                                    maxScale: 6,
                                    child: Image.memory(
                                      image,
                                      fit: BoxFit.contain,
                                      semanticLabel: 'Foto bukti transfer',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.open_in_full_rounded, size: 16),
                      label: const Text('Perbesar'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (path == null)
                Text(
                  'Bukti belum tersedia.',
                  style: text.bodyMedium?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                )
              else if (proof?.isLoading == true)
                const LinearProgressIndicator()
              else if (image == null)
                TextButton.icon(
                  onPressed: () => ref.invalidate(proofProvider(path)),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Muat ulang bukti'),
                )
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      border: Border.all(color: AppTheme.border),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Image.memory(
                      image,
                      height: 240,
                      cacheHeight: 720,
                      fit: BoxFit.contain,
                      semanticLabel: 'Bukti transfer DP',
                      errorBuilder: (_, _, _) =>
                          const Text('Foto tidak bisa ditampilkan.'),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (item.status == 'dp_paid' && item.date == widget.today) ...[
          TextField(
            controller: code,
            enabled: !busy,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Kode tiket pemain',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              error!,
              style: const TextStyle(color: AppTheme.warning),
            ),
          ),
        if (pending) ...[
          PrimaryCTAButton(
            label: 'Verifikasi DP',
            isLoading: busy,
            onPressed: image == null
                ? null
                : () => act('dp_paid', 'Verifikasi DP'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.dangerText,
              backgroundColor: AppTheme.lockedSurface,
              side: BorderSide(color: AppTheme.danger.withValues(alpha: .5)),
              minimumSize: const Size(48, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: busy ? null : () => act('cancelled', 'Tolak booking'),
            icon: const Icon(Icons.block_rounded),
            label: const Text('Tolak booking'),
          ),
        ] else if (item.status == 'dp_paid')
          if (item.date != widget.today)
            GlassCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Check-in tersedia pada hari bermain.',
                      style: text.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            PrimaryCTAButton(
              label: 'Check-in',
              isLoading: busy,
              onPressed: code.text.trim().isEmpty
                  ? null
                  : () => act('checked_in', 'Check-in'),
            )
        else if (item.status == 'checked_in')
          PrimaryCTAButton(
            label: 'Tandai lunas',
            isLoading: busy,
            onPressed: () => act('completed', 'Tandai lunas'),
          ),
      ],
    );
  }
}
