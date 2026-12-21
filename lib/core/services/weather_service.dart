import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants/bina_muda_loc.dart';
import '../utils/pricing_calculator.dart';

typedef ForecastHour = ({double? temperature, int? rain});

class WeatherService {
  WeatherService(this.client);
  final http.Client client;
  Future<Map<String, ForecastHour>> forecast() async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': '${BinaMudaLoc.latitude}',
      'longitude': '${BinaMudaLoc.longitude}',
      'hourly': 'temperature_2m,precipitation_probability',
      'timezone': BinaMudaLoc.zone,
    });
    try {
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return {};
      final h = jsonDecode(response.body)['hourly'];
      final times = h['time'] as List;
      return {
        for (var i = 0; i < times.length; i++)
          times[i] as String: (
            temperature: (h['temperature_2m'][i] as num?)?.toDouble(),
            rain: h['precipitation_probability'][i] as int?,
          ),
      };
    } on Exception {
      return {};
    } on TypeError {
      return {};
    } on RangeError {
      return {};
    }
  }

  static ({bool warn, String note}) summary(
    Map<String, ForecastHour> forecast,
    DateTime date,
    Slot slot, {
    required bool outdoor,
  }) {
    int? highest;
    var missing = false;
    for (var h = slot.start; h < slot.end; h++) {
      final rain =
          forecast['${BinaMudaLoc.dateKey(date)}T${h.toString().padLeft(2, '0')}:00']
              ?.rain;
      if (rain == null || rain < 0 || rain > 100) {
        missing = true;
        continue;
      }
      if (highest == null || rain > highest) highest = rain;
    }
    final warn = outdoor && highest != null && highest > 60;
    final note = highest == null
        ? 'Prakiraan belum tersedia.'
        : 'Peluang hujan hingga $highest%.${missing ? " Data belum lengkap." : ""}${warn ? " Pertimbangkan lapangan indoor." : ""}';
    return (warn: warn, note: note);
  }
}
