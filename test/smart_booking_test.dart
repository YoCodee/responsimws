import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:binamuda_hoops/features/ticket/ticket_data.dart';
import 'package:binamuda_hoops/features/ticket/ticket_surface.dart';
import 'package:binamuda_hoops/core/services/holiday_service.dart';
import 'package:binamuda_hoops/core/services/weather_service.dart';
import 'package:binamuda_hoops/core/theme/app_theme.dart';
import 'package:binamuda_hoops/core/utils/pricing_calculator.dart';
import 'package:binamuda_hoops/features/booking/booking_service.dart';
import 'package:binamuda_hoops/features/booking/smart_booking.dart';
import 'package:binamuda_hoops/features/booking/time_slot_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

class _Service extends Fake implements BookingService {
  int uploads = 0, requests = 0;
  String? uploaded;
  @override
  Future<List<Map<String, dynamic>>> courts() async => [
    for (final type in ['indoor', 'outdoor'])
      {
        'id': type,
        'name': type == 'indoor' ? 'Court A' : 'Court B',
        'type': type,
        'hourly_rate': 50000,
        'peak_rate': 70000,
        'lighting_fee_per_hour': 15000,
      },
  ];
  @override
  Future<List<Map<String, dynamic>>> addons() async => [
    {'id': 'ball', 'name': 'Bola', 'stock': 2, 'price': 15000},
  ];
  @override
  Future<List<Slot>> occupied(String courtId, DateTime date) async => [
    Slot(7, 8),
  ];
  @override
  Future<void> upload(String path, Uint8List bytes, String mime) async {
    expect(path, startsWith('player/'));
    expect(mime, 'image/png');
    uploaded = path;
    uploads++;
  }

  @override
  Future<String> reserve({
    required String courtId,
    required DateTime date,
    required Slot slot,
    required String proofPath,
    required Quote quote,
    required Map<String, int> quantities,
    required String weatherNote,
  }) async {
    expect(courtId, 'outdoor');
    expect(quote.total, 100000);
    expect(quote.deposit, 50000);
    expect(quantities, {'ball': 1});
    expect(proofPath, uploaded);
    if (++requests == 1) throw Exception('timeout');
    return 'confirmed';
  }
}

class _Weather extends Fake implements WeatherService {
  @override
  Future<Map<String, ForecastHour>> forecast() async {
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    return {
      for (final offset in [0, 1])
        '${now.add(Duration(days: offset)).toIso8601String().split("T").first}T21:00':
            (temperature: 27.0, rain: 61),
    };
  }
}

class _Holiday extends Fake implements HolidayService {
  @override
  Future<bool> isPeak(DateTime day) async => true;
}

