import 'package:binamuda_hoops/features/admin/admin_data.dart';
import 'package:binamuda_hoops/features/admin/qr_scanner/check_in.dart';
import 'package:binamuda_hoops/features/court_detail/court_detail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Admin extends Fake implements AdminService {
  String? decision;
  @override
  Future<RowData?> ticketByCode(String code) async {
    final date = wibDay(
      DateTime.now(),
    ).add(Duration(days: code == 'tomorrow' ? 1 : 0));
    return {
      'id': 'booking',
      'booking_code': code,
      'status': code == 'pending' ? 'pending_dp' : 'dp_paid',
      'booking_date': date.toIso8601String(),
      'court_id': 'A',
      'start_hour': 18,
      'end_hour': 20,
      'dp_amount': 90000,
      'remaining_balance': 90000,
      'total_price': 180000,
      'profiles': {'full_name': 'Raka Putra'},
      'courts': {'name': 'Court A'},
      'booking_addons': [
        {
          'qty': 1,
          'addons': {'name': 'Bola'},
        },
      ],
    };
  }

  @override
  Future<void> review(String id, String action, String? code) async {
    decision = '$id/$action/$code';
  }
}

void main() {
  testWidgets('Galeri indoor menampilkan empat sudut dan bisa diperbesar', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 320, height: 240, child: IndoorGallery()),
        ),
      ),
    );
    for (final name in [
      'Lapangan',
      'Ring',
      'Atap dan tribun',
      'Fasad ilustrasi',
    ]) {
      expect(find.textContaining(name), findsOneWidget);
      await tester.tap(find.byTooltip('Foto berikutnya'));
      await tester.pumpAndSettle();
    }
    await tester.tapAt(const Offset(160, 90));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });
  test('Viewer hanya membuka GLB dari bucket proyek', () {
    const path =
        'https://auoojrptpgqznjbbyxwe.supabase.co/storage/v1/object/public/models_3d/';
    expect(isCourtModel('${path}indoor.glb'), isTrue);
    for (final url in [
      null,
      'https://example.org/a.glb',
      '${path}../proof.glb',
      '${path}a.html',
    ]) {
      expect(isCourtModel(url), isFalse);
    }
  });
  testWidgets(
    'Check-in manual hanya menerima DP lunas hari ini setelah konfirmasi',
    (tester) async {
      final admin = _Admin();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [adminServiceProvider.overrideWithValue(admin)],
          child: const MaterialApp(
            locale: Locale('id', 'ID'),
            supportedLocales: [Locale('id', 'ID')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: CheckInPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final code in ['pending', 'tomorrow', 'today']) {
        await tester.enterText(find.byType(TextField), code);
        await tester.tap(find.text('Cari tiket'));
        await tester.pumpAndSettle();
        expect(find.text('Raka Putra'), findsOneWidget);
        expect(find.text('1 × Bola'), findsOneWidget);
        expect(find.textContaining('Sisa bayar Rp90.000'), findsOneWidget);
        expect(admin.decision, isNull);
        final confirm = find.text('Konfirmasi Check-In');
        expect(confirm, code == 'today' ? findsOneWidget : findsNothing);
        await tester.tap(code == 'today' ? confirm : find.text('Tutup'));
        await tester.pumpAndSettle();
      }
      expect(admin.decision, 'booking/checked_in/today');
    },
  );
}
