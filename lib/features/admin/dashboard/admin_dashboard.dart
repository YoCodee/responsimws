import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/copy_text.dart';
import '../../../core/utils/currency_helper.dart';
import '../../../core/widgets/floating_nav_bar.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/shimmer_skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../booking/smart_booking.dart';
import '../admin_data.dart';
import '../transactions/transaction_review.dart';
import '../qr_scanner/check_in.dart';
import '../manage_courts/manage_courts.dart';
import '../manage_courts/catalog.dart';

class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key, required this.onLogout});
  final Future<void> Function() onLogout;
  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  int page = 0, filter = 0;
  String? selected;

  static const tabs = [
    'Menunggu DP',
    'DP lunas',
    'Check-in',
    'Selesai',
    'Batal',
  ];
  static const statuses = [
    'pending_dp',
    'dp_paid',
    'checked_in',
    'completed',
    'cancelled',
  ];

  void open(TransactionItem b) {
    HapticFeedback.selectionClick();
    setState(() => selected = b.id);
  }

  void close() => setState(() => selected = null);

  void _selectPage(int next) {
    if (page == next) return;
    HapticFeedback.selectionClick();
    setState(() => page = next);
  }

  void _openManageCourts() {
    HapticFeedback.selectionClick();
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: (_) => const ManageCourts()));
  }

  Future<void> _refreshAll() async {
    if (selected == null) {
      ref.invalidate(catalogProvider);
    }
    ref.invalidate(adminDataProvider);
    try {
      await ref.read(adminDataProvider.future);
    } catch (_) {
      /* Error state handled by UI. */
    }
  }

  Future<void> _confirmLogout() async {
    await HapticFeedback.lightImpact();
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppTheme.border),
        ),
        title: const Text('Keluar dari akun admin?'),
        content: const Text(
          'Kamu perlu masuk kembali untuk mengelola transaksi, katalog, dan jadwal lapangan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.danger,
              foregroundColor: AppTheme.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.onLogout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminDataProvider);
    final details = selected != null;
    final pendingCount = state.asData?.value.pending ?? 0;

    return PopScope(
      canPop: !details && page == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) {
          if (details) {
            close();
          } else {
            _selectPage(0);
          }
        }
      },
      child: Scaffold(
        extendBody: !details,
        appBar: AppBar(
          backgroundColor: AppTheme.background,
          leading: details ? BackButton(onPressed: close) : null,
          automaticallyImplyLeading: false,
          title: details
              ? const Text('Detail transaksi')
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.sports_basketball_rounded,
                      color: AppTheme.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        const [
                          'Admin · BinaMuda',
                          'Transaksi',
                          'Scan QR',
                          'Katalog',
                        ][page],
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
          actions: [
            if (!details)
              IconButton(
                tooltip: 'Blokir jadwal',
                onPressed: _openManageCourts,
                icon: const Icon(Icons.calendar_month_outlined),
              ),
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: () {
                HapticFeedback.selectionClick();
                _refreshAll();
              },
              icon: const Icon(Icons.refresh_rounded),
            ),
            if (!details)
              IconButton(
                tooltip: 'Keluar',
                onPressed: _confirmLogout,
                icon: const Icon(Icons.logout_rounded),
              ),
          ],
        ),
        body: Stack(
          children: [
            SafeArea(
              bottom: details,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: details
                      ? state.when(
                          skipLoadingOnReload: true,
                          skipLoadingOnRefresh: true,
                          loading: () =>
                              const Center(child: CircularProgressIndicator()),
                          error: (_, _) => Center(
                            child: TextButton.icon(
                              onPressed: () =>
                                  ref.invalidate(adminDataProvider),
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Muat ulang data admin'),
                            ),
                          ),
                          data: (data) {
                            final item = data.bookings
                                .where((b) => b.id == selected)
                                .firstOrNull;
                            return item == null
                                ? const Center(
                                    child: Text('Transaksi tidak tersedia.'),
                                  )
                                : TransactionReview(
                                    key: ValueKey(item.id),
                                    item: item,
                                    today: data.today,
                                  );
                          },
                        )
                      : IndexedStack(
                          index: page,
                          children: [
                            state.when(
                              loading: () => const _AdminSkeletonList(),
                              error: (_, _) => Center(
                                child: TextButton.icon(
                                  onPressed: () =>
                                      ref.invalidate(adminDataProvider),
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Muat ulang data admin'),
                                ),
                              ),
                              data: (data) => RefreshIndicator(
                                onRefresh: _refreshAll,
                                child: _Overview(
                                  data: data,
                                  onOpen: open,
                                  onPending: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      page = 1;
                                      filter = 0;
                                    });
                                  },
                                  onManageCourts: _openManageCourts,
                                ),
                              ),
                            ),
                            state.when(
                              loading: () => const _AdminSkeletonList(),
                              error: (_, _) => Center(
                                child: TextButton.icon(
                                  onPressed: () =>
                                      ref.invalidate(adminDataProvider),
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Muat ulang data admin'),
                                ),
                              ),
                              data: (data) => _TransactionsView(
                                data: data,
                                tabs: tabs,
                                statuses: statuses,
                                filter: filter,
                                onFilterChanged: (i) {
                                  HapticFeedback.selectionClick();
                                  setState(() => filter = i);
                                },
                                onOpen: open,
                                onRefresh: _refreshAll,
                              ),
                            ),
                            const CheckInPage(embedded: true),
                            CatalogPage(
                              embedded: true,
                              onManageBlocks: _openManageCourts,
                            ),
                          ],
                        ),
                ),
              ),
            ),
            if (!details)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: FloatingNavBar(
                  currentIndex: page,
                  onTap: _selectPage,
                  items: [
                    const FloatingNavItem(
                      label: 'Ringkasan',
                      icon: Icons.space_dashboard_outlined,
                      activeIcon: Icons.space_dashboard_rounded,
                    ),
                    FloatingNavItem(
                      label: 'Transaksi',
                      icon: Icons.receipt_long_outlined,
                      activeIcon: Icons.receipt_long_rounded,
                      badgeCount: pendingCount,
                      badgeSemanticsLabel: 'menunggu verifikasi DP',
                    ),
                    const FloatingNavItem(
                      label: 'Scan QR',
                      icon: Icons.qr_code_scanner_outlined,
                      activeIcon: Icons.qr_code_scanner_rounded,
                    ),
                    const FloatingNavItem(
                      label: 'Katalog',
                      icon: Icons.inventory_2_outlined,
                      activeIcon: Icons.inventory_2_rounded,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TransactionsView extends StatelessWidget {
  const _TransactionsView({
    required this.data,
    required this.tabs,
    required this.statuses,
    required this.filter,
    required this.onFilterChanged,
    required this.onOpen,
    required this.onRefresh,
  });

  final AdminData data;
  final List<String> tabs;
  final List<String> statuses;
  final int filter;
  final ValueChanged<int> onFilterChanged;
  final ValueChanged<TransactionItem> onOpen;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final rows = data.bookings
        .where((b) => b.status == statuses[filter])
        .toList();
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: Row(
            children: [
              for (int i = 0; i < tabs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Builder(
                    builder: (_) {
                      final count = data.bookings
                          .where((b) => b.status == statuses[i])
                          .length;
                      final selected = i == filter;
                      return ChoiceChip(
                        selected: selected,
                        selectedColor: AppTheme.primary,
                        showCheckmark: false,
                        side: BorderSide(
                          color: selected ? AppTheme.primary : AppTheme.border,
                        ),
                        label: Text(
                          count > 0 ? '${tabs[i]} ($count)' : tabs[i],
                        ),
                        labelStyle: TextStyle(
                          color: selected
                              ? AppTheme.white
                              : AppTheme.textPrimary,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        onSelected: (_) => onFilterChanged(i),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: rows.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      24,
                      80,
                      24,
                      AppTheme.navClearance,
                    ),
                    children: [
                      const Icon(
                        Icons.receipt_long_outlined,
                        size: 48,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Belum ada transaksi “${tabs[filter]}”.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    key: ValueKey(filter),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      18,
                      4,
                      18,
                      AppTheme.navClearance,
                    ),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) =>
                        _BookingRow(item: rows[i], onOpen: onOpen),
                  ),
          ),
        ),
      ],
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.data,
    required this.onOpen,
    required this.onPending,
    required this.onManageCourts,
  });

  final AdminData data;
  final ValueChanged<TransactionItem> onOpen;
  final VoidCallback onPending;
  final VoidCallback onManageCourts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final schedule = data.schedule;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 8, 18, AppTheme.navClearance),
      children: [
        _AdminEntrance(
          delayMs: 0,
          child: Row(
            children: [
              const Icon(
                Icons.today_rounded,
                size: 18,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(data.today),
                  style: text.titleMedium?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _AdminEntrance(
          delayMs: 50,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.navy.withValues(alpha: .22),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: ColoredBox(
                color: AppTheme.navy,
                child: CustomPaint(
                  painter: CourtLines(true, null),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'OMZET HARI INI',
                          style: text.labelSmall?.copyWith(
                            color: AppTheme.white.withValues(alpha: .72),
                            fontWeight: FontWeight.w700,
                            letterSpacing: .7,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          formatRupiah(data.revenue()),
                          style: text.headlineLarge?.copyWith(
                            color: AppTheme.primary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Divider(
                          height: 28,
                          color: AppTheme.white.withValues(alpha: .14),
                        ),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 16,
                          runSpacing: 12,
                          children: [
                            for (final metric in [
                              (
                                'Omzet bulan ini',
                                formatRupiah(data.revenue(monthly: true)),
                              ),
                              ('Booking aktif', '${data.active}'),
                              ('Menunggu DP', '${data.pending}'),
                            ])
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    metric.$1,
                                    style: text.bodySmall?.copyWith(
                                      color: AppTheme.white.withValues(
                                        alpha: .72,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    metric.$2,
                                    style: text.titleLarge?.copyWith(
                                      color: AppTheme.white,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _AdminEntrance(
          delayMs: 90,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: onPending,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: Text(
                  data.pending == 0
                      ? 'Lihat antrean DP'
                      : 'Periksa ${data.pending} bukti DP',
                ),
              ),
              OutlinedButton.icon(
                onPressed: onManageCourts,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 50),
                  side: const BorderSide(color: AppTheme.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(
                  Icons.event_busy_rounded,
                  size: 18,
                  color: AppTheme.primary,
                ),
                label: const Text('Blokir jadwal'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  final dateText = DateFormat(
                    'EEEE, d MMMM yyyy',
                    'id_ID',
                  ).format(data.today);
                  final occ = data.occupancy(data.today);
                  final occText = occ == null ? '–' : '${occ.round()}%';
                  final report = [
                    'Laporan Harian GOR Bina Muda',
                    dateText,
                    '• Omzet hari ini: ${formatRupiah(data.revenue())}',
                    '• Omzet bulan ini: ${formatRupiah(data.revenue(monthly: true))}',
                    '• Okupansi hari ini: $occText (${schedule.length} sesi)',
                    '• Booking aktif: ${data.active}',
                    '• Antrean verifikasi DP: ${data.pending}',
                  ].join('\n');
                  copyText(
                    context,
                    report,
                    'Laporan harian disalin untuk WhatsApp',
                  );
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 50),
                  side: const BorderSide(color: AppTheme.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(
                  Icons.summarize_outlined,
                  size: 18,
                  color: AppTheme.primary,
                ),
                label: const Text('Salin laporan'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _AdminEntrance(
          delayMs: 130,
          child: GlassCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Okupansi 7 hari', style: text.titleLarge),
                const SizedBox(height: 14),
                _WeeklyChart(data),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _AdminEntrance(
          delayMs: 170,
          child: GlassCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Omzet 7 hari', style: text.titleLarge),
                const SizedBox(height: 2),
                Text(
                  'Dalam rupiah, sesuai tanggal pelunasan WIB',
                  style: text.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                _WeeklyChart(data, revenue: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(child: Text('Jadwal hari ini', style: text.titleLarge)),
            Text(
              '${schedule.length} sesi',
              style: text.labelLarge?.copyWith(color: AppTheme.primary),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (schedule.isEmpty)
          GlassCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const Icon(
                  Icons.event_available_rounded,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Belum ada sesi hari ini.',
                    style: text.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        for (final item in schedule)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _BookingRow(item: item, onOpen: onOpen, timeline: true),
          ),
      ],
    );
  }
}

class _WeeklyChart extends StatefulWidget {
  const _WeeklyChart(this.data, {this.revenue = false});
  final bool revenue;
  final AdminData data;

  @override
  State<_WeeklyChart> createState() => _WeeklyChartState();
}

class _WeeklyChartState extends State<_WeeklyChart> {
  int _activeIndex = 6;

  @override
  Widget build(BuildContext context) {
    final days = widget.data.days;
    final values = days
        .map(
          (day) => widget.revenue
              ? widget.data.revenue(day: day).toDouble()
              : widget.data.occupancy(day),
        )
        .toList();
    final maxY = widget.revenue
        ? values.whereType<double>().fold(1.0, (a, b) => a > b ? a : b)
        : 100.0;
    final amounts = NumberFormat.compact(locale: 'id_ID');
    final labels = days
        .map((day) => DateFormat('EEE', 'id_ID').format(day))
        .toList();
    final activeValue = values[_activeIndex];
    final activeLabel = DateFormat('EEE, d MMM', 'id_ID').format(
      days[_activeIndex],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.border),
          ),
          child: Text(
            activeValue == null
                ? '$activeLabel · Tidak ada kapasitas'
                : widget.revenue
                ? '$activeLabel · ${formatRupiah(activeValue.round())}'
                : '$activeLabel · ${activeValue.round()}% terisi',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: AppTheme.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, bounds) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: bounds.maxWidth
                  .clamp(
                    MediaQuery.textScalerOf(
                      context,
                    ).scale(widget.revenue ? 360 : 260),
                    double.infinity,
                  )
                  .toDouble(),
              child: Column(
                children: [
                  Row(
                    children: [
                      for (int i = 0; i < values.length; i++)
                        Expanded(
                          child: Text(
                            values[i] == null
                                ? '—'
                                : widget.revenue
                                ? amounts.format(values[i])
                                : '${values[i]!.round()}%',
                            semanticsLabel: widget.revenue && values[i] != null
                                ? formatRupiah(values[i]!.round())
                                : null,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: i == _activeIndex
                                      ? AppTheme.primary
                                      : AppTheme.textSecondary,
                                  fontWeight: i == _activeIndex
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 102,
                    child: BarChart(
                      BarChartData(
                        maxY: maxY,
                        minY: 0,
                        alignment: BarChartAlignment.spaceAround,
                        titlesData: const FlTitlesData(show: false),
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        barTouchData: BarTouchData(
                          enabled: true,
                          touchTooltipData: BarTouchTooltipData(
                            getTooltipItem: (_, _, _, _) => null,
                          ),
                          touchCallback: (event, response) {
                            final idx = response?.spot?.touchedBarGroupIndex;
                            if (idx != null &&
                                idx >= 0 &&
                                idx < 7 &&
                                idx != _activeIndex &&
                                event is FlTapUpEvent) {
                              HapticFeedback.selectionClick();
                              setState(() => _activeIndex = idx);
                            }
                          },
                        ),
                        barGroups: [
                          for (int i = 0; i < 7; i++)
                            BarChartGroupData(
                              x: i,
                              barRods: [
                                BarChartRodData(
                                  toY: values[i] ?? 0,
                                  width: i == _activeIndex ? 22 : 18,
                                  color: i == _activeIndex
                                      ? AppTheme.primary
                                      : AppTheme.chartBar.withValues(
                                          alpha: .72,
                                        ),
                                  borderRadius: BorderRadius.circular(6),
                                  backDrawRodData: BackgroundBarChartRodData(
                                    show: true,
                                    toY: maxY,
                                    color: AppTheme.surfaceElevated,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      for (int i = 0; i < 7; i++)
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              if (_activeIndex == i) return;
                              HapticFeedback.selectionClick();
                              setState(() => _activeIndex = i);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                labels[i],
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: i == _activeIndex
                                          ? AppTheme.primary
                                          : AppTheme.textSecondary,
                                      fontWeight: i == _activeIndex
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BookingRow extends StatelessWidget {
  const _BookingRow({
    required this.item,
    required this.onOpen,
    this.timeline = false,
  });
  final TransactionItem item;
  final ValueChanged<TransactionItem> onOpen;
  final bool timeline;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final needsAction = item.status == 'pending_dp';
    return Material(
      color: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: needsAction
              ? AppTheme.primary.withValues(alpha: .42)
              : AppTheme.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(item),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!timeline)
                      Text(
                        item.day,
                        style: text.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    Text(
                      item.time,
                      style: text.titleSmall?.copyWith(
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(item.player, style: text.titleLarge),
                    Text(
                      item.court,
                      style: text.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (timeline)
                          StatusBadge(label: item.label, tone: item.tone)
                        else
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
                              item.status == 'pending_dp'
                                  ? 'DP ${formatRupiah(item.deposit)}'
                                  : 'Total ${formatRupiah(item.total)}',
                              style: text.labelLarge?.copyWith(
                                fontSize: 13,
                                color: needsAction
                                    ? AppTheme.primary
                                    : AppTheme.textPrimary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppTheme.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminEntrance extends StatelessWidget {
  const _AdminEntrance({required this.child, this.delayMs = 0});

  final Widget child;
  final int delayMs;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final totalMs = 260 + delayMs;
    final startFrac = delayMs / totalMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Interval(startFrac.clamp(0.0, 0.7), 1.0, curve: Curves.easeOutCubic),
      builder: (_, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 12),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class _AdminSkeletonList extends StatelessWidget {
  const _AdminSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, AppTheme.navClearance),
      children: const [
        SkeletonCard(lines: 3),
        SizedBox(height: 16),
        SkeletonCard(lines: 2),
        SizedBox(height: 12),
        SkeletonCard(lines: 2),
      ],
    );
  }
}
