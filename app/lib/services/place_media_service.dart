import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class PlacePhoto {
  const PlacePhoto({
    required this.title,
    required this.thumbUrl,
    required this.fullUrl,
    required this.sourceLabel,
  });

  final String title;
  final String thumbUrl;
  final String fullUrl;
  final String sourceLabel;
}

class PlaceVideo {
  const PlaceVideo({
    required this.title,
    required this.videoUrl,
    required this.thumbnailUrl,
    required this.sourceLabel,
    required this.channelOrAuthor,
    required this.isDirectPlayable,
    this.durationLabel,
  });

  final String title;
  final String videoUrl;
  final String thumbnailUrl;
  final String sourceLabel;
  final String channelOrAuthor;
  final bool isDirectPlayable;
  final String? durationLabel;
}

class PlaceReviewBundle {
  const PlaceReviewBundle({
    required this.placeName,
    required this.city,
    required this.photos,
    required this.videos,
    required this.wikiSummary,
    required this.wikiUrl,
    required this.googleMapsUrl,
    required this.youtubeSearchUrl,
  });

  final String placeName;
  final String city;
  final List<PlacePhoto> photos;
  final List<PlaceVideo> videos;
  final String? wikiSummary;
  final String? wikiUrl;
  final String googleMapsUrl;
  final String youtubeSearchUrl;
}

class PlaceMediaService {
  static const Map<String, String> _wikiHeaders = {
    'User-Agent': 'TravoraAI/1.0 (https://travora.ai; travel-app)',
  };

  static final Map<String, PlaceReviewBundle> _cache = {};
  static final Map<String, String?> _thumbCache = {};
  static final Map<String, Future<String?>> _thumbInFlight = {};
  static int _activeThumbSlots = 0;
  static final List<Completer<void>> _thumbWaiters = [];

  static Future<void> _acquireThumbSlot() async {
    if (_activeThumbSlots < 2) {
      _activeThumbSlots++;
      return;
    }
    final waiter = Completer<void>();
    _thumbWaiters.add(waiter);
    await waiter.future;
  }

  static void _releaseThumbSlot() {
    if (_thumbWaiters.isNotEmpty) {
      final next = _thumbWaiters.removeAt(0);
      if (!next.isCompleted) next.complete();
    } else if (_activeThumbSlots > 0) {
      _activeThumbSlots--;
    }
  }

  static List<String> buildThumbnailQueries(String rawQuery, {String? cityHint}) {
    final cleaned = cleanPlaceTitle(rawQuery);
    final city = (cityHint ?? '').split(',').first.trim();
    final words = cleaned.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final cityLower = city.toLowerCase();
    final nonCityWords = words.where((w) => w.toLowerCase() != cityLower).toList();

    final candidates = <String>[];
    void addCandidate(String q) {
      final norm = q.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (norm.isNotEmpty && !candidates.any((e) => e.toLowerCase() == norm.toLowerCase())) {
        candidates.add(norm);
      }
    }

    if (city.isNotEmpty && nonCityWords.length >= 2) {
      addCandidate('${nonCityWords.take(2).join(' ')} $city');
    }
    addCandidate(cleaned);
    if (city.isNotEmpty && nonCityWords.isNotEmpty) {
      addCandidate('${nonCityWords.first} $city');
    }

    final lower = rawQuery.toLowerCase();
    if (lower.contains('shipra')) addCandidate('Shipra River ${city.isEmpty ? 'Ujjain' : city}');
    if (lower.contains('ganga')) addCandidate('Ganga ${city.isEmpty ? '' : city}');
    if (lower.contains('beas')) addCandidate('Beas River ${city.isEmpty ? 'Manali' : city}');

    return candidates;
  }