void main() {
  testWidgets('Jam terisi terkunci dan pilihan menandai seluruh durasi', (
    tester,
  ) async {
    int? tapped;
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TimeSlotGrid(
              locked: const {7, 10},
              peak: false,
              selected: Slot(8, 10),
              onSelect: (hour) => tapped = hour,
            ),
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('08.00 WIB, Dipilih'), findsOneWidget);
    expect(find.bySemanticsLabel('09.00 WIB, Dipilih'), findsOneWidget);
    expect(find.bySemanticsLabel('11.00 WIB, Happy Hour'), findsOneWidget);
    expect(find.bySemanticsLabel('16.00 WIB, Tersedia'), findsOneWidget);
    await tester.tap(find.text('07.00'));
    expect(tapped, isNull);
    await tester.tap(find.text('11.00'));
    expect(tapped, 11);
  });

  testWidgets('Booking outdoor, patungan, dan retry tanpa unggah ganda', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.runAsync(() async {
      AppTheme.dark;
      await GoogleFonts.pendingFonts();
    });
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final service = _Service();
    SharedPreferences.setMockInitialValues({});
    final changes = StreamController<List<Ticket>>.broadcast();
    addTearDown(changes.close);
    Ticket ticket(String status) => Ticket.fromRow({
      'id': 'confirmed',
      'booking_code': 'BM-12345678-1234-4321-1234-123456789012',
      'booking_date': '2027-01-01',
      'start_hour': 21,
      'end_hour': 22,
      'total_price': 100000,
      'remaining_balance': status == 'completed' ? 0 : 50000,
      'status': status,
    }, 'Bina Muda Court B (Outdoor)');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ticketsProvider('player').overrideWith((ref) async* {
            yield [ticket('pending_dp')];
            yield* changes.stream;
          }),
          ticketQrProvider.overrideWith((ref, code) async => null),
          bookingProvider.overrideWithValue(service),
          weatherProvider.overrideWithValue(_Weather()),
          holidayProvider.overrideWithValue(_Holiday()),
          proofPickerProvider.overrideWithValue(
            () async => XFile.fromData(
              base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
              ),
              name: 'dp.png',
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: const Locale('id', 'ID'),
          supportedLocales: const [Locale('id', 'ID')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: SmartBooking(userId: 'player', onLogout: () async {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Court B'));
    await tap(find.text('21.00'));
    await tap(find.text('Lanjut ke tambahan'));
    expect(find.text('Waspada hujan'), findsOneWidget);
    await tap(find.byTooltip('Tambah Rp15.000'));
    await tap(find.text('Tinjau pembayaran'));
    expect(find.textContaining('10 pemain'), findsOneWidget);
    final slider = find.byType(Slider);
    await tester.ensureVisible(slider);
    await tester.drag(slider, const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('10 pemain'), findsNothing);
    await tap(find.text('Pilih foto bukti'));
    await tap(find.text('Kirim bukti dan pesan'));
    await tap(find.text('Coba konfirmasi lagi'));
    expect(find.text('E-Ticket'), findsOneWidget);
    changes.add([ticket('pending_dp')]);
    await tester.pumpAndSettle();
    expect(find.text('Menunggu verifikasi DP'), findsOneWidget);
    expect(find.text('Rp50.000'), findsOneWidget);
    expect(find.text('Salin kode'), findsOneWidget);
    final touch = await tester.startGesture(
      tester.getTopLeft(find.byType(TicketSurface)) + const Offset(40, 60),
    );
    await tester.pumpAndSettle();
    final transform = find
        .descendant(
          of: find.byType(TicketSurface),
          matching: find.byType(Transform),
        )
        .first;
    expect(tester.widget<Transform>(transform).transform.isIdentity(), isFalse);
    await touch.up();
    await tester.pumpAndSettle();
    expect(tester.widget<Transform>(transform).transform.isIdentity(), isTrue);
    changes.add([ticket('dp_paid')]);
    await tester.pumpAndSettle();
    expect(find.text('DP lunas'), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(320, 640));
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final share = find.text('Salin patungan untuk WhatsApp');
    await tester.scrollUntilVisible(
      share,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(share);
    expect(copied, contains('Bina Muda Court B'));
    expect(copied, contains('Rp100.000'));
    expect(copied, isNot(contains('BM-')));
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.binding.setSurfaceSize(const Size(375, 812));
    await tester.pumpAndSettle();
    await tap(find.text('Riwayat'));
    expect(find.text('Riwayat booking'), findsOneWidget);
    await tap(find.text('Bina Muda Court B (Outdoor)'));
    changes.add([ticket('completed')]);
    await tester.pumpAndSettle();
    expect(find.text('Selesai'), findsOneWidget);
    expect(find.text('Rp0'), findsOneWidget);
    expect(find.text('Salin kode'), findsNothing);
    changes.add([ticket('cancelled')]);
    await tester.pumpAndSettle();
    expect(find.text('Dibatalkan'), findsOneWidget);
    expect(find.text('Salin patungan untuk WhatsApp'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Riwayat booking'), findsOneWidget);
    changes.add([]);
    await tester.pumpAndSettle();
    expect(find.text('Belum ada booking'), findsOneWidget);
    await tap(find.text('Pilih jadwal'));
    expect(find.text('Lanjut ke tambahan'), findsOneWidget);
    expect(service.uploads, 1);
    expect(service.requests, 2);
  });
}
