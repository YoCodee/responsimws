import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/copy_text.dart';
import '../../../core/utils/currency_helper.dart';
import '../../../core/widgets/primary_cta_button.dart';
import '../../../core/widgets/shimmer_skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../court_detail/court_detail.dart';
import '../admin_data.dart';

final catalogProvider = FutureProvider.autoDispose.family<List<RowData>, bool>(
  (ref, court) => ref.watch(adminServiceProvider).catalog(court),
);

class CatalogPage extends ConsumerStatefulWidget {
  const CatalogPage({
    super.key,
    this.embedded = false,
    this.onManageBlocks,
  });

  final bool embedded;
  final VoidCallback? onManageBlocks;

  @override
  ConsumerState<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends ConsumerState<CatalogPage> {
  bool court = true;
  Future<void> edit([RowData? item]) async {
    await HapticFeedback.selectionClick();
    if (!mounted) return;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _Editor(court: court, item: item),
      ),
    );
    if (!mounted || changed != true) return;
    ref.invalidate(catalogProvider(court));
    ref.invalidate(adminDataProvider);
    showAppSnackBar(context, 'Katalog diperbarui.');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final provider = catalogProvider(court);
    final data = ref.watch(provider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(provider);
        try {
          await ref.read(provider.future);
        } catch (_) {
          /* Error state shown below. */
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          18,
          8,
          18,
          widget.embedded ? AppTheme.navClearance : 24,
        ),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final kind in [true, false])
                ChoiceChip(
                  selected: court == kind,
                  showCheckmark: false,
                  selectedColor: AppTheme.primary,
                  side: BorderSide(
                    color: court == kind ? AppTheme.primary : AppTheme.border,
                  ),
                  label: Text(kind ? 'Lapangan' : 'Add-on'),
                  labelStyle: TextStyle(
                    color: court == kind
                        ? AppTheme.white
                        : AppTheme.textPrimary,
                    fontWeight: court == kind
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                  onSelected: (_) {
                    if (court == kind) return;
                    HapticFeedback.selectionClick();
                    setState(() => court = kind);
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => edit(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(court ? 'Tambah lapangan' : 'Tambah add-on'),
              ),
              if (widget.onManageBlocks != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    side: const BorderSide(color: AppTheme.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: widget.onManageBlocks,
                  icon: const Icon(
                    Icons.event_busy_rounded,
                    size: 18,
                    color: AppTheme.primary,
                  ),
                  label: const Text('Blokir jadwal'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ...data.when<List<Widget>>(
            loading: () => const [
              SkeletonCard(lines: 2),
              SizedBox(height: 12),
              SkeletonCard(lines: 2),
              SizedBox(height: 12),
              SkeletonCard(lines: 2),
            ],
            error: (_, _) => [
              TextButton.icon(
                onPressed: () => ref.invalidate(provider),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Muat ulang katalog'),
              ),
            ],
            data: (rows) => [
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'Belum ada data.',
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _CatalogCard(
                    court: court,
                    row: row,
                    onTap: () => edit(row),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CatalogCard extends StatelessWidget {
  const _CatalogCard({
    required this.court,
    required this.row,
    required this.onTap,
  });

  final bool court;
  final RowData row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final active = court ? row['is_active'] == true : (row['stock'] ?? 0) > 0;
    final subtitle = court
        ? '${row['type'] == 'indoor' ? 'Indoor' : 'Outdoor'} · ${formatRupiah(row['hourly_rate'])}/jam'
        : '${formatRupiah(row['price'])} · Stok ${row['stock'] ?? 0}';
    final badgeLabel = court
        ? (active ? 'Aktif' : 'Nonaktif')
        : (active ? 'Tersedia' : 'Stok habis');

    return Material(
      color: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppTheme.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.accentSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  court
                      ? (row['type'] == 'indoor'
                            ? Icons.roofing_rounded
                            : Icons.wb_sunny_outlined)
                      : Icons.inventory_2_outlined,
                  color: AppTheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row['name'], style: text.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: text.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    StatusBadge(
                      label: badgeLabel,
                      tone: active ? StatusTone.success : StatusTone.warning,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.edit_outlined, color: AppTheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({required this.court, this.item});
  final bool court;
  final RowData? item;
  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  final form = GlobalKey<FormState>();
  late final row = widget.item ?? <String, dynamic>{};
  late final specs = courtSpecs(row['location_note']);
  late String type = row['type'] ?? 'indoor';
  late bool active = widget.item == null || row['is_active'] == true;
  final values = <String, String>{};
  bool busy = false;
  String? error;
  Widget field(
    String key,
    String label, {
    bool number = false,
    String? initial,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        key: ValueKey(key),
        initialValue: initial ?? row[key]?.toString() ?? '',
        enabled: !busy,
        keyboardType: number
            ? TextInputType.number
            : key == 'model_3d_url'
            ? TextInputType.url
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          helperText: hint,
          helperMaxLines: 4,
          errorMaxLines: 4,
          border: const OutlineInputBorder(),
        ),
        validator: (raw) {
          final v = raw?.trim() ?? '';
          if (key == 'name' && v.isEmpty) return 'Isi nama.';
          if (number) {
            final n = int.tryParse(v, radix: 10);
            if (n == null || n < 0 || n > 2147483647)
              return 'Masukkan bilangan bulat dari 0 sampai 2.147.483.647.';
          }
          if (key == 'model_3d_url' && v.isNotEmpty && !isCourtModel(v))
            return 'Gunakan URL publik .glb dari bucket models_3d proyek ini.';
          return null;
        },
        onSaved: (v) => values[key] = v?.trim() ?? '',
      ),
    );
  }

  Future<void> save() async {
    if (busy || form.currentState?.validate() != true) return;
    form.currentState!.save();
    final court = widget.court;
    final fields = <String, dynamic>{
      'name': values['name'],
      for (final k
          in court
              ? ['hourly_rate', 'peak_rate', 'lighting_fee_per_hour']
              : ['price', 'stock'])
        k: int.parse(values[k]!, radix: 10),
      if (court) ...{
        'type': type,
        'is_active': active,
        'model_3d_url': values['model_3d_url']!.isEmpty
            ? null
            : values['model_3d_url'],
        'location_note': [
          if (values['note']!.isNotEmpty) values['note'],
          if (values['floor']!.isNotEmpty) 'Lantai: ${values['floor']}',
          if (values['facilities']!.isNotEmpty)
            'Fasilitas: ${values['facilities']}',
        ].join('\n'),
      },
    };
    final archive = court
        ? row['is_active'] == true && !active
        : (row['stock'] ?? 0) > 0 && fields['stock'] == 0;
    if (archive) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppTheme.border),
          ),
          scrollable: true,
          title: const Text('Sembunyikan dari pemain?'),
          content: const Text(
            'Booking lama tetap tersimpan. Item tidak bisa dipesan lagi sampai diaktifkan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sembunyikan'),
            ),
          ],
        ),
      );
      if (!mounted || ok != true) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(adminServiceProvider)
          .saveCatalog(court, row['id'], fields);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted)
        setState(() {
          busy = false;
          error =
              'Belum bisa memastikan perubahan. Periksa koneksi dan muat ulang katalog sebelum mencoba lagi.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '${widget.item == null ? 'Tambah' : 'Edit'} ${widget.court ? 'lapangan' : 'add-on'}',
      ),
    ),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field('name', widget.court ? 'Nama lapangan' : 'Nama add-on'),
                  if (widget.court) ...[
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final t in ['indoor', 'outdoor'])
                          ChoiceChip(
                            label: Text(t == 'indoor' ? 'Indoor' : 'Outdoor'),
                            selected: t == type,
                            onSelected: busy
                                ? null
                                : (_) => setState(() => type = t),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    field('hourly_rate', 'Reguler (Rp/jam)', number: true),
                    field(
                      'peak_rate',
                      'Akhir pekan dan libur (Rp/jam)',
                      number: true,
                    ),
                    field(
                      'lighting_fee_per_hour',
                      'Lampu (Rp/jam)',
                      number: true,
                      initial: '${row['lighting_fee_per_hour'] ?? 0}',
                    ),
                    field('floor', 'Jenis lantai', initial: specs.floor),
                    field('facilities', 'Fasilitas', initial: specs.facilities),
                    field('note', 'Catatan lokasi', initial: specs.note),
                    field(
                      'model_3d_url',
                      'URL model 3D',
                      hint:
                          'URL publik .glb dari models_3d. Kosongkan untuk ilustrasi lokal.',
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Bisa dipesan'),
                      subtitle: const Text(
                        'Nonaktifkan untuk mengarsipkan lapangan.',
                      ),
                      value: active,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => active = v),
                    ),
                  ] else ...[
                    field('price', 'Harga (Rp)', number: true),
                    field(
                      'stock',
                      'Stok',
                      number: true,
                      hint: 'Isi 0 untuk menyembunyikan add-on dari pemain.',
                    ),
                  ],
                  if (error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error!,
                        style: const TextStyle(color: AppTheme.warning),
                      ),
                    ),
                  const SizedBox(height: 12),
                  PrimaryCTAButton(
                    label: 'Simpan',
                    onPressed: save,
                    isLoading: busy,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
