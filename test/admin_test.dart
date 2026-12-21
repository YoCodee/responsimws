import 'dart:convert';
import 'package:binamuda_hoops/core/theme/app_theme.dart';
import 'package:binamuda_hoops/features/admin/admin_data.dart';
import 'package:binamuda_hoops/features/admin/dashboard/admin_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

final today = DateTime(2027, 1, 7);
TransactionItem entry(String status, int day, int start, {int length = 2}) =>
    TransactionItem.fromRow({
      'id': '$day-$start',
      'booking_code': 'TEST-$start',
      'status': status,
      'user_id': 'player',
      'court_id': 'A',
      'booking_date': DateTime(2027, 1, day).toIso8601String(),
      'start_hour': start,
      'end_hour': start + length,
      'total_price': 180000,
      'remaining_balance': status == 'completed' ? 0 : 90000,
      'dp_amount': 90000,
      'payment_proof_url': 'player/test.png',
      'profiles': {'full_name': 'Raka Putra'},
      'courts': {'name': 'Bina Muda Court A (Utama)'},
      if (status == 'completed')
        'completed_at': DateTime.utc(2027, 1, day - 1, 18).toIso8601String(),
    });

class _Service extends Fake implements AdminService {
  String status = 'pending_dp';
  @override
  Future<void> review(String id, String action, String? code) async {
    expect(id, '7-18');
    status = action;
  }

  AdminData data() => AdminData(
    [
      entry(status, 7, 18),
      entry('completed', 7, 7),
      for (int i = 1; i < 7; i++) entry('completed', i, 8, length: i + 1),
    ],
    {'A'},
    [],
    today,
  );
}

void main() {
  test('Status kosong tidak bisa diproses sebagai DP lunas', () {
    final ticket = TransactionItem.fromRow({
      'id': 'x',
      'booking_code': 'BM-X',
      'court_id': 'A',
      'booking_date': '2027-01-07',
      'start_hour': 7,
      'end_hour': 8,
      'total_price': 80000,
      'remaining_balance': 40000,
      'dp_amount': 40000,
      'status': null,
    });
    expect(ticket.label, 'Status belum tersedia');
    expect(ticket.player, 'Pemain');
  });
  test('WIB omzet, kapasitas setelah blokir dan pembatalan', () {
    final data = AdminData(
      [
        entry('completed', 7, 8),
        entry('cancelled', 7, 10),
        entry('completed', 2, 12),
        entry('dp_paid', 7, 15),
      ],
      {'A'},
      [
        {
          'court_id': 'A',
          'block_date': '2027-01-07',
          'start_hour': 17,
          'end_hour': 22,
        },
      ],
      today,
    );
    expect(data.revenue(), 180000);
    expect(data.revenue(day: DateTime(2027, 1, 2)), 180000);
    expect(data.revenue(day: DateTime(2027, 1, 6)), 0);
    expect(data.revenue(monthly: true), 360000);
    expect(data.active, 1);
    expect(data.occupancy(today), 40);
    expect(data.schedule.length, 2);
    expect(AdminData([], {}, [], today).occupancy(today), isNull);
  });
  for (final action in ['Verifikasi DP', 'Tolak booking']) {
    testWidgets('Admin memeriksa foto dan memilih $action', (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await tester.runAsync(() async {
        AppTheme.dark;
        await GoogleFonts.pendingFonts();
      });
      if (action == 'Tolak booking') {
        tester.platformDispatcher.textScaleFactorTestValue = 1.4;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.binding.setSurfaceSize(const Size(320, 640));
      } else {
        await tester.binding.setSurfaceSize(const Size(375, 812));
      }
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final service = _Service();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminServiceProvider.overrideWithValue(service),
            adminDataProvider.overrideWith(
              (ref) => Stream.value(service.data()),
            ),
            proofProvider.overrideWith(
              (ref, path) async => base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('id', 'ID'),
            supportedLocales: const [Locale('id', 'ID')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: AdminDashboard(onLogout: () async {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String key) async {
        final target = find.text(key).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tester.scrollUntilVisible(
        find.text('Omzet 7 hari'),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Omzet 7 hari'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Periksa 1 bukti DP'),
        -140,
        scrollable: find.byType(Scrollable).first,
      );
      await tap('Periksa 1 bukti DP');
      await tap('Raka Putra');
      expect(find.byTooltip('Perbesar bukti'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(action),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(action);
      expect(service.status, 'pending_dp');
      await tap(action);
      expect(
        service.status,
        action == 'Verifikasi DP' ? 'dp_paid' : 'cancelled',
      );
      expect(
        find.text(action == 'Verifikasi DP' ? 'DP lunas' : 'Dibatalkan'),
        findsOneWidget,
      );
    });
  }
}
