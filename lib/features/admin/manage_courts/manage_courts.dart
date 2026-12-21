import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/bina_muda_loc.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/copy_text.dart';
import '../../../core/utils/pricing_calculator.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/primary_cta_button.dart';
import '../../booking/booking_service.dart';
import '../../booking/time_slot_grid.dart';
import '../admin_data.dart';

final _courts = FutureProvider.autoDispose(
  (ref) => ref.watch(bookingProvider).courts(),
);
final _agenda = FutureProvider.autoDispose
    .family<(List<Slot>, List<RowData>), (String, DateTime)>((ref, key) {
      return (
        ref.watch(bookingProvider).occupied(key.$1, key.$2),
        ref
            .watch(adminServiceProvider)
            .client
            .from('court_blocks')
            .select('id,start_hour,end_hour,reason')
            .eq('court_id', key.$1)
            .eq('block_date', BinaMudaLoc.dateKey(key.$2))
            .order('start_hour'),
      ).wait;
    });

class ManageCourts extends ConsumerStatefulWidget {
  const ManageCourts({super.key});
  @override
  ConsumerState<ManageCourts> createState() => _ManageCourtsState();
}

class _ManageCourtsState extends ConsumerState<ManageCourts> {
  DateTime day = wibDay(DateTime.now());
  String? court;
  String reason = 'Latihan klub';
  Slot? slot;
  bool busy = false;

