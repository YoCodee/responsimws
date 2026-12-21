import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/bina_muda_loc.dart';
import '../../core/services/holiday_service.dart';
import '../../core/services/qr_service.dart';
import '../../core/services/weather_service.dart';
import '../../core/utils/pricing_calculator.dart';

final _httpProvider = Provider((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});
final bookingProvider = Provider(
  (ref) => BookingService(Supabase.instance.client),
);
final weatherProvider = Provider(
  (ref) => WeatherService(ref.watch(_httpProvider)),
);
final holidayProvider = Provider(
  (ref) => HolidayService(
    ref.watch(_httpProvider),
    ref.watch(bookingProvider).holidays,
  ),
);
final qrProvider = Provider((ref) => QrService(ref.watch(_httpProvider)));

class BookingService {
  BookingService(this._client);
  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> courts() =>
      _client.from('courts').select().eq('is_active', true).order('name');
  Future<List<Map<String, dynamic>>> addons() =>
      _client.from('addons').select().gt('stock', 0).order('price');

  Future<void> upload(String path, Uint8List bytes, String mime) async {
    await _client.storage
        .from('payment_proofs')
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
  }

  Future<void> removeUnused(String path) async {
    // Storage RLS only permits deletion of unattached proofs.
    await _client.storage.from('payment_proofs').remove([path]);
  }

  Future<List<String>> holidays(int year) async {
    final result = await _client.rpc('holiday_dates', params: {'p_year': year});
    return List<String>.from(result);
  }

  Future<List<Slot>> occupied(String courtId, DateTime date) async {
    final rows = await _client.rpc(
      'occupied_slots',
      params: {'p_court_id': courtId, 'p_date': BinaMudaLoc.dateKey(date)},
    );
    return [for (final r in rows) Slot(r['start_hour'], r['end_hour'])];
  }

  Future<String> reserve({
    required String courtId,
    required DateTime date,
    required Slot slot,
    required String proofPath,
    required Quote quote,
    required Map<String, int> quantities,
    required String weatherNote,
  }) async {
    return await _client.rpc(
      'create_booking',
      params: {
        'p_court_id': courtId,
        'p_date': BinaMudaLoc.dateKey(date),
        'p_start': slot.start,
        'p_end': slot.end,
        'p_proof': proofPath,
        'p_deposit': quote.deposit,
        'p_total': quote.total,
        'p_addons': quantities,
        'p_weather': weatherNote,
      },
    );
  }

  Future<String> block({
    required String courtId,
    required DateTime date,
    required Slot slot,
    required String reason,
  }) async {
    return await _client.rpc(
      'block_court',
      params: {
        'p_court_id': courtId,
        'p_date': BinaMudaLoc.dateKey(date),
        'p_start': slot.start,
        'p_end': slot.end,
        'p_reason': reason,
      },
    );
  }
}
