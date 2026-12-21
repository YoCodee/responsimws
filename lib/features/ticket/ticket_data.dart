import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/widgets/status_badge.dart';
import '../booking/booking_service.dart';
import '../booking/time_slot_grid.dart';

final ticketsProvider = StreamProvider.autoDispose.family<List<Ticket>, String>(
  (ref, userId) {
    final client = Supabase.instance.client;
    final names = client
        .from('courts')
        .select('id,name')
        .then(
          (rows) => <String, String>{
            for (final row in rows) row['id']: row['name'],
          },
        )
        .catchError((_) => <String, String>{});
    return client
        .from('bookings')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .asyncMap((rows) async {
          final courts = await names;
          return [
            for (final row in rows)
              if (row['user_id'] == userId)
                Ticket.fromRow(
                  row,
                  courts[row['court_id']] ?? 'Lapangan Bina Muda',
                ),
          ];
        });
  },
);

final ticketQrProvider = FutureProvider.autoDispose.family<Uint8List?, String>((
  ref,
  code,
) async {
  return (await ref.watch(qrProvider).ticket(code)).image;
});

Future<void> rememberPlayers(String id, int count) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('players.$id', count);
  } on Exception {
    /* Booking tetap valid bila penyimpanan lokal gagal. */
  }
}

final playerCountProvider = FutureProvider.autoDispose.family<int?, String>((
  ref,
  id,
) async {
  final prefs = await SharedPreferences.getInstance();
  final count = prefs.getInt('players.$id');
  return count != null && count >= 5 && count <= 15 ? count : null;
});

class Ticket {
  Ticket.fromRow(Map<String, dynamic> row, this.court)
    : id = row['id'],
      code = row['booking_code'],
      status = row['status'] ?? 'unknown',
      date = DateTime.parse(row['booking_date']),
      start = row['start_hour'],
      end = row['end_hour'],
      total = row['total_price'],
      balance = row['remaining_balance'];
  final String id, code, status, court;
  final DateTime date;
  final int start, end, total, balance;

  bool get cancelled => status == 'cancelled';
  bool get finished => cancelled || status == 'completed';
  String get day => DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(date);
  String get time => '${clock(start)}–${clock(end)} WIB';
  String get label => switch (status) {
    'pending_dp' => 'Menunggu verifikasi DP',
    'dp_paid' => 'DP lunas',
    'checked_in' => 'Sudah check-in',
    'completed' => 'Selesai',
    'cancelled' => 'Dibatalkan',
    _ => 'Status belum tersedia',
  };
  StatusTone get tone => switch (status) {
    'dp_paid' || 'checked_in' || 'completed' => StatusTone.success,
    'cancelled' => StatusTone.danger,
    _ => StatusTone.warning,
  };

  String? countdownLabel(DateTime nowWib) {
    if (finished) return null;
    final startAt = DateTime(date.year, date.month, date.day, start);
    final endAt = DateTime(date.year, date.month, date.day, end);
    if (!nowWib.isBefore(endAt)) return null;
    if (!nowWib.isBefore(startAt)) return 'Sedang berlangsung';
    final diff = startAt.difference(nowWib);
    if (diff.inDays >= 1) {
      final remHours = diff.inHours % 24;
      return remHours > 0
          ? 'Mulai dalam ${diff.inDays} hari $remHours jam'
          : 'Mulai dalam ${diff.inDays} hari lagi';
    }
    if (diff.inHours >= 1) {
      final remMinutes = diff.inMinutes % 60;
      return remMinutes > 0
          ? 'Mulai dalam ${diff.inHours} jam $remMinutes mnt'
          : 'Mulai dalam ${diff.inHours} jam lagi';
    }
    if (diff.inMinutes >= 1) return 'Mulai dalam ${diff.inMinutes} menit';
    return 'Segera dimulai';
  }
}
