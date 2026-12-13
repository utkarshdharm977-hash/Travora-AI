import 'dart:convert';
import 'package:http/http.dart' as http;

class DailyWeatherDay {
  const DailyWeatherDay({
    required this.dayLabel,
    required this.minC,
    required this.maxC,
    required this.rainChancePct,
    required this.conditionLabel,
    required this.isStormy,
  });

  final String dayLabel;
  final int minC;
  final int maxC;
  final int rainChancePct;
  final String conditionLabel;
  final bool isStormy;
}

class LiveWeatherReport {
  const LiveWeatherReport({
    required this.city,
    required this.temperatureC,
    required this.feelsLikeC,
    required this.humidityPct,
    required this.windKmh,
    required this.rainChancePct,
    required this.conditionLabel,
    required this.isStormy,
    required this.daily,
    required this.fetchedAt,
    this.source = 'Open-Meteo Live',
  });

  final String city;
  final int temperatureC;
  final int feelsLikeC;
  final int humidityPct;
  final int windKmh;
  final int rainChancePct;
  final String conditionLabel;
  final bool isStormy;
  final List<DailyWeatherDay> daily;
  final DateTime fetchedAt;
  final String source;
}

class LiveWeatherService {
  static final Map<String, LiveWeatherReport> _cache = {};

  static const Map<String, (double lat, double lon)> _knownCoords = {
    'goa': (15.4909, 73.8278),
    'manali': (32.2432, 77.1892),
    'ujjain': (23.1765, 75.7885),
    'jaipur': (26.9124, 75.7873),
    'kerala': (9.4981, 76.3388),
    'ladakh': (34.1526, 77.5771),
    'leh': (34.1526, 77.5771),
    'udaipur': (24.5854, 73.7125),
    'rishikesh': (30.0869, 78.2676),
    'shimla': (31.1048, 77.1734),
    'varanasi': (25.3176, 82.9739),
    'kashmir': (34.0837, 74.7973),
    'srinagar': (34.0837, 74.7973),
    'coorg': (12.3375, 75.8069),
    'ooty': (11.4102, 76.6950),
    'darjeeling': (27.0410, 88.2663),
    'pune': (18.5204, 73.8567),
    'indore': (22.7196, 75.8577),
    'mumbai': (19.0760, 72.8777),
    'delhi': (28.6139, 77.2090),
    'spiti': (32.2461, 78.0349),
    'agra': (27.1767, 78.0081),
    'amritsar': (31.6340, 74.8723),
  };

