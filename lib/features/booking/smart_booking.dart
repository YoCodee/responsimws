import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/bina_muda_loc.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/copy_text.dart';
import '../../core/utils/currency_helper.dart';
import '../../core/utils/pricing_calculator.dart';
import '../../core/services/weather_service.dart';
import '../../core/widgets/primary_cta_button.dart';
import '../../core/widgets/glass_card.dart';
import 'booking_service.dart';
import '../court_detail/court_detail.dart';
import '../ticket/ticket_data.dart';
import '../ticket/ticket_pages.dart';
import 'time_slot_grid.dart';

final proofPickerProvider = Provider(
  (ref) =>
      () => ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        imageQuality: 90,
      ),
);
final activeCourtsProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(bookingProvider).courts(),
);
final _addons = FutureProvider.autoDispose(
  (ref) => ref.watch(bookingProvider).addons(),
);
final forecastProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(weatherProvider).forecast(),
);
final _schedule = FutureProvider.autoDispose
    .family<({List<Slot> taken, bool peak}), (String, DateTime)>((
      ref,
      key,
    ) async {
      final service = ref.watch(bookingProvider);
      final holidays = ref.watch(holidayProvider);
      final (taken, peak) = await (
        service.occupied(key.$1, key.$2),
        holidays.isPeak(key.$2),
      ).wait;
      return (taken: taken, peak: peak);
    });

DateTime get _now => DateTime.now().toUtc().add(const Duration(hours: 7));
DateTime get _today => DateUtils.dateOnly(_now);
typedef _Row = Map<String, dynamic>;

class SmartBooking extends ConsumerStatefulWidget {
  const SmartBooking({
    super.key,
    required this.userId,
    required this.onLogout,
    this.initialCourt,
    this.embedded = false,
    this.courtRequestTick = 0,
    this.onOpenTickets,
  });
  final String? initialCourt;
  final String userId;
  final Future<void> Function() onLogout;
  final bool embedded;
  final int courtRequestTick;
  final VoidCallback? onOpenTickets;
  @override
  ConsumerState<SmartBooking> createState() => _SmartBookingState();
}

