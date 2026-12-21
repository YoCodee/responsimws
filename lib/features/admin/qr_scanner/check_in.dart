import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/copy_text.dart';
import '../../../core/utils/currency_helper.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/primary_cta_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../admin_data.dart';

class CheckInPage extends ConsumerStatefulWidget {
  const CheckInPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  ConsumerState<CheckInPage> createState() => _CheckInPageState();
}

class _CheckInPageState extends ConsumerState<CheckInPage> {
  final manual = TextEditingController();
  bool loading = false;
  String? message;
  bool messageIsError = false;

  @override
  void dispose() {
    manual.dispose();
    super.dispose();
  }

  Future<void> scan() async {
    await HapticFeedback.selectionClick();
    if (!mounted) return;
    final raw = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const _Camera()));
    if (mounted && raw != null) await lookup(raw);
  }

  Future<void> lookup(String raw) async {
    final code = raw.trim();
    if (loading || code.isEmpty) return;
    setState(() {
      loading = true;
      message = null;
      messageIsError = false;
    });
    try {
      final service = ref.read(adminServiceProvider);
      final row = await service.ticketByCode(code);
      if (!mounted) return;
      if (row == null) {
        setState(() {
          message = 'Kode tiket tidak ditemukan.';
          messageIsError = true;
        });
        return;
      }
      final item = TransactionItem.fromRow(row);
      final valid =
          item.status == 'dp_paid' && item.date == wibDay(DateTime.now());
      final addons = row['booking_addons'] as List;
      final confirmed = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppTheme.surface,
        builder: (ctx) {
          final text = Theme.of(ctx).textTheme;
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: StatusBadge(label: item.label, tone: item.tone),
                  ),
                  const SizedBox(height: 12),
                  Text(item.player, style: text.headlineSmall),
                  const SizedBox(height: 4),
                  Text(item.court, style: text.titleMedium),
                  Text(
                    '${item.day} · ${item.time}',
                    style: text.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Sisa bayar di kasir',
                        style: text.bodyMedium?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Text(
                        formatRupiah(item.balance),
                        style: text.titleLarge?.copyWith(
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                  if (addons.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text('Tambahan', style: text.titleSmall),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final addon in addons)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.border),
                            ),
                            child: Text(
                              '${addon['qty']} × ${addon['addons']?['name'] ?? 'Add-on'}',
                              style: text.labelMedium,
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (!valid) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.lockedSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.warning.withValues(alpha: .4),
                        ),
                      ),
                      child: Text(
                        '${item.label}. Check-in memerlukan DP lunas dan tanggal bermain hari ini.',
                        style: text.bodySmall?.copyWith(
                          color: AppTheme.warning,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (valid) ...[
                    PrimaryCTAButton(
                      label: 'Konfirmasi Check-In',
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
                    const SizedBox(height: 8),
                  ],
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                      side: const BorderSide(color: AppTheme.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Tutup'),
                  ),
                ],
              ),
            ),
          );
        },
      );
      if (!mounted || confirmed != true) return;
      await service.review(item.id, 'checked_in', code);
      if (!mounted) return;
      await HapticFeedback.mediumImpact();
      if (!mounted) return;
      manual.clear();
      final successText = 'Check-in berhasil untuk ${item.player}.';
      setState(() {
        message = successText;
        messageIsError = false;
      });
      showAppSnackBar(context, successText);
      ref.invalidate(adminDataProvider);
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() {
          messageIsError = true;
          message = switch (e.message) {
            'status_changed' => 'Status sudah berubah. Periksa tiket kembali.',
            'wrong_day' => 'Booking hanya bisa check-in pada hari bermain.',
            _ =>
              'Check-in belum terkonfirmasi. Periksa koneksi dan status tiket.',
          };
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          messageIsError = true;
          message = 'Tiket gagal dimuat. Coba lagi.';
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final body = SafeArea(
      bottom: !widget.embedded,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              18,
              12,
              18,
              widget.embedded ? AppTheme.navClearance : 24,
            ),
            children: [
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: AppTheme.accentSurface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppTheme.primary.withValues(alpha: .45),
                          ),
                        ),
                        child: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 38,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Pindai E-Ticket Pemain',
                      textAlign: TextAlign.center,
                      style: text.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Arahkan kamera ke QR tiket untuk verifikasi kehadiran dan sisa pelunasan.',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    PrimaryCTAButton(
                      label: 'Buka kamera',
                      isLoading: loading,
                      onPressed: scan,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              GlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Input kode manual', style: text.titleMedium),
                    const SizedBox(height: 12),
                    TextField(
                      controller: manual,
                      enabled: !loading,
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        labelText: 'Kode tiket manual',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: lookup,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        side: const BorderSide(color: AppTheme.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: loading ? null : () => lookup(manual.text),
                      icon: const Icon(
                        Icons.search_rounded,
                        color: AppTheme.primary,
                      ),
                      label: const Text('Cari tiket'),
                    ),
                  ],
                ),
              ),
              if (loading && ModalRoute.isCurrentOf(context) == true) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
              ],
              if (message != null) ...[
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: messageIsError
                          ? AppTheme.lockedSurface
                          : AppTheme.happySurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: (messageIsError
                                ? AppTheme.warning
                                : AppTheme.success)
                            .withValues(alpha: .45),
                      ),
                    ),
                    child: Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(
                        color: messageIsError
                            ? AppTheme.warning
                            : AppTheme.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Check-in tiket')),
      body: body,
    );
  }
}

class _Camera extends StatefulWidget {
  const _Camera();
  @override
  State<_Camera> createState() => _CameraState();
}

class _CameraState extends State<_Camera> {
  final controller = MobileScannerController(
    formats: [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool returned = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTheme.camera,
    appBar: AppBar(title: const Text('Pindai QR tiket')),
    body: SafeArea(
      child: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: controller,
            errorBuilder: (context, error, _) => const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Kamera tidak tersedia atau izin ditolak. Kembali untuk memasukkan kode.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            onDetect: (capture) {
              if (returned ||
                  !mounted ||
                  ModalRoute.isCurrentOf(context) != true) {
                return;
              }
              final text = capture.barcodes
                  .map((b) => b.rawValue?.trim())
                  .whereType<String>()
                  .where((code) => code.isNotEmpty)
                  .firstOrNull;
              if (text == null) return;
              returned = true;
              HapticFeedback.mediumImpact();
              Navigator.pop(context, text);
            },
          ),
          IgnorePointer(
            child: Center(
              child: FractionallySizedBox(
                widthFactor: .62,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: AppTheme.primary, width: 2.5),
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Masukkan kode manual'),
            ),
          ),
        ],
      ),
    ),
  );
}
