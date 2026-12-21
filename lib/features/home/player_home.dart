import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/constants/bina_muda_loc.dart';
import '../../core/services/weather_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_helper.dart';
import '../../core/utils/pricing_calculator.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/shimmer_skeleton.dart';
import '../booking/booking_service.dart';
import '../booking/smart_booking.dart';
import '../booking/time_slot_grid.dart';
import '../court_detail/court_detail.dart';
import '../ticket/ticket_data.dart';
import '../ticket/ticket_pages.dart';

int remainingHours(int hour, List<Slot> taken) => [
  for (int h = 7; h < 22; h++)
    if (h > hour && !taken.any((s) => s.start <= h && s.end > h)) h,
].length;

final _taken = FutureProvider.autoDispose
    .family<List<Slot>, (String, DateTime)>(
      (ref, key) => ref.watch(bookingProvider).occupied(key.$1, key.$2),
    );

class PlayerHome extends ConsumerStatefulWidget {
  const PlayerHome({
    super.key,
    required this.userId,
    required this.onLogout,
    this.embedded = false,
    this.onBookCourt,
    this.onOpenTickets,
  });

  final String userId;
  final Future<void> Function() onLogout;
  final bool embedded;
  final ValueChanged<String>? onBookCourt;
  final VoidCallback? onOpenTickets;

  @override
  ConsumerState<PlayerHome> createState() => _PlayerHomeState();
}

class _PlayerHomeState extends ConsumerState<PlayerHome> {
  final scroll = ScrollController();
  String filter = 'all';
  late final Timer timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (ModalRoute.of(context)?.isCurrent == true) {
        ref.invalidate(_taken);
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    timer.cancel();
    scroll.dispose();
    super.dispose();
  }