class _SmartBookingState extends ConsumerState<SmartBooking> {
  int step = 0, players = 10;
  String? courtId;
  DateTime date = _today.add(Duration(days: _now.hour >= 21 ? 1 : 0));
  Slot? slot;
  final quantities = <String, int>{};
  final scroll = ScrollController();
  Uint8List? proof;
  String? mime, path, receipt, error;
  bool history = false;
  bool busy = false;
  late final Timer timer;
  bool get uncertain => path != null;
  @override
  void initState() {
    super.initState();
    courtId = widget.initialCourt;
    timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!busy && !uncertain && step == 0 && receipt == null && !history) {
        ref.invalidate(_schedule);
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant SmartBooking oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.courtRequestTick != oldWidget.courtRequestTick &&
        widget.initialCourt != null &&
        !busy &&
        !uncertain) {
      receipt = null;
      history = false;
      changeSchedule(widget.initialCourt!, date);
    }
  }

  @override
  void dispose() {
    timer.cancel();
    scroll.dispose();
    super.dispose();
  }

  void go(int next) {
    setState(() {
      step = next;
      error = null;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void changeSchedule(String id, DateTime day) {
    setState(() {
      courtId = id;
      date = day;
      slot = null;
      quantities.clear();
      proof = null;
    });
    go(0);
  }

  Future<void> pickDay(String id) async {
    final today = _today;
    final day = await showDatePicker(
      context: context,
      firstDate: today,
      initialDate: date.isBefore(today) ? today : date,
      lastDate: DateTime(today.year + 1, 12, 31),
    );
    if (mounted && day != null && day != date) changeSchedule(id, day);
  }

  Future<void> pickProof() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await ref.read(proofPickerProvider)();
      if (file == null) return;
      if (await file.length() > 10 * 1024 * 1024)
        throw const FormatException('Ukuran foto maksimal 10 MB.');
      final bytes = await file.readAsBytes();
      bool starts(List<int> sig) =>
          bytes.length >= sig.length &&
          sig.asMap().entries.every((e) => bytes[e.key] == e.value);
      final type = starts([255, 216, 255])
          ? 'jpeg'
          : starts([137, 80, 78, 71, 13, 10, 26, 10])
          ? 'png'
          : starts([82, 73, 70, 70]) &&
                bytes.length > 12 &&
                String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP'
          ? 'webp'
          : null;
      if (type == null)
        throw const FormatException('Pilih file JPEG, PNG, atau WebP.');
      if (mounted)
        setState(() {
          proof = bytes;
          mime = type;
        });
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is FormatException
              ? e.message
              : 'Foto gagal dibuka. Pilih kembali.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit(String id, Quote quote, String note) async {
    if (busy || proof == null) return;
    final service = ref.read(bookingProvider);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (path == null) {
        final filename =
            '${widget.userId}/${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}.$mime';
        await service.upload(filename, proof!, 'image/$mime');
        path = filename;
      }
      final booking = await service.reserve(
        courtId: id,
        date: date,
        slot: slot!,
        proofPath: path!,
        quote: quote,
        quantities: quantities,
        weatherNote: note,
      );
      if (!mounted) return;
      unawaited(rememberPlayers(booking, players));
      ref.invalidate(ticketsProvider(widget.userId));
      ref.invalidate(_schedule);
      ref.invalidate(forecastProvider);
      setState(() {
        receipt = booking;
        slot = null;
        quantities.clear();
        step = 0;
        path = null;
        proof = null;
      });
    } on PostgrestException catch (e) {
      final failedPath = path;
      if (e.code == 'P0001' || e.code == 'PGRST202') {
        path = null;
        if (failedPath != null) {
          try {
            await service.removeUnused(failedPath);
          } catch (_) {
            /* Storage may already have removed it. */
          }
        }
      }
      if (!mounted) return;
      if ([
        'slot_unavailable',
        'slot_in_past',
        'court_unavailable',
        'price_changed',
        'insufficient_stock',
        'invalid_quantity',
        'unknown_addon',
      ].contains(e.message)) {
        slot = null;
        quantities.clear();
        ref.invalidate(_schedule((id, date)));
        ref.invalidate(activeCourtsProvider);
        ref.invalidate(_addons);
        go(0);
      }
      setState(
        () => error = switch (e.message) {
          'slot_unavailable' ||
          'slot_in_past' => 'Jam sudah tidak tersedia. Pilih jam lain.',
          'price_changed' || 'court_unavailable' =>
            'Lapangan atau tarif berubah. Periksa jadwal kembali.',
          'insufficient_stock' ||
          'invalid_quantity' ||
          'unknown_addon' => 'Stok berubah. Periksa kembali pilihan tambahan.',
          'proof_missing' => 'Bukti belum tersedia. Coba unggah lagi.',
          _ =>
            uncertain
                ? 'Konfirmasi tertunda. Coba lagi dengan bukti yang sama.'
                : 'Booking gagal. Periksa data dan coba lagi.',
        },
      );
    } catch (_) {
      if (mounted)
        setState(
          () => error = uncertain
              ? 'Konfirmasi belum diterima. Coba lagi tanpa mengunggah ulang.'
              : 'Unggahan gagal. Periksa koneksi dan coba lagi.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (receipt != null) {
      return TicketPage(
        userId: widget.userId,
        bookingId: receipt!,
        initialPlayers: history ? null : players,
        onBack: () => setState(() {
          receipt = null;
          if (!history) players = 10;
        }),
        onHistory: history
            ? null
            : () {
                if (widget.onOpenTickets != null) {
                  setState(() {
                    receipt = null;
                    players = 10;
                  });
                  widget.onOpenTickets!();
                  return;
                }
                setState(() {
                  receipt = null;
                  players = 10;
                  history = true;
                });
              },
      );
    }
    final courts = ref.watch(activeCourtsProvider);
    if (history) {
      // Keep draft prices, extras and forecast alive while inspecting tickets.
      ref.watch(_addons);
      ref.watch(forecastProvider);
      final selected = courtId ?? courts.asData?.value.firstOrNull?['id'];
      if (selected != null) ref.watch(_schedule((selected as String, date)));
      return TicketHistory(
        userId: widget.userId,
        onBack: () => setState(() => history = false),
        onOpen: (id) => setState(() => receipt = id),
      );
    }
    return PopScope(
      canPop: step == 0 && !busy && !uncertain,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy && !uncertain && step > 0) go(step - 1);
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppTheme.background,
          leading: step > 0
              ? IconButton(
                  tooltip: 'Kembali',
                  onPressed: busy || uncertain ? null : () => go(step - 1),
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : !widget.embedded && Navigator.canPop(context)
              ? const BackButton()
              : const Icon(
                  Icons.sports_basketball_rounded,
                  color: AppTheme.primary,
                ),
          title: Text(widget.embedded ? 'Booking Cepat' : 'BinaMuda Hoops'),
          actions: widget.embedded
              ? null
              : [
                  IconButton(
                    tooltip: 'Riwayat booking',
                    onPressed: busy || uncertain
                        ? null
                        : () => setState(() => history = true),
                    icon: const Icon(Icons.confirmation_number_outlined),
                  ),
                  IconButton(
                    tooltip: 'Keluar',
                    onPressed: busy || uncertain ? null : widget.onLogout,
                    icon: const Icon(Icons.logout_rounded),
                  ),
                ],
        ),
        body: SafeArea(
          bottom: !widget.embedded,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: courts.when(
                data: (list) => list.isEmpty
                    ? _retry(
                        'Belum ada lapangan aktif.',
                        () => ref.invalidate(activeCourtsProvider),
                      )
                    : _content(list),
                error: (_, _) => _retry(
                  'Lapangan gagal dimuat.',
                  () => ref.invalidate(activeCourtsProvider),
                ),
                loading: _loading,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _loading() => const Center(child: CircularProgressIndicator());
  Widget _retry(String message, VoidCallback action) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message),
        TextButton(onPressed: action, child: const Text('Coba lagi')),
      ],
    ),
  );
  TextTheme get text => Theme.of(context).textTheme;
  Widget _content(List<_Row> courts) {
    final court = courts.firstWhere(
      (c) => c['id'] == courtId,
      orElse: () => courts.first,
    );
    final String id = court['id'];
    final schedule = ref.watch(_schedule((id, date)));
    final addons = ref.watch(_addons);
    final forecast = ref.watch(forecastProvider);
    final day = DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(date);
    final data = schedule.asData?.value;
    final now = _now;
    final locked = {
      for (var h = 7; h <= 21; h++)
        if (date.isBefore(_today) ||
            DateUtils.isSameDay(date, now) && h <= now.hour ||
            (data?.taken.any((s) => h >= s.start && h < s.end) ?? false))
          h,
    };
    final chosen = slot;
    final valid =
        chosen != null &&
        !locked.any((h) => h >= chosen.start && h < chosen.end);
    final items = addons.asData?.value ?? [];
    final peak = data?.peak ?? false;
    final quote = chosen == null
        ? null
        : PricingCalculator(
            hourlyRate: court['hourly_rate'],
            peakRate: court['peak_rate'],
            lightingFeePerHour: court['lighting_fee_per_hour'] ?? 0,
          ).calculate(
            slot: chosen,
            peak: peak,
            players: players,
            addons: [
              for (final a in items)
                if ((quantities[a['id']] ?? 0) > 0)
                  (price: a['price'] as int, qty: quantities[a['id']]!),
            ],
          );
    final weather = chosen == null
        ? null
        : WeatherService.summary(
            forecast.asData?.value ?? {},
            date,
            chosen,
            outdoor: court['type'] == 'outdoor',
          );
    final canNext = chosen == null || quote == null || weather == null
        ? false
        : step == 0
        ? valid && data != null
        : step == 1
        ? addons.hasValue && !forecast.isLoading
        : proof != null;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Row(
            children: [
              for (int i = 0; i < 3; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    height: 4,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      color: i <= step ? AppTheme.primary : AppTheme.border,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: AbsorbPointer(
            absorbing: busy || uncertain,
            child: RefreshIndicator(
              notificationPredicate: (n) => step == 0 && n.depth == 0,
              onRefresh: () async {
                ref.invalidate(forecastProvider);
                ref.invalidate(_addons);
                try {
                  final key = _schedule((id, date));
                  ref.invalidate(key);
                  await ref.read(key.future);
                } catch (_) {
                  // The schedule shows its own retry action.
                }
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                children: [
                  Text(
                    ['Pilih jadwal', 'Atur sesi', 'Konfirmasi booking'][step],
                    style: text.headlineLarge,
                  ),
                  const SizedBox(height: 16),
                  if (step == 0) ...[
                    if (forecast.asData?.value[DateFormat(
                          "yyyy-MM-dd'T'HH:00",
                        ).format(now)]
                        case final weather?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Pangkalpinang · ${weather.temperature?.round() ?? '–'}°C · Peluang hujan ${weather.rain ?? '–'}%',
                        ),
                      )
                    else if (!forecast.isLoading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text('Cuaca Pangkalpinang belum tersedia.'),
                      ),
                    _courtPicker(courts, id),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => pickDay(id),
                      style: OutlinedButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        backgroundColor: AppTheme.surface,
                        foregroundColor: AppTheme.textPrimary,
                        minimumSize: const Size(48, 52),
                        side: const BorderSide(color: AppTheme.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(
                        Icons.calendar_month_outlined,
                        color: AppTheme.primary,
                      ),
                      label: Text(day),
                    ),
                    const SizedBox(height: 20),
                    Text('Jam mulai · WIB', style: text.titleLarge),
                    const SizedBox(height: 10),
                    schedule.when(
                      loading: _loading,
                      error: (_, _) => _retry(
                        'Jadwal atau tarif belum tersedia.',
                        () => ref.invalidate(_schedule((id, date))),
                      ),
                      data: (d) => TimeSlotGrid(
                        locked: locked,
                        peak: d.peak,
                        selected: valid ? chosen : null,
                        onSelect: (h) => setState(() {
                          slot = Slot(h, h + 1);
                          error = null;
                        }),
                      ),
                    ),
                  ] else if (chosen != null && quote != null) ...[
                    Text(court['name'], style: text.titleMedium),
                    Text(
                      '$day · ${clock(chosen.start)}–${clock(chosen.end)} WIB',
                    ),
                    const SizedBox(height: 20),
                    if (step == 1 && weather != null) ...[
                      if (forecast.isLoading)
                        const LinearProgressIndicator()
                      else
                        _weather(weather.note, weather.warn, courts),
                      const SizedBox(height: 18),
                      _cost(
                        peak ? 'Tarif akhir pekan / libur' : 'Tarif normal',
                        quote.rent,
                      ),
                      _cost(
                        'Lampu · ${chosen.lightingHours} jam',
                        quote.lighting,
                      ),
                      const Divider(height: 32),
                      Text('Tambahan', style: text.titleLarge),
                      addons.when(
                        loading: _loading,
                        error: (_, _) => _retry(
                          'Tambahan gagal dimuat.',
                          () => ref.invalidate(_addons),
                        ),
                        data: (rows) => Column(
                          children: [for (final item in rows) _addon(item)],
                        ),
                      ),
                    ] else
                      ..._payment(quote),
                  ],
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            widget.embedded ? AppTheme.navClearance - 8 : 12,
          ),
          child: AnimatedSize(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null)
                  Text(error!, style: const TextStyle(color: AppTheme.warning)),
                if (step == 0 && valid) ...[
                  const SizedBox(height: 8),
                  _counter(
                    'Durasi',
                    '${chosen.hours} jam',
                    chosen.hours > 1
                        ? () {
                            HapticFeedback.selectionClick();
                            setState(
                              () => slot = Slot(chosen.start, chosen.end - 1),
                            );
                          }
                        : null,
                    chosen.end < 22 && !locked.contains(chosen.end)
                        ? () {
                            HapticFeedback.selectionClick();
                            setState(
                              () => slot = Slot(chosen.start, chosen.end + 1),
                            );
                          }
                        : null,
                  ),
                ],
                if (quote != null && chosen != null && step < 2)
                  _cost(
                    step == 0
                        ? '${clock(chosen.start)}–${clock(chosen.end)} WIB'
                        : 'Total',
                    quote.total,
                  ),
                PrimaryCTAButton(
                  label: uncertain
                      ? 'Coba konfirmasi lagi'
                      : [
                          'Lanjut ke tambahan',
                          'Tinjau pembayaran',
                          'Kirim bukti dan pesan',
                        ][step],
                  isLoading: busy,
                  onPressed: !canNext
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          step == 2
                              ? submit(id, quote, weather.note)
                              : go(step + 1);
                        },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _courtPicker(List<_Row> courts, String selected) {
    return LayoutBuilder(
      builder: (context, box) {
        final width =
            box.maxWidth < 310 ||
                MediaQuery.textScalerOf(context).scale(16) > 21
            ? box.maxWidth
            : (box.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final c in courts)
              SizedBox(
                width: width,
                child: Semantics(
                  selected: c['id'] == selected,
                  button: true,
                  child: Material(
                    color: c['id'] == selected
                        ? AppTheme.accentSurface
                        : AppTheme.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: c['id'] == selected
                            ? AppTheme.primary
                            : AppTheme.border,
                        width: 1.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        if (c['id'] != selected) {
                          HapticFeedback.selectionClick();
                          changeSchedule(c['id'], date);
                        }
                      },
                      child: CustomPaint(
                        painter: CourtLines(
                          c['id'] == selected,
                          MediaQuery.disableAnimationsOf(context)
                              ? null
                              : scroll,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    c['type'] == 'indoor'
                                        ? Icons.roofing_rounded
                                        : Icons.wb_sunny_outlined,
                                    color: c['id'] == selected
                                        ? AppTheme.primary
                                        : AppTheme.muted,
                                  ),
                                  const Spacer(),
                                  if (c['id'] == selected)
                                    const Icon(
                                      Icons.check_circle,
                                      color: AppTheme.primary,
                                      size: 20,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                (c['name'] as String)
                                    .replaceFirst('Bina Muda ', '')
                                    .split(' (')
                                    .first,
                                style: text.titleLarge,
                              ),
                              Text(
                                c['type'] == 'indoor' ? 'Indoor' : 'Outdoor',
                                style: text.bodyMedium,
                              ),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => CourtDetail(court: c),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.view_in_ar_rounded,
                                  size: 18,
                                ),
                                label: const Text('Lihat 3D'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _counter(
    String title,
    String value,
    VoidCallback? minus,
    VoidCallback? plus,
  ) => Row(
    children: [
      Expanded(child: Text(title, style: text.titleMedium)),
      IconButton(
        tooltip: 'Kurangi $title',
        onPressed: minus,
        icon: const Icon(Icons.remove_circle_outline),
      ),
      Text(value, style: text.titleMedium),
      IconButton(
        tooltip: 'Tambah $title',
        onPressed: plus,
        color: AppTheme.primary,
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );
  Widget _addon(_Row item) {
    final String id = item['id'];
    final count = quantities[id] ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item['name']),
          _counter(
            formatRupiah(item['price']),
            '$count',
            count == 0
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      if (count == 1) {
                        quantities.remove(id);
                      } else {
                        quantities[id] = count - 1;
                      }
                    });
                  },
            count >= (item['stock'] ?? 0)
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    setState(() => quantities[id] = count + 1);
                  },
          ),
        ],
      ),
    );
  }

  Widget _weather(String note, bool warn, List<_Row> courts) {
    final indoor = courts.where((c) => c['type'] == 'indoor').firstOrNull;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                warn ? Icons.thunderstorm_outlined : Icons.cloud_outlined,
                color: warn ? AppTheme.warning : AppTheme.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  warn ? 'Waspada hujan' : 'Cuaca Pangkalpinang',
                  style: text.titleMedium?.copyWith(
                    color: warn ? AppTheme.warning : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(note),
          if (warn && indoor != null)
            TextButton(
              onPressed: () => changeSchedule(indoor['id'], date),
              child: const Text('Cek jadwal indoor'),
            ),
        ],
      ),
    );
  }

  Widget _animatedText(String value, TextStyle? style) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.2),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: Text(
        value,
        key: ValueKey(value),
        style: style?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _cost(String label, int amount) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(label),
        _animatedText(formatRupiah(amount), text.titleMedium),
      ],
    ),
  );
  List<Widget> _payment(Quote q) {
    final share = q.shares.first == q.shares.last
        ? formatRupiah(q.shares.first)
        : '${formatRupiah(q.shares.last)}–${formatRupiah(q.shares.first)}';
    return [
      GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cost('Sewa lapangan', q.rent),
            _cost('Lampu', q.lighting),
            _cost('Tambahan', q.extras),
            const Divider(height: 24),
            Text('Total sewa', style: text.bodyMedium),
            Align(
              alignment: Alignment.centerLeft,
              child: _animatedText(
                formatRupiah(q.total),
                text.headlineLarge?.copyWith(color: AppTheme.primary),
              ),
            ),
            _cost('DP 50%', q.deposit),
            _cost('Sisa di kasir', q.remaining),
          ],
        ),
      ),
      const SizedBox(height: 24),
      Text('Patungan tim', style: text.titleLarge),
      const SizedBox(height: 4),
      Semantics(
        liveRegion: true,
        child: Align(
          alignment: Alignment.centerLeft,
          child: _animatedText(
            '$players pemain · $share per orang',
            text.titleMedium?.copyWith(color: AppTheme.primary),
          ),
        ),
      ),
      Slider(
        min: 5,
        max: 15,
        divisions: 10,
        value: players.toDouble(),
        label: '$players pemain',
        semanticFormatterCallback: (v) => '${v.round()} pemain',
        onChanged: (v) {
          final next = v.round();
          if (next != players) {
            HapticFeedback.selectionClick();
            setState(() => players = next);
          }
        },
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Salin rincian patungan'),
          onPressed: () async {
            final split = formatPatungan(q.total, players);
            await copyText(
              context,
              'BinaMuda Hoops · ${DateFormat('d MMM yyyy', 'id_ID').format(date)} · ${clock(slot!.start)}–${clock(slot!.end)} WIB\nTotal ${formatRupiah(q.total)} · $split',
              'Rincian disalin',
            );
          },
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
                  Icons.account_balance_rounded,
                  size: 18,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Tujuan transfer DP', style: text.titleMedium),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.accentSurface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    BinaMudaLoc.bankName,
                    style: text.labelSmall?.copyWith(
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              BinaMudaLoc.accountNumber,
              style: text.headlineSmall?.copyWith(
                letterSpacing: 1.0,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              'a.n. ${BinaMudaLoc.accountHolder}',
              style: text.bodySmall?.copyWith(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => copyText(
                    context,
                    BinaMudaLoc.accountNumber,
                    'Nomor rekening disalin',
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Salin rekening'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => copyText(
                    context,
                    '${q.deposit}',
                    'Nominal DP ${formatRupiah(q.deposit)} disalin',
                  ),
                  icon: const Icon(Icons.payments_outlined, size: 16),
                  label: Text('Salin DP (${formatRupiah(q.deposit)})'),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      Text('Bukti transfer DP', style: text.titleLarge),
      Text(
        'Unggah foto transfer ${formatRupiah(q.deposit)}. JPEG, PNG, atau WebP hingga 10 MB.',
      ),
      if (proof != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Image.memory(
            proof!,
            height: 168,
            fit: BoxFit.contain,
            semanticLabel: 'Pratinjau bukti DP',
          ),
        ),
      OutlinedButton.icon(
        onPressed: pickProof,
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
        icon: const Icon(Icons.add_photo_alternate_outlined),
        label: Text(proof == null ? 'Pilih foto bukti' : 'Ganti foto'),
      ),
    ];
  }
}

class CourtLines extends CustomPainter {
  CourtLines(this.selected, this.scroll) : super(repaint: scroll);
  final ScrollController? scroll;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = (selected ? AppTheme.primary : AppTheme.navy).withValues(
        alpha: selected ? .18 : .08,
      );
    canvas.save();
    final shift = scroll?.hasClients == true
        ? scroll!.offset.clamp(-80, 240) * .15
        : 0.0;
    canvas.translate(size.width - 9, size.height * .68 + shift);
    canvas.rotate(-.32);
    canvas.drawLine(const Offset(0, -80), const Offset(0, 80), ink);
    canvas.drawRect(const Rect.fromLTWH(-39, -15, 39, 30), ink);
    canvas.drawCircle(const Offset(-39, 0), 12, ink);
    canvas.drawCircle(const Offset(-10, 0), 3, ink);
    canvas.drawArc(
      const Rect.fromLTWH(-66, -56, 112, 112),
      pi / 2,
      pi,
      false,
      ink,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CourtLines oldDelegate) =>
      oldDelegate.selected != selected || oldDelegate.scroll != scroll;
}
