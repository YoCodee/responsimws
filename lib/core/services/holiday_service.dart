import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants/bina_muda_loc.dart';

class HolidayService {
  HolidayService(this.client, this.officialDates);
  final http.Client client;
  final Future<List<String>> Function(int year) officialDates;
  final _years = <int, Set<String>>{};
  Future<bool> isPeak(DateTime date) async {
    if (date.weekday >= DateTime.saturday) return true;
    final year = date.year;
    final cached = _years[year];
    if (cached != null) return cached.contains(BinaMudaLoc.dateKey(date));
    final dates = (await officialDates(year)).toSet();
    if (dates.isEmpty) throw StateError('Kalender libur belum tersedia');
    try {
      final response = await client
          .get(Uri.https('date.nager.at', '/api/v3/PublicHolidays/$year/ID'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) {
          for (final h in data.whereType<Map>()) {
            final day = h['date'];
            if (h['countryCode'] == 'ID' &&
                h['global'] == true &&
                h['types'] is List &&
                h['types'].contains('Public') &&
                day is String &&
                day.startsWith('$year-') &&
                !dates.contains(day)) {
              throw StateError(
                'Perbarui kalender server untuk $day sebelum konfirmasi.',
              );
            }
          }
        }
      }
    } on Exception {
      /* Kalender resmi server tetap tersedia. */
    }
    _years[year] = dates;
    return dates.contains(BinaMudaLoc.dateKey(date));
  }
}