  Future<void> open(Widget page) =>
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));

  void ticket(String id) => open(
    TicketPage(
      userId: widget.userId,
      bookingId: id,
      onBack: () => Navigator.pop(context),
    ),
  );

  Future<void> book(String id) async {
    HapticFeedback.selectionClick();
    if (widget.onBookCourt != null) {
      widget.onBookCourt!(id);
      return;
    }
    await open(
      SmartBooking(
        userId: widget.userId,
        initialCourt: id,
        onLogout: () async {
          Navigator.of(context).popUntil((route) => route.isFirst);
          await widget.onLogout();
        },
      ),
    );
    if (mounted) {
      ref.invalidate(_taken);
      ref.invalidate(activeCourtsProvider);
    }
  }

  void _showHourlyWeather(
    BuildContext context,
    DateTime now,
    Map<String, ForecastHour> data,
  ) {
    HapticFeedback.selectionClick();
    final todayKey = BinaMudaLoc.dateKey(now);
    final hours = [
      for (var h = 7; h <= 22; h++)
        (
          hour: h,
          forecast: data['${todayKey}T${h.toString().padLeft(2, '0')}:00'],
        ),
    ];
    final text = Theme.of(context).textTheme;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 20,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Prakiraan Per Jam · Pangkalpinang',
                            style: text.titleLarge,
                          ),
                          Text(
                            DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(now),
                            style: text.bodySmall?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: data.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.cloud_off_rounded,
                                size: 36,
                                color: AppTheme.textSecondary,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Data prakiraan cuaca belum tersedia.',
                                style: text.bodyMedium?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: hours.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, index) {
                            final item = hours[index];
                            final isCurrent = item.hour == now.hour;
                            final rain = item.forecast?.rain;
                            final temp = item.forecast?.temperature?.round();
                            final highRain = rain != null && rain > 60;
                            final weatherIcon = highRain
                                ? Icons.thunderstorm_outlined
                                : (rain != null && rain >= 30)
                                ? Icons.cloud_outlined
                                : item.hour >= 18
                                ? Icons.nights_stay_outlined
                                : Icons.wb_sunny_outlined;
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: isCurrent
                                    ? AppTheme.accentSurface
                                    : AppTheme.surfaceElevated,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isCurrent
                                      ? AppTheme.primary
                                      : highRain
                                      ? AppTheme.warning.withValues(alpha: .45)
                                      : AppTheme.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 68,
                                    child: Text(
                                      clock(item.hour),
                                      style: text.titleSmall?.copyWith(
                                        color: isCurrent
                                            ? AppTheme.primary
                                            : AppTheme.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    weatherIcon,
                                    size: 18,
                                    color: highRain
                                        ? AppTheme.warning
                                        : isCurrent
                                        ? AppTheme.primary
                                        : AppTheme.textSecondary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      rain == null
                                          ? 'Peluang hujan –'
                                          : 'Hujan $rain%${highRain ? ' · Waspada' : ''}',
                                      style: text.bodyMedium?.copyWith(
                                        color: highRain
                                            ? AppTheme.warning
                                            : AppTheme.textSecondary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    temp == null ? '–°C' : '$temp°C',
                                    style: text.titleMedium?.copyWith(
                                      color: isCurrent
                                          ? AppTheme.primary
                                          : AppTheme.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final today = DateUtils.dateOnly(now);
    final text = Theme.of(context).textTheme;
    final courts = ref.watch(activeCourtsProvider);
    final forecast = ref.watch(forecastProvider);
    final forecastMap = forecast.asData?.value ?? const <String, ForecastHour>{};
    final weather = forecastMap[DateFormat("yyyy-MM-dd'T'HH:00").format(now)];
    final tickets = ref.watch(ticketsProvider(widget.userId));
    final active =
        (tickets.asData?.value ?? <Ticket>[])
            .where(
              (t) =>
                  ['pending_dp', 'dp_paid', 'checked_in'].contains(t.status) &&
                  (t.date.isAfter(today) ||
                      t.date == today && t.end > now.hour),
            )
            .toList()
          ..sort(
            (a, b) => a.date == b.date
                ? a.start.compareTo(b.start)
                : a.date.compareTo(b.date),
          );
    final next = active.firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.sports_basketball_rounded,
              color: AppTheme.primary,
              size: 24,
            ),
            SizedBox(width: 10),
            Text('BinaMuda Hoops'),
          ],
        ),
        actions: widget.embedded
            ? null
            : [
                IconButton(
                  tooltip: 'Riwayat booking',
                  icon: const Icon(Icons.confirmation_number_outlined),
                  onPressed: () => open(
                    TicketHistory(
                      userId: widget.userId,
                      onBack: () => Navigator.pop(context),
                      onOpen: ticket,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Keluar',
                  icon: const Icon(Icons.logout_rounded),
                  onPressed: widget.onLogout,
                ),
              ],
      ),
      body: SafeArea(
        bottom: !widget.embedded,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(_taken);
                ref.invalidate(forecastProvider);
                ref.invalidate(ticketsProvider(widget.userId));
                await ref
                    .refresh(activeCourtsProvider.future)
                    .then<void>((_) {}, onError: (_) {});
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                controller: scroll,
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  widget.embedded ? AppTheme.navClearance : 32,
                ),
                children: [
                  _EntranceSlide(
                    delayMs: 0,
                    child: _WeatherBanner(
                      now: now,
                      weather: weather,
                      isLoading: forecast.isLoading,
                      onTap: () => _showHourlyWeather(context, now, forecastMap),
                    ),
                  ),
                  if (next != null) ...[
                    const SizedBox(height: 16),
                    _EntranceSlide(
                      delayMs: 60,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.navy.withValues(alpha: .22),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Material(
                          color: AppTheme.navy,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ticket(next.id);
                            },
                            child: CustomPaint(
                              painter: CourtLines(true, null),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 16,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 46,
                                      height: 46,
                                      decoration: BoxDecoration(
                                        color: AppTheme.primary,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Icon(
                                        Icons.qr_code_rounded,
                                        color: AppTheme.white,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'TIKET AKTIF · ${active.length}',
                                            style: text.labelSmall?.copyWith(
                                              color: AppTheme.chartBar,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: .6,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            next.court,
                                            style: text.titleMedium?.copyWith(
                                              color: AppTheme.white,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            '${next.day} · ${next.time}',
                                            style: text.bodySmall?.copyWith(
                                              color: AppTheme.white.withValues(
                                                alpha: .76,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                next.label,
                                                style: text.labelMedium
                                                    ?.copyWith(
                                                      color: AppTheme.primary,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                              if (next.countdownLabel(now)
                                                  case final countdown?)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: AppTheme.white
                                                        .withValues(alpha: .14),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    countdown,
                                                    style: text.labelSmall
                                                        ?.copyWith(
                                                          color: AppTheme.white,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: AppTheme.white,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ] else if (tickets.hasError)
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(ticketsProvider(widget.userId)),
                      child: const Text('Muat ulang tiket aktif'),
                    ),
                  const SizedBox(height: 24),
                  _EntranceSlide(
                    delayMs: 110,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Pilih lapangan', style: text.headlineLarge),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in const [
                              ('all', 'Semua'),
                              ('indoor', 'Indoor'),
                              ('outdoor', 'Outdoor'),
                            ])
                              ChoiceChip(
                                label: Text(item.$2),
                                showCheckmark: false,
                                selected: filter == item.$1,
                                onSelected: (_) {
                                  HapticFeedback.selectionClick();
                                  setState(() => filter = item.$1);
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ...courts.when<List<Widget>>(
                    loading: () => const [
                      SkeletonCard(hasMedia: true, lines: 2),
                      SizedBox(height: 16),
                      SkeletonCard(hasMedia: true, lines: 2),
                    ],
                    error: (_, _) => [
                      TextButton(
                        onPressed: () => ref.invalidate(activeCourtsProvider),
                        child: const Text('Muat ulang lapangan'),
                      ),
                    ],
                    data: (rows) {
                      final visible = rows
                          .where((c) => filter == 'all' || c['type'] == filter)
                          .toList();
                      return [
                        if (visible.isEmpty)
                          const Text(
                            'Tidak ada lapangan aktif untuk pilihan ini.',
                          ),
                        for (var i = 0; i < visible.length; i++)
                          _EntranceSlide(
                            delayMs: 150 + i * 70,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: _CourtShowcaseCard(
                                court: visible[i],
                                scroll: scroll,
                                now: now,
                                today: today,
                                onBook: () => book(visible[i]['id']),
                                onDetail: () {
                                  HapticFeedback.selectionClick();
                                  open(CourtDetail(court: visible[i]));
                                },
                              ),
                            ),
                          ),
                      ];
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WeatherBanner extends StatelessWidget {
  const _WeatherBanner({
    required this.now,
    required this.weather,
    required this.isLoading,
    required this.onTap,
  });

  final DateTime now;
  final ForecastHour? weather;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final rain = weather?.rain;
    final temp = weather?.temperature?.round();
    final warn = rain != null && rain > 60;
    final icon = warn
        ? Icons.thunderstorm_outlined
        : (rain != null && rain >= 30)
        ? Icons.cloud_outlined
        : now.hour >= 18
        ? Icons.nights_stay_outlined
        : Icons.wb_sunny_outlined;

    return Semantics(
      button: true,
      label:
          'Cuaca Pangkalpinang, ketuk untuk melihat prakiraan suhu dan peluang hujan per jam',
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: (warn ? AppTheme.warning : AppTheme.primary)
                          .withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: (warn ? AppTheme.warning : AppTheme.primary)
                            .withValues(alpha: .35),
                      ),
                    ),
                    child: Icon(
                      icon,
                      color: warn ? AppTheme.warning : AppTheme.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pangkalpinang · ${DateFormat('EEE, d MMM', 'id').format(now)}',
                          style: text.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          weather == null
                              ? isLoading
                                    ? 'Memuat cuaca…'
                                    : 'Cuaca belum tersedia'
                              : '${temp ?? '–'}°C · Peluang hujan ${rain ?? '–'}%',
                          style: text.bodyMedium?.copyWith(
                            color: warn
                                ? AppTheme.warning
                                : AppTheme.textSecondary,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Per jam',
                          style: text.labelSmall?.copyWith(
                            color: AppTheme.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: AppTheme.primary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CourtShowcaseCard extends ConsumerStatefulWidget {
  const _CourtShowcaseCard({
    required this.court,
    required this.scroll,
    required this.now,
    required this.today,
    required this.onBook,
    required this.onDetail,
  });

  final Map<String, dynamic> court;
  final ScrollController scroll;
  final DateTime now;
  final DateTime today;
  final VoidCallback onBook;
  final VoidCallback onDetail;

  @override
  ConsumerState<_CourtShowcaseCard> createState() => _CourtShowcaseCardState();
}

class _CourtShowcaseCardState extends ConsumerState<_CourtShowcaseCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.court;
    final text = Theme.of(context).textTheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final indoor = c['type'] == 'indoor';
    final hasPhoto = hasOutdoorPhoto(c) || isBinamudaIndoor(c);

    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: !reduced && _pressed ? 0.985 : 1.0,
        duration: reduced ? Duration.zero : const Duration(milliseconds: 130),
        curve: Curves.easeOutCubic,
        child: GlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasPhoto)
                SizedBox(
                  height: 152,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ListenableBuilder(
                        listenable: widget.scroll,
                        builder: (_, child) {
                          final offset = reduced || !widget.scroll.hasClients
                              ? 0.0
                              : (widget.scroll.offset * .12 - 20).clamp(
                                  -26.0,
                                  26.0,
                                );
                          final scale = reduced || !widget.scroll.hasClients
                              ? 1.0
                              : (1.04 +
                                        (widget.scroll.offset.abs() * 0.00015))
                                    .clamp(1.04, 1.09);
                          return ClipRect(
                            child: OverflowBox(
                              maxHeight: 220,
                              child: Transform.translate(
                                offset: Offset(0, offset),
                                child: Transform.scale(
                                  scale: scale,
                                  child: child,
                                ),
                              ),
                            ),
                          );
                        },
                        child: Image.asset(
                          isBinamudaIndoor(c)
                              ? 'assets/images/indoor-front.png'
                              : 'assets/images/outdoor.png',
                          height: 220,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          semanticLabel: isBinamudaIndoor(c)
                              ? 'Ilustrasi GOR Binamuda'
                              : 'Lapangan outdoor',
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              AppTheme.navy.withValues(alpha: .06),
                              AppTheme.navy.withValues(alpha: .36),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 12,
                        left: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.navy.withValues(alpha: .86),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                indoor
                                    ? Icons.roofing_rounded
                                    : Icons.wb_sunny_outlined,
                                size: 14,
                                color: AppTheme.primary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                indoor ? 'Indoor' : 'Outdoor',
                                style: text.labelSmall?.copyWith(
                                  color: AppTheme.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 12,
                        right: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surface.withValues(alpha: .94),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${formatRupiah(c['hourly_rate'])}/jam',
                            style: text.labelSmall?.copyWith(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              CustomPaint(
                painter: CourtLines(true, reduced ? null : widget.scroll),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!hasPhoto)
                        Text(
                          indoor ? 'Indoor' : 'Outdoor',
                          style: text.labelLarge?.copyWith(
                            color: AppTheme.primary,
                          ),
                        ),
                      Text(c['name'], style: text.headlineSmall),
                      const SizedBox(height: 6),
                      Text(
                        'Reguler ${formatRupiah(c['hourly_rate'])}/jam',
                        style: text.bodyMedium?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ref
                          .watch(_taken((c['id'] as String, widget.today)))
                          .when(
                            loading: () => const Padding(
                              padding: EdgeInsets.only(top: 4),
                              child: ShimmerBox(
                                width: 190,
                                height: 14,
                                radius: 6,
                              ),
                            ),
                            error: (_, _) => Text(
                              'Ketersediaan belum diketahui',
                              style: text.bodySmall?.copyWith(
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            data: (slots) {
                              final left = remainingHours(
                                widget.now.hour,
                                slots,
                              );
                              final ratio = (left / 15).clamp(0.0, 1.0);
                              final barColor = left >= 5
                                  ? AppTheme.success
                                  : left > 0
                                  ? AppTheme.warning
                                  : AppTheme.danger;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        left > 0
                                            ? Icons.event_available_rounded
                                            : Icons.event_busy_rounded,
                                        size: 16,
                                        color: barColor,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          '$left dari 15 slot tersedia hari ini',
                                          style: text.titleSmall?.copyWith(
                                            color: left > 0
                                                ? AppTheme.textPrimary
                                                : AppTheme.dangerText,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: Container(
                                      height: 6,
                                      color: AppTheme.surfaceElevated,
                                      alignment: Alignment.centerLeft,
                                      child: TweenAnimationBuilder<double>(
                                        tween: Tween(end: ratio),
                                        duration: reduced
                                            ? Duration.zero
                                            : const Duration(milliseconds: 360),
                                        curve: Curves.easeOutCubic,
                                        builder: (_, v, _) =>
                                            FractionallySizedBox(
                                              widthFactor: v,
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: barColor,
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                ),
                                              ),
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: widget.onBook,
                            icon: const Icon(
                              Icons.calendar_today_rounded,
                              size: 16,
                            ),
                            label: const Text('Pilih jadwal'),
                          ),
                          OutlinedButton.icon(
                            onPressed: widget.onDetail,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: AppTheme.border),
                            ),
                            icon: const Icon(Icons.view_in_ar_rounded, size: 18),
                            label: const Text('Detail 3D'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EntranceSlide extends StatelessWidget {
  const _EntranceSlide({required this.child, this.delayMs = 0});

  final Widget child;
  final int delayMs;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final totalMs = 280 + delayMs;
    final startFrac = delayMs / totalMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Interval(startFrac.clamp(0.0, 0.7), 1.0, curve: Curves.easeOutCubic),
      builder: (_, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 14),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
