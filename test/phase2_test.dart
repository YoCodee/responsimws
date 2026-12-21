import 'dart:convert';
import 'package:binamuda_hoops/core/services/holiday_service.dart';
import 'package:binamuda_hoops/core/services/qr_service.dart';
import 'package:binamuda_hoops/core/services/weather_service.dart';
import 'package:binamuda_hoops/core/utils/pricing_calculator.dart';
import 'package:binamuda_hoops/core/utils/currency_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const pricing = PricingCalculator(
    hourlyRate: 50000,
    peakRate: 70000,
    lightingFeePerHour: 15000,
  );
  test('Court B weekend, bola dan 10 pemain', () {
    final q = pricing.calculate(
      slot: Slot(19, 21),
      peak: true,
      players: 10,
      addons: [(price: 15000, qty: 1)],
    );
    expect(q.total, 185000);
    expect(formatRupiah(q.total), 'Rp185.000');
    expect(q.remaining, 92500);
    expect(q.shares, everyElement(18500));
  });
  test('Jam tutup, batas lampu, dan irisan', () {
    expect(Slot(17, 19).lightingHours, 1);
    expect(Slot(21, 22).hours, 1);
    expect(() => Slot(21, 23), throwsArgumentError);
    expect(Slot(17, 19).overlaps(Slot(19, 20)), isFalse);
    expect(Slot(17, 19).overlaps(Slot(18, 20)), isTrue);
  });
  test('DP dibulatkan dan patungan tepat', () {
    final q = pricing.calculate(
      slot: Slot(7, 8),
      peak: false,
      players: 7,
      addons: [(price: 1, qty: 1)],
    );
    expect(q.minimumDeposit, 25001);
    expect(q.shares.reduce((a, b) => a + b), 50001);
    expect(
      () => pricing.calculate(
        slot: Slot(7, 8),
        peak: false,
        players: 5,
        deposit: 24999,
      ),
      throwsRangeError,
    );
  });
  test('Cuaca WIB dan ambang outdoor', () async {
    final client = MockClient((r) async {
      expect(r.url.queryParameters['timezone'], 'Asia/Jakarta');
      return http.Response(
        jsonEncode({
          'hourly': {
            'time': ['2027-01-01T17:00', '2027-01-01T18:00'],
            'temperature_2m': [28, 27.5],
            'precipitation_probability': [60, 61],
          },
        }),
        200,
      );
    });
    final hours = await WeatherService(client).forecast();
    final date = DateTime(2027);
    expect(
      WeatherService.summary(hours, date, Slot(17, 18), outdoor: true).warn,
      isFalse,
    );
    expect(
      WeatherService.summary(hours, date, Slot(17, 19), outdoor: true).warn,
      isTrue,
    );
    expect(
      WeatherService.summary(hours, date, Slot(17, 19), outdoor: false).warn,
      isFalse,
    );
    expect(
      WeatherService.summary({}, date, Slot(17, 19), outdoor: true).note,
      contains('belum tersedia'),
    );
  });
  test('Kalender resmi melengkapi API, disimpan per tahun', () async {
    var calls = 0;
    final holidays = HolidayService(
      MockClient((r) async {
        calls++;
        return http.Response('[]', 200);
      }),
      (year) async => year == 2027 ? ['2027-01-05'] : [],
    );
    expect(await holidays.isPeak(DateTime(2027, 1, 5)), isTrue);
    expect(await holidays.isPeak(DateTime(2027, 1, 6)), isFalse);
    expect(await holidays.isPeak(DateTime(2027, 1, 9)), isTrue);
    expect(calls, 1);
    await expectLater(holidays.isPeak(DateTime(2028, 1, 3)), throwsStateError);
  });
  test('QR mempertahankan kode saat server gagal', () async {
    final qr = QrService(
      MockClient((r) async {
        expect(r.url.queryParameters['data'], 'BM +&');
        return http.Response('', 503);
      }),
    );
    final ticket = await qr.ticket('BM +&');
    expect(ticket.image, isNull);
    expect(ticket.code, 'BM +&');
  });
}