  Future<void> change(String id, {RowData? block}) async {
    if (busy) return;
    final range = block == null
        ? slot
        : Slot(block['start_hour'], block['end_hour']);
    if (range == null) return;
    await HapticFeedback.lightImpact();
    if (!mounted) return;
    final action = block == null ? 'Blokir' : 'Buka kembali';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppTheme.border),
        ),
        scrollable: true,
        title: Text('$action jadwal?'),
        content: Text(
          '${block?['reason'] ?? reason}\n${DateFormat.yMMMd('id').format(day)} · ${clock(range.start)}–${clock(range.end)} WIB',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    setState(() => busy = true);
    var message = block == null ? 'Jadwal diblokir.' : 'Blokir dibuka.';
    var isError = false;
    try {
      if (block == null) {
        await ref
            .read(bookingProvider)
            .block(courtId: id, date: day, slot: range, reason: reason);
      } else {
        final rows = await ref
            .read(adminServiceProvider)
            .client
            .from('court_blocks')
            .delete()
            .eq('id', block['id'])
            .select('id');
        if (rows.isEmpty) {
          message = 'Blokir sudah berubah atau akses ditolak.';
          isError = true;
        }
      }
    } on PostgrestException catch (e) {
      isError = true;
      message = switch (e.message) {
        'slot_unavailable' => 'Jam sudah terisi. Pilih jam lain.',
        'slot_in_past' => 'Jam sudah lewat.',
        _ => 'Perubahan gagal. Periksa izin admin dan migrasi jadwal.',
      };
    } catch (_) {
      isError = true;
      message = 'Periksa koneksi lalu muat ulang jadwal.';
    }
    if (!mounted) return;
    if (!isError) await HapticFeedback.mediumImpact();
    if (!mounted) return;
    ref.invalidate(_agenda((id, day)));
    ref.invalidate(adminDataProvider);
    setState(() {
      busy = false;
      slot = null;
    });
    showAppSnackBar(context, message, isError: isError);
  }

  @override
  Widget build(BuildContext context) {
    final today = wibDay(DateTime.now());
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Blokir jadwal'),
        actions: [
          IconButton(
            onPressed: busy
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    setState(() => slot = null);
                    ref.invalidate(_agenda);
                    ref.invalidate(_courts);
                  },
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: AbsorbPointer(
              absorbing: busy,
              child: ref
                  .watch(_courts)
                  .when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, _) => const Center(
                      child: Text('Gagal memuat lapangan. Coba muat ulang.'),
                    ),
                    data: (courts) {
                      if (courts.isEmpty) {
                        return const Center(
                          child: Text('Tidak ada lapangan aktif.'),
                        );
                      }
                      final String id = courts.any((c) => c['id'] == court)
                          ? court!
                          : courts.first['id'];
                      final agenda = ref.watch(_agenda((id, day)));
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
                        children: [
                          GlassCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text('Lapangan', style: text.titleSmall),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final c in courts)
                                      ChoiceChip(
                                        showCheckmark: false,
                                        selectedColor: AppTheme.primary,
                                        side: BorderSide(
                                          color: id == c['id']
                                              ? AppTheme.primary
                                              : AppTheme.border,
                                        ),
                                        label: Text(c['name']),
                                        labelStyle: TextStyle(
                                          color: id == c['id']
                                              ? AppTheme.white
                                              : AppTheme.textPrimary,
                                          fontWeight: id == c['id']
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                        selected: id == c['id'],
                                        onSelected: (_) {
                                          HapticFeedback.selectionClick();
                                          setState(() {
                                            court = c['id'];
                                            slot = null;
                                          });
                                        },
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    alignment: Alignment.centerLeft,
                                    foregroundColor: AppTheme.textPrimary,
                                    minimumSize: const Size(48, 50),
                                    side: const BorderSide(
                                      color: AppTheme.border,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.calendar_month_outlined,
                                    color: AppTheme.primary,
                                  ),
                                  label: Text(
                                    DateFormat.yMMMMEEEEd('id').format(day),
                                  ),
                                  onPressed: () async {
                                    HapticFeedback.selectionClick();
                                    final picked = await showDatePicker(
                                      context: context,
                                      firstDate: today,
                                      lastDate: DateTime(
                                        today.year + 1,
                                        12,
                                        31,
                                      ),
                                      initialDate: day.isBefore(today)
                                          ? today
                                          : day,
                                    );
                                    if (mounted && picked != null) {
                                      setState(() {
                                        day = picked;
                                        slot = null;
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          ...agenda.when<List<Widget>>(
                            loading: () => [const LinearProgressIndicator()],
                            error: (_, _) => [
                              const Text(
                                'Jadwal gagal dimuat. Coba muat ulang.',
                              ),
                            ],
                            data: (data) {
                              final now = DateTime.now().toUtc().add(
                                const Duration(hours: 7),
                              );
                              final locked = {
                                for (int h = 7; h < 22; h++)
                                  if (day.isBefore(today) ||
                                      day == today && h <= now.hour ||
                                      data.$1.any(
                                        (s) => s.overlaps(Slot(h, h + 1)),
                                      ))
                                    h,
                              };
                              return [
                                Text(
                                  'Pilih jam pertama dan terakhir yang ingin diblokir.',
                                  style: text.bodyMedium?.copyWith(
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TimeSlotGrid(
                                  locked: locked,
                                  peak: true,
                                  selected: slot,
                                  onSelect: (h) => setState(() {
                                    final first = slot?.start;
                                    slot =
                                        first != null &&
                                            h > first &&
                                            !locked.any(
                                              (x) => x >= first && x <= h,
                                            )
                                        ? Slot(first, h + 1)
                                        : Slot(h, h + 1);
                                  }),
                                ),
                                const SizedBox(height: 16),
                                Text('Alasan blokir', style: text.titleSmall),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final r in const [
                                      'Latihan klub',
                                      'Turnamen',
                                      'Pemeliharaan',
                                    ])
                                      ChoiceChip(
                                        showCheckmark: false,
                                        selectedColor: AppTheme.primary,
                                        side: BorderSide(
                                          color: r == reason
                                              ? AppTheme.primary
                                              : AppTheme.border,
                                        ),
                                        label: Text(r),
                                        labelStyle: TextStyle(
                                          color: r == reason
                                              ? AppTheme.white
                                              : AppTheme.textPrimary,
                                          fontWeight: r == reason
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                        selected: r == reason,
                                        onSelected: (_) {
                                          HapticFeedback.selectionClick();
                                          setState(() => reason = r);
                                        },
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                PrimaryCTAButton(
                                  isLoading: busy,
                                  onPressed: busy || slot == null
                                      ? null
                                      : () => change(id),
                                  label: slot == null
                                      ? 'Blokir jadwal'
                                      : 'Blokir ${clock(slot!.start)}–${clock(slot!.end)} WIB',
                                ),
                                const SizedBox(height: 24),
                                Text(
                                  'Blokir pada tanggal ini',
                                  style: text.titleLarge,
                                ),
                                const SizedBox(height: 10),
                                if (data.$2.isEmpty)
                                  Text(
                                    'Belum ada blokir.',
                                    style: text.bodyMedium?.copyWith(
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                for (final b in data.$2)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.surface,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: AppTheme.border,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.lock_outline_rounded,
                                            size: 18,
                                            color: AppTheme.warning,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  b['reason'],
                                                  style: text.titleSmall,
                                                ),
                                                Text(
                                                  '${clock(b['start_hour'])}–${clock(b['end_hour'])} WIB',
                                                  style: text.bodySmall
                                                      ?.copyWith(
                                                        color: AppTheme
                                                            .textSecondary,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  AppTheme.dangerText,
                                            ),
                                            onPressed: () =>
                                                change(id, block: b),
                                            child: const Text('Buka'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ];
                            },
                          ),
                        ],
                      );
                    },
                  ),
            ),
          ),
        ),
      ),
    );
  }
}