  static (double lat, double lon)? knownCoordsFor(String city) {
    final key = city.split(',').first.trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final entry in _knownCoords.entries) {
      if (key == entry.key ||
          RegExp(r'\b' + RegExp.escape(entry.key) + r'\b').hasMatch(key)) {
        return entry.value;
      }
    }
    return null;
  }

  static (String label, bool stormy) describeWmoCode(int code) {
    if (code >= 95) return ('Thunderstorm', true);
    if (code >= 80 || (code >= 61 && code <= 67)) return ('Rain Showers', true);
    if (code >= 71 && code <= 77) return ('Snowfall', true);
    if (code >= 51 && code <= 57) return ('Light Drizzle', false);
    if (code >= 45 && code <= 48) return ('Misty / Fog', false);
    if (code == 3) return ('Overcast', false);
    if (code == 1 || code == 2) return ('Partly Cloudy', false);
    return ('Clear Sky', false);
  }

  static Future<LiveWeatherReport?> fetchLiveWeather(
    String destination, {
    http.Client? client,
    bool forceRefresh = false,
  }) async {
    final city = destination.split(',').first.trim();
    if (city.isEmpty) return null;
    final key = city.toLowerCase();

    if (!forceRefresh && _cache.containsKey(key)) {
      final cached = _cache[key]!;
      if (DateTime.now().difference(cached.fetchedAt).inMinutes < 10) {
        return cached;
      }
    }

    final activeClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      (double, double)? coords;
      for (final entry in _knownCoords.entries) {
        if (key.contains(entry.key)) {
          coords = entry.value;
          break;
        }
      }

      if (coords == null) {
        final geoUri = Uri.https(
          'geocoding-api.open-meteo.com',
          '/v1/search',
          {'name': city, 'count': '1', 'language': 'en', 'format': 'json'},
        );
        final geoRes = await activeClient.get(geoUri).timeout(const Duration(seconds: 4));
        if (geoRes.statusCode == 200) {
          final geoJson = jsonDecode(geoRes.body) as Map<String, dynamic>;
          final results = geoJson['results'] as List<dynamic>?;
          if (results != null && results.isNotEmpty) {
            final first = results.first as Map<String, dynamic>;
            final lat = (first['latitude'] as num?)?.toDouble();
            final lon = (first['longitude'] as num?)?.toDouble();
            if (lat != null && lon != null) {
              coords = (lat, lon);
            }
          }
        }
      }

      if (coords == null) return null;

      final forecastUri = Uri.https(
        'api.open-meteo.com',
        '/v1/forecast',
        {
          'latitude': coords.$1.toStringAsFixed(4),
          'longitude': coords.$2.toStringAsFixed(4),
          'current': 'temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m',
          'daily': 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max',
          'forecast_days': '4',
          'timezone': 'auto',
        },
      );

      final res = await activeClient.get(forecastUri).timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return null;

      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final current = json['current'] as Map<String, dynamic>? ?? {};
      final dailyMap = json['daily'] as Map<String, dynamic>? ?? {};

      final currentCode = (current['weather_code'] as num?)?.toInt() ?? 0;
      final desc = describeWmoCode(currentCode);

      final dates = (dailyMap['time'] as List<dynamic>? ?? []).cast<String>();
      final maxList = dailyMap['temperature_2m_max'] as List<dynamic>? ?? [];
      final minList = dailyMap['temperature_2m_min'] as List<dynamic>? ?? [];
      final rainList = dailyMap['precipitation_probability_max'] as List<dynamic>? ?? [];
      final codeList = dailyMap['weather_code'] as List<dynamic>? ?? [];

      const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      final dailyDays = <DailyWeatherDay>[];
      for (int i = 0; i < dates.length && i < 4; i++) {
        final parsed = DateTime.tryParse(dates[i]);
        final label = i == 0
            ? 'Today'
            : (parsed != null ? weekdays[parsed.weekday - 1] : 'Day ${i + 1}');
        final dCode = i < codeList.length ? ((codeList[i] as num?)?.toInt() ?? 0) : 0;
        final dDesc = describeWmoCode(dCode);
        dailyDays.add(
          DailyWeatherDay(
            dayLabel: label,
            minC: i < minList.length ? ((minList[i] as num?)?.round() ?? 18) : 18,
            maxC: i < maxList.length ? ((maxList[i] as num?)?.round() ?? 26) : 26,
            rainChancePct: i < rainList.length ? ((rainList[i] as num?)?.round() ?? 0) : 0,
            conditionLabel: dDesc.$1,
            isStormy: dDesc.$2,
          ),
        );
      }

      final report = LiveWeatherReport(
        city: city,
        temperatureC: (current['temperature_2m'] as num?)?.round() ?? 26,
        feelsLikeC: (current['apparent_temperature'] as num?)?.round() ?? 26,
        humidityPct: (current['relative_humidity_2m'] as num?)?.round() ?? 55,
        windKmh: (current['wind_speed_10m'] as num?)?.round() ?? 10,
        rainChancePct: dailyDays.isNotEmpty ? dailyDays.first.rainChancePct : 0,
        conditionLabel: desc.$1,
        isStormy: desc.$2,
        daily: dailyDays,
        fetchedAt: DateTime.now(),
      );
      _cache[key] = report;
      return report;
    } catch (_) {
      return null;
    } finally {
      if (shouldClose) activeClient.close();
    }
  }
}
