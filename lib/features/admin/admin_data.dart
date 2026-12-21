import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../ticket/ticket_data.dart';

typedef RowData = Map<String, dynamic>;
DateTime wibDay(DateTime time) {
  final local = time.toUtc().add(const Duration(hours: 7));
  return DateTime(local.year, local.month, local.day);
}

class TransactionItem extends Ticket {
  TransactionItem.fromRow(RowData row)
    : player = row['profiles']?['full_name'] ?? 'Pemain',
      proof = row['payment_proof_url'],
      deposit = row['dp_amount'],
      courtId = row['court_id'],
      paidOn = row['completed_at'] == null
          ? null
          : wibDay(DateTime.parse(row['completed_at'])),
      super.fromRow(row, row['courts']?['name'] ?? 'Lapangan Bina Muda');
  final String player, courtId;
  final String? proof;
  final int deposit;
  final DateTime? paidOn;
}

class AdminData {
  AdminData(this.bookings, this.courts, this.blocks, this.today);
  final List<TransactionItem> bookings;
  final Set<String> courts;
  final List<RowData> blocks;
  final DateTime today;
  int get pending => bookings.where((b) => b.status == 'pending_dp').length;
  int get active => bookings.where((b) => !b.finished).length;
  int revenue({bool monthly = false, DateTime? day}) => bookings
      .where((b) {
        final paid = b.paidOn;
        return b.status == 'completed' &&
            paid != null &&
            (monthly
                ? paid.year == today.year && paid.month == today.month
                : paid == (day ?? today));
      })
      .fold(0, (sum, b) => sum + b.total);
  List<TransactionItem> get schedule =>
      bookings.where((b) => b.date == today && !b.cancelled).toList()
        ..sort((a, b) => a.start.compareTo(b.start));
  List<DateTime> get days => List.generate(
    7,
    (i) => DateTime(today.year, today.month, today.day - 6 + i),
  );
  double? occupancy(DateTime day) {
    final blocked = <(String, int)>{};
    for (final row in blocks) {
      if (!courts.contains(row['court_id']) ||
          DateTime.parse(row['block_date']) != day)
        continue;
      for (int h = row['start_hour']; h < row['end_hour']; h++) {
        blocked.add((row['court_id'] as String, h));
      }
    }
    final capacity = courts.length * 15 - blocked.length;
    if (capacity <= 0) return null;
    final used = <(String, int)>{};
    for (final b in bookings) {
      if (b.cancelled || b.date != day || !courts.contains(b.courtId)) continue;
      for (int h = b.start; h < b.end; h++) {
        if (!blocked.contains((b.courtId, h))) used.add((b.courtId, h));
      }
    }
    return used.length * 100 / capacity;
  }
}

class AdminService {
  AdminService(this.client);
  final SupabaseClient client;

  Future<List<RowData>> catalog(bool court) =>
      client.from(court ? 'courts' : 'addons').select().order('name');

  Future<void> saveCatalog(bool court, String? id, RowData fields) async {
    final table = client.from(court ? 'courts' : 'addons');
    if (id == null) {
      await table.insert(fields).select('id').single();
    } else {
      await table.update(fields).eq('id', id).select('id').single();
    }
  }

  Future<List<RowData>> _bookings() async {
    final rows = <RowData>[];
    const size = 500;
    while (true) {
      final page = await client
          .from('bookings')
          .select('*,profiles(full_name),courts(name)')
          .order('created_at', ascending: false)
          .order('id')
          .range(rows.length, rows.length + size - 1);
      rows.addAll(page);
      if (page.length < size) return rows;
    }
  }

  Future<AdminData> load() async {
    final today = wibDay(DateTime.now());
    final (rows, courts, blocks) = await (
      _bookings(),
      client.from('courts').select('id').eq('is_active', true),
      client
          .from('court_blocks')
          .select('court_id,block_date,start_hour,end_hour')
          .gte(
            'block_date',
            today
                .subtract(const Duration(days: 6))
                .toIso8601String()
                .split('T')
                .first,
          )
          .lte('block_date', today.toIso8601String().split('T').first),
    ).wait;
    return AdminData(
      rows.map(TransactionItem.fromRow).toList(),
      {for (final court in courts) court['id'] as String},
      blocks,
      today,
    );
  }

  Future<Uint8List> proof(String path) async {
    final bytes = await client.storage.from('payment_proofs').download(path);
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 64);
    try {
      (await codec.getNextFrame()).image.dispose();
    } finally {
      codec.dispose();
    }
    return bytes;
  }

  Future<RowData?> ticketByCode(String code) => client
      .from('bookings')
      .select(
        '*,profiles(full_name),courts(name),booking_addons(qty,addons(name))',
      )
      .eq('booking_code', code)
      .maybeSingle();

  Future<void> review(String id, String action, String? code) async {
    await client.rpc(
      'review_booking',
      params: {'p_id': id, 'p_action': action, 'p_code': code},
    );
  }
}

final adminServiceProvider = Provider.autoDispose(
  (ref) => AdminService(Supabase.instance.client),
);
final proofProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, path) => ref.watch(adminServiceProvider).proof(path),
);
final adminDataProvider = StreamProvider.autoDispose<AdminData>((ref) {
  final service = ref.watch(adminServiceProvider);
  final events = StreamController<void>();
  final channel = service.client
      .channel('admin-bookings-${DateTime.now().microsecondsSinceEpoch}')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'bookings',
        callback: (_) {
          if (!events.isClosed) events.add(null);
        },
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'court_blocks',
        callback: (_) {
          if (!events.isClosed) events.add(null);
        },
      )
      .subscribe((status, _) {
        if (status == RealtimeSubscribeStatus.subscribed && !events.isClosed)
          events.add(null);
      });
  // Recover missed events and roll the dashboard over at midnight WIB.
  final timer = Timer.periodic(
    const Duration(minutes: 1),
    (_) {
      if (!events.isClosed) events.add(null);
    },
  );
  ref.onDispose(() {
    timer.cancel();
    events.close();
    service.client.removeChannel(channel);
  });
  events.add(null);
  return events.stream.asyncMap((_) => service.load());
});