  static Future<String?> fetchBestThumbnailUrl(
    String query, {
    String? cityHint,
    http.Client? client,
  }) {
    final key = '${query.trim()}|${cityHint ?? ''}'.toLowerCase();
    if (query.trim().isEmpty) return Future.value(null);
    if (_thumbCache.containsKey(key)) return Future.value(_thumbCache[key]);
    if (_thumbInFlight.containsKey(key)) return _thumbInFlight[key]!;

    final future = () async {
      final useSlot = client == null;
      if (useSlot) await _acquireThumbSlot();

      final httpClient = client ?? http.Client();
      final shouldClose = client == null;
      try {
        final candidates = buildThumbnailQueries(query, cityHint: cityHint);
        for (final q in candidates) {
          final commons = await _fetchCommonsPhotos(httpClient, q, 'Wikimedia Commons');
          if (commons.isNotEmpty) {
            _thumbCache[key] = commons.first.thumbUrl;
            return commons.first.thumbUrl;
          }
        }

        // Fallback to Wikipedia ONLY if page is the specific place (not generic city page)
        final city = (cityHint ?? '').split(',').first.trim().toLowerCase();
        final wiki = await _fetchWikiInfoAndImage(httpClient, candidates.first);
        if (wiki.photo != null) {
          final wikiTitle = wiki.photo!.title.toLowerCase();
          final isGenericCity = city.isNotEmpty && wikiTitle == city && query.trim().toLowerCase() != city;
          if (!isGenericCity) {
            _thumbCache[key] = wiki.photo!.thumbUrl;
            return wiki.photo!.thumbUrl;
          }
        }

        _thumbCache[key] = null;
        return null;
      } catch (_) {
        _thumbCache[key] = null;
        return null;
      } finally {
        _thumbInFlight.remove(key);
        if (shouldClose) httpClient.close();
        if (useSlot) _releaseThumbSlot();
      }
    }();

    _thumbInFlight[key] = future;
    return future;
  }

