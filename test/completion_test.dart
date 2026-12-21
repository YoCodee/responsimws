import 'package:binamuda_hoops/features/admin/admin_data.dart';
import 'package:binamuda_hoops/features/admin/manage_courts/catalog.dart';
import 'package:binamuda_hoops/features/booking/booking_entry.dart';
import 'package:binamuda_hoops/features/booking/booking_service.dart';
import 'package:binamuda_hoops/features/booking/smart_booking.dart';
import 'package:binamuda_hoops/features/court_detail/court_detail.dart';
import 'package:binamuda_hoops/features/home/player_home.dart';
import 'package:binamuda_hoops/features/ticket/ticket_data.dart';
import 'package:binamuda_hoops/core/utils/pricing_calculator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Admin extends Fake implements AdminService {
  RowData? saved;
  String? updated;
  @override
  Future<List<RowData>> catalog(bool court) async => court
      ? []
      : [
          {'id': 'ball', 'name': 'Bola', 'price': 15000, 'stock': 8},
        ];
  @override
  Future<void> saveCatalog(bool court, String? id, RowData fields) async {
    saved = fields;
    updated = id;
  }
}

class _Booking extends Fake implements BookingService {
  @override
  Future<List<RowData>> courts() async => [
    for (final type in ['indoor', 'outdoor'])
      {
        'id': type,
        'name': type == 'indoor' ? 'Court A' : 'Bina Muda Court B (Outdoor)',
        'type': type,
        'hourly_rate': 50000,
      },
  ];
  @override
  Future<List<Slot>> occupied(String courtId, DateTime date) async => [];
}

Future<void> show(
  WidgetTester tester,
  Widget child, {
  List<Override> overrides = const [],
}) async {
  await tester.binding.setSurfaceSize(const Size(320, 640));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: ThemeData.dark(),
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String label) async {
  final f = find.text(label).first;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  test('Slot WIB tidak menghitung jam lewat atau blokir ganda', () {
    expect(remainingHours(6, []), 15);
    expect(remainingHours(18, [Slot(19, 21), Slot(20, 21)]), 1);
    expect(remainingHours(21, []), 0);
  });
  testWidgets('Pendaftaran memvalidasi nama, email dan kata sandi', (
    tester,
  ) async {
    await show(tester, const PlayerLogin());
    await tap(tester, 'Daftar akun pemain');
    await tap(tester, 'Buat akun');
    expect(find.text('Isi nama lengkap.'), findsOneWidget);
    expect(find.text('Masukkan email yang valid.'), findsOneWidget);
    expect(find.text('Isi kata sandi.'), findsOneWidget);
  });
  testWidgets('Beranda menyaring lapangan dan membuka tiket aktif', (
    tester,
  ) async {
    final t = Ticket.fromRow({
      'id': 'one',
      'booking_code': 'BM-1',
      'status': 'dp_paid',
      'booking_date': DateTime.now()
          .add(const Duration(days: 2))
          .toIso8601String(),
      'start_hour': 7,
      'end_hour': 8,
      'total_price': 80000,
      'remaining_balance': 40000,
    }, 'Lapangan utama');
    await show(
      tester,
      PlayerHome(userId: 'p', onLogout: () async {}),
      overrides: [
        bookingProvider.overrideWithValue(_Booking()),
        forecastProvider.overrideWith((ref) async => {}),
        ticketsProvider('p').overrideWith((ref) => Stream.value([t])),
        ticketQrProvider.overrideWith((ref, code) async => null),
        playerCountProvider.overrideWith((ref, id) async => 10),
      ],
    );
    expect(find.text('Court A'), findsOneWidget);
    await tap(tester, 'Outdoor');
    expect(find.text('Court A'), findsNothing);
    expect(find.text('Bina Muda Court B (Outdoor)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Tiket aktif · 1'),
      -160,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, 'Tiket aktif · 1');
    expect(find.text('E-Ticket'), findsOneWidget);
  });
  testWidgets('Admin menambah lapangan dan menyembunyikan add-on', (
    tester,
  ) async {
    final admin = _Admin();
    await show(
      tester,
      const CatalogPage(),
      overrides: [adminServiceProvider.overrideWithValue(admin)],
    );
    await tap(tester, 'Tambah lapangan');
    Future<void> input(String field, String value) =>
        tester.enterText(find.byKey(ValueKey(field)), value);
    await input('name', 'Court C');
    await input('hourly_rate', '60000');
    await input('peak_rate', '70000');
    await input('floor', 'Kayu');
    await input('facilities', 'Tribun');
    await input('model_3d_url', 'https://example.org/x.glb');
    await tap(tester, 'Simpan');
    expect(admin.saved, isNull);
    await input('model_3d_url', '');
    await tap(tester, 'Simpan');
    expect(admin.saved?['hourly_rate'], 60000);
    expect(courtSpecs(admin.saved?['location_note']).floor, 'Kayu');
    await tap(tester, 'Add-on');
    await tap(tester, 'Bola');
    await input('stock', '0');
    await tap(tester, 'Simpan');
    await tap(tester, 'Sembunyikan');
    expect(admin.updated, 'ball');
    expect(admin.saved?['stock'], 0);
  });
}
