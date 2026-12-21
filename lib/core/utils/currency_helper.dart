import 'package:intl/intl.dart';

final _rupiah = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp',
  decimalDigits: 0,
);
String formatRupiah(int amount) => _rupiah.format(amount);

String formatPatungan(int total, int players) {
  final base = total ~/ players;
  final extra = total % players;
  if (extra == 0) return '$players × ${formatRupiah(base)}';
  return '$extra × ${formatRupiah(base + 1)} + ${players - extra} × ${formatRupiah(base)}';
}