  static String cleanPlaceTitle(String rawTitle) {
    var s = rawTitle.split('&').first.trim();
    s = s
        .replaceAll(
          RegExp(
            r'\b(?:Picnic Spot|Picnic Garden|Picnic Lawn|Picnic Point|Picnic|Walk|Trail|Tour|Combo|Expedition|Crawl|Eats|Cafes|Cafe Hop|Sunset|Sunrise|Morning|Evening|Viewpoint|Show|Ride|Boating|Drive|Trek|Session)\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return s.isEmpty ? rawTitle.trim() : s;
  }

  static Future<PlaceReviewBundle> fetchRealPlaceMedia({
    required String activityTitle,
    required String location,
    required String destination,
    http.Client? client,
  }) async {
    final city = destination.split(',').first.trim();
    final cleanedTitle = cleanPlaceTitle(activityTitle);
    final cacheKey = '$cleanedTitle|$location|$city'.toLowerCase();
    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }

    final httpClient = client ?? http.Client();
    final shouldClose = client == null;

    final mapsQuery = Uri.encodeComponent('$cleanedTitle, $location, $city');
    final ytQuery = Uri.encodeComponent('$cleanedTitle $city tour vlog review');
    final googleMapsUrl = 'https://www.google.com/maps/search/?api=1&query=$mapsQuery';
    final youtubeSearchUrl = 'https://www.youtube.com/results?search_query=$ytQuery';

    try {
      final queries = buildThumbnailQueries('$cleanedTitle $city', cityHint: city);
      final primaryQuery = queries.first;
      final results = await Future.wait<dynamic>([
        _fetchCommonsPhotos(httpClient, primaryQuery, 'Wikimedia Commons'),
        _fetchWikiInfoAndImage(httpClient, primaryQuery),
        _fetchCommonsVideos(httpClient, primaryQuery),
        _fetchYouTubeVideos(httpClient, '$cleanedTitle $city'),
      ]);

      final photos = <PlacePhoto>[...(results[0] as List<PlacePhoto>)];
      final wikiResult = results[1] as _WikiResult;
      if (wikiResult.photo != null &&
          wikiResult.photo!.title.toLowerCase() != city.toLowerCase() &&
          !photos.any((p) => p.fullUrl == wikiResult.photo!.fullUrl)) {
        photos.insert(0, wikiResult.photo!);
      }

      // Try remaining concise spot queries (e.g. Shipra River / 1-word + city)
      if (photos.isEmpty) {
        for (final altQ in queries.skip(1)) {
          final altPhotos = await _fetchCommonsPhotos(httpClient, altQ, 'Wikimedia Commons');
          for (final p in altPhotos) {
            if (!photos.any((e) => e.fullUrl == p.fullUrl)) photos.add(p);
          }
          if (photos.isNotEmpty) break;
        }
      }

      // Secondary real query using location + city if exact title had few Wikimedia photos
      if (photos.length < 2 && location.trim().isNotEmpty) {
        final fallbackPhotos = await _fetchCommonsPhotos(
          httpClient,
          '$location $city',
          'Wikimedia Commons ($location)',
        );
        for (final p in fallbackPhotos) {
          if (!photos.any((e) => e.fullUrl == p.fullUrl)) {
            photos.add(p);
          }
        }
      }

      // City-level real fallback if spot itself has zero Wikimedia bitmap photos
      if (photos.isEmpty) {
        final cityPhotos = await _fetchCommonsPhotos(
          httpClient,
          city,
          'Wikimedia Commons ($city)',
        );
        photos.addAll(cityPhotos);
      }

      final commonsVideos = List<PlaceVideo>.from(results[2] as List<PlaceVideo>);
      if (commonsVideos.isEmpty) {
        final cityVideos = await _fetchCommonsVideos(httpClient, city);
        commonsVideos.addAll(cityVideos);
      }

      final ytVideos = List<PlaceVideo>.from(results[3] as List<PlaceVideo>);
      final videos = <PlaceVideo>[...ytVideos, ...commonsVideos];

      final bundle = PlaceReviewBundle(
        placeName: cleanedTitle,
        city: city,
        photos: photos.take(10).toList(),
        videos: videos.take(8).toList(),
        wikiSummary: wikiResult.summary,
        wikiUrl: wikiResult.pageUrl,
        googleMapsUrl: googleMapsUrl,
        youtubeSearchUrl: youtubeSearchUrl,
      );

      _cache[cacheKey] = bundle;
      return bundle;
    } finally {
      if (shouldClose) httpClient.close();
    }
  }

  static Future<List<PlacePhoto>> _fetchCommonsPhotos(
    http.Client client,
    String query,
    String sourceLabel,
  ) async {
    try {
      final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'generator': 'search',
        'gsrnamespace': '6',
        'gsrsearch': 'filetype:bitmap $query',
        'gsrlimit': '6',
        'prop': 'imageinfo',
        'iiprop': 'url|mime|mediatype',
        'iiurlwidth': '800',
        'format': 'json',
      });
      final res = await client.get(uri, headers: _wikiHeaders).timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return const [];
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final pages = (decoded['query'] as Map<String, dynamic>?)?['pages'] as Map<String, dynamic>?;
      if (pages == null) return const [];

      final photos = <PlacePhoto>[];
      final sortedValues = pages.values.cast<Map<String, dynamic>>().toList()
        ..sort((a, b) => ((a['index'] as num?) ?? 99).compareTo((b['index'] as num?) ?? 99));

      for (final page in sortedValues) {
        final infoList = page['imageinfo'] as List<dynamic>?;
        if (infoList == null || infoList.isEmpty) continue;
        final info = infoList.first as Map<String, dynamic>;
        final mime = (info['mime'] as String? ?? '').toLowerCase();
        if (!mime.startsWith('image/')) continue;
        final thumb = info['thumburl'] as String? ?? info['url'] as String?;
        final full = info['url'] as String? ?? thumb;
        if (thumb == null || full == null) continue;
        final rawTitle = (page['title'] as String? ?? '').replaceFirst('File:', '').replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
        photos.add(
          PlacePhoto(
            title: rawTitle,
            thumbUrl: thumb,
            fullUrl: full,
            sourceLabel: sourceLabel,
          ),
        );
      }
      return photos;
    } catch (_) {
      return const [];
    }
  }

  static Future<List<PlaceVideo>> _fetchCommonsVideos(http.Client client, String query) async {
    try {
      final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'generator': 'search',
        'gsrnamespace': '6',
        'gsrsearch': 'filetype:video $query',
        'gsrlimit': '4',
        'prop': 'imageinfo',
        'iiprop': 'url|mime|mediatype',
        'format': 'json',
      });
      final res = await client.get(uri, headers: _wikiHeaders).timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return const [];
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final pages = (decoded['query'] as Map<String, dynamic>?)?['pages'] as Map<String, dynamic>?;
      if (pages == null) return const [];

      final videos = <PlaceVideo>[];
      for (final page in pages.values.cast<Map<String, dynamic>>()) {
        final infoList = page['imageinfo'] as List<dynamic>?;
        if (infoList == null || infoList.isEmpty) continue;
        final info = infoList.first as Map<String, dynamic>;
        final mime = (info['mime'] as String? ?? '').toLowerCase();
        final url = info['url'] as String?;
        if (url == null) continue;
        // ExoPlayer plays .webm / .mp4 smoothly in-app
        if (!mime.contains('webm') && !mime.contains('mp4')) continue;
        final rawTitle = (page['title'] as String? ?? '')
            .replaceFirst('File:', '')
            .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
        videos.add(
          PlaceVideo(
            title: rawTitle,
            videoUrl: url,
            thumbnailUrl: '',
            sourceLabel: 'Wikimedia Video',
            channelOrAuthor: 'Wikimedia Commons · Original Clip',
            isDirectPlayable: true,
          ),
        );
      }
      return videos;
    } catch (_) {
      return const [];
    }
  }

  static Future<_WikiResult> _fetchWikiInfoAndImage(http.Client client, String query) async {
    try {
      final uri = Uri.https('en.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'generator': 'search',
        'gsrsearch': query,
        'gsrlimit': '1',
        'prop': 'pageimages|extracts|info',
        'inprop': 'url',
        'piprop': 'thumbnail|original',
        'pithumbsize': '800',
        'exintro': '1',
        'explaintext': '1',
        'exsentences': '3',
        'format': 'json',
      });
      final res = await client.get(uri, headers: _wikiHeaders).timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return const _WikiResult();
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final pages = (decoded['query'] as Map<String, dynamic>?)?['pages'] as Map<String, dynamic>?;
      if (pages == null || pages.isEmpty) return const _WikiResult();

      final page = pages.values.first as Map<String, dynamic>;
      final title = page['title'] as String? ?? query;
      final summary = (page['extract'] as String?)?.trim();
      final pageUrl = page['fullurl'] as String?;
      final thumb = (page['thumbnail'] as Map<String, dynamic>?)?['source'] as String?;
      final original = (page['original'] as Map<String, dynamic>?)?['source'] as String?;

      PlacePhoto? photo;
      if (thumb != null || original != null) {
        photo = PlacePhoto(
          title: title,
          thumbUrl: thumb ?? original!,
          fullUrl: original ?? thumb!,
          sourceLabel: 'Wikipedia',
        );
      }
      return _WikiResult(summary: summary, pageUrl: pageUrl, photo: photo);
    } catch (_) {
      return const _WikiResult();
    }
  }

  static Future<List<PlaceVideo>> _fetchYouTubeVideos(http.Client client, String query) async {
    try {
      final uri = Uri.https('www.youtube.com', '/results', {
        'search_query': '$query review tour',
      });
      final res = await client
          .get(
            uri,
            headers: {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
              'Accept-Language': 'en-US,en;q=0.9',
            },
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return const [];

      final match = RegExp(r'var ytInitialData = (\{.*?\});</script>').firstMatch(res.body);
      if (match == null) return const [];

      final data = jsonDecode(match.group(1)!) as Map<String, dynamic>;
      final results = <PlaceVideo>[];
      _collectYouTubeRenderers(data, results);
      return results.take(5).toList();
    } catch (_) {
      return const [];
    }
  }

  static void _collectYouTubeRenderers(dynamic node, List<PlaceVideo> out) {
    if (out.length >= 5) return;
    if (node is Map<String, dynamic>) {
      final vr = node['videoRenderer'];
      if (vr is Map<String, dynamic>) {
        final id = vr['videoId'] as String?;
        final runs = (vr['title'] as Map<String, dynamic>?)?['runs'] as List<dynamic>?;
        final title = runs != null && runs.isNotEmpty ? (runs.first as Map<String, dynamic>)['text'] as String? : null;
        final ownerRuns = (vr['ownerText'] as Map<String, dynamic>?)?['runs'] as List<dynamic>?;
        final channel =
            ownerRuns != null && ownerRuns.isNotEmpty ? (ownerRuns.first as Map<String, dynamic>)['text'] as String? : null;
        final duration = (vr['lengthText'] as Map<String, dynamic>?)?['simpleText'] as String?;
        if (id != null && title != null && !out.any((v) => v.videoUrl.contains(id))) {
          out.add(
            PlaceVideo(
              title: title,
              videoUrl: 'https://www.youtube.com/watch?v=$id',
              thumbnailUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
              sourceLabel: 'YouTube',
              channelOrAuthor: channel ?? 'YouTube Creator',
              isDirectPlayable: false,
              durationLabel: duration,
            ),
          );
        }
      }
      for (final val in node.values) {
        _collectYouTubeRenderers(val, out);
      }
    } else if (node is List<dynamic>) {
      for (final item in node) {
        _collectYouTubeRenderers(item, out);
      }
    }
  }
}

class _WikiResult {
  const _WikiResult({this.summary, this.pageUrl, this.photo});
  final String? summary;
  final String? pageUrl;
  final PlacePhoto? photo;
}
