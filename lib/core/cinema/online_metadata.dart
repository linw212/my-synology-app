import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

enum OnlineProvider { tmdb, bangumi }

enum OnlineMediaKind { movie, tv, anime }

class OnlineMatch {
  const OnlineMatch({
    required this.provider,
    required this.id,
    required this.title,
    this.originalTitle,
    this.year,
    this.summary = '',
    this.posterUrl,
  });

  final OnlineProvider provider;
  final String id;
  final String title;
  final String? originalTitle;
  final int? year;
  final String summary;
  final String? posterUrl;
}

final _extPattern = RegExp(
  r'\.(?:mp4|mkv|avi|mov|ts|m4v|webm)$',
  caseSensitive: false,
);
final _bracketPattern = RegExp(r'\[[^\]]*\]|【[^】]*】');
final _episodePattern = RegExp(
  r'\bS\d{1,2}E\d{1,3}\b|\bEP?\d{1,3}\b|第\s*\d+\s*[季集话話]',
  caseSensitive: false,
);
final _qualityPattern = RegExp(
  r'\b(?:2160p|1080p|720p|4k|uhd|hdr\d*|dv|remux|bluray|bdrip|web-?dl|webrip|hevc|h\.?265|h\.?264|x265|x264|aac|dts|truehd|atmos|10bit)\b',
  caseSensitive: false,
);
final _yearPattern = RegExp(r'\b([1-9]\d{3})\b');
final _tmdbPosterPattern =
    RegExp(r'^/[A-Za-z0-9_.-]+\.(?:jpg|jpeg|png|webp)$', caseSensitive: false);

/// Strip local path segments, release tags, and episode markers so only the
/// clean media title is sent when a user explicitly searches online.
String cleanOnlineQuery(String raw) {
  var text = raw.trim();
  if (text.contains('/') || text.contains(r'\')) {
    text = text.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).lastOrNull ??
        '';
  }
  text = text.replaceFirst(_extPattern, '');
  text = text.replaceAll(_bracketPattern, ' ');
  text = text.replaceAll(_episodePattern, ' ');
  text = text.replaceAll(RegExp(r'[._]+'), ' ');
  text = text.replaceAll(_qualityPattern, ' ');
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length > 100) text = text.substring(0, 100).trim();
  return text;
}

bool _allowedPosterUri(Uri? uri) {
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return false;
  }
  final host = uri.host.toLowerCase();
  const exact = {
    'image.tmdb.org',
    'lain.bgm.tv',
    'api.bgm.tv',
    'chii.in',
    'bangumi.tv',
  };
  if (exact.contains(host)) return true;
  return host.endsWith('.bgm.tv') ||
      host.endsWith('.bangumi.tv') ||
      host.endsWith('.chii.in');
}

int? _extractYear(Object? raw) {
  if (raw == null) return null;
  final match = _yearPattern.firstMatch('$raw');
  if (match == null) return null;
  final value = int.tryParse(match.group(1)!);
  return (value != null && value >= 1000 && value <= 9999) ? value : null;
}

bool _looksLikeImage(Uint8List bytes) {
  if (bytes.length < 12) return false;
  // PNG
  if (bytes[0] == 137 && bytes[1] == 80 && bytes[2] == 78 && bytes[3] == 71) {
    return true;
  }
  // JPEG
  if (bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255) {
    return true;
  }
  // WebP: RIFF....WEBP
  if (bytes[0] == 82 &&
      bytes[1] == 73 &&
      bytes[2] == 70 &&
      bytes[3] == 70 &&
      bytes[8] == 87 &&
      bytes[9] == 69 &&
      bytes[10] == 66 &&
      bytes[11] == 80) {
    return true;
  }
  return false;
}

/// Isolated client for user-initiated TMDB and Bangumi searches.
/// Never shares the NAS Dio instance or sends Synology credentials/paths.
class OnlineMetadataClient {
  OnlineMetadataClient({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 15),
              followRedirects: false,
            ));

  final Dio _dio;
  static const _maxPosterBytes = 8 * 1024 * 1024;

  Future<List<OnlineMatch>> search({
    required OnlineProvider provider,
    required OnlineMediaKind kind,
    required String query,
    int? year,
    String? tmdbKey,
    bool english = false,
  }) async {
    final cleaned = cleanOnlineQuery(query);
    if (cleaned.isEmpty) throw ArgumentError('Empty query');
    final validYear =
        (year != null && year >= 1000 && year <= 9999) ? year : null;
    try {
      return switch (provider) {
        OnlineProvider.bangumi => await _searchBangumi(cleaned, kind),
        OnlineProvider.tmdb =>
          await _searchTmdb(cleaned, kind, validYear, tmdbKey, english),
      };
    } on DioException {
      // Never propagate request URLs, headers, or API keys in errors.
      throw StateError('Online lookup failed');
    } on FormatException {
      throw StateError('Online lookup failed');
    } on TypeError {
      throw StateError('Online lookup failed');
    }
  }

  Future<List<OnlineMatch>> _searchBangumi(
      String query, OnlineMediaKind kind) async {
    final type = kind == OnlineMediaKind.anime ? 2 : 6;
    final headers = <String, dynamic>{
      'Content-Type': 'application/json',
      if (!kIsWeb) 'User-Agent': 'MySynologyApp/1.3.0 (Flutter NAS client)',
    };
    final response = await _dio.post<dynamic>(
      'https://api.bgm.tv/v0/search/subjects',
      queryParameters: const {'limit': 8, 'offset': 0},
      data: {
        'keyword': query,
        'filter': {
          'type': [type],
        },
      },
      options: Options(headers: headers, followRedirects: false),
    );
    final body = response.data;
    if (body is! Map || body['data'] is! List) {
      throw StateError('Online lookup failed');
    }
    final matches = <OnlineMatch>[];
    for (final item in (body['data'] as List).take(8)) {
      if (item is! Map) continue;
      final name = item['name']?.toString().trim() ?? '';
      final cn = item['name_cn']?.toString().trim() ?? '';
      final title = cn.isNotEmpty ? cn : name;
      if (title.isEmpty) continue;
      String? posterUrl;
      final images = item['images'];
      if (images is Map) {
        for (final key in const ['common', 'medium', 'large']) {
          final raw = images[key]?.toString().trim();
          if (raw == null || raw.isEmpty) continue;
          final uri = Uri.tryParse(raw);
          if (_allowedPosterUri(uri)) {
            posterUrl = uri.toString();
            break;
          }
        }
      }
      matches.add(OnlineMatch(
        provider: OnlineProvider.bangumi,
        id: '${item['id'] ?? title}',
        title: title,
        originalTitle: name.isNotEmpty && name != title ? name : null,
        year: _extractYear(item['date']),
        summary: item['summary']?.toString().trim() ?? '',
        posterUrl: posterUrl,
      ));
    }
    return matches;
  }

  Future<List<OnlineMatch>> _searchTmdb(
    String query,
    OnlineMediaKind kind,
    int? year,
    String? tmdbKey,
    bool english,
  ) async {
    final key = tmdbKey?.trim() ?? '';
    if (key.isEmpty) throw StateError('TMDB key required');
    final isMovie = kind == OnlineMediaKind.movie;
    final endpoint = isMovie ? 'movie' : 'tv';
    final useBearer = key.contains('.') || key.length > 48;
    final queryParams = <String, dynamic>{
      'query': query,
      'language': english ? 'en-US' : 'zh-CN',
      'include_adult': 'false',
      if (year != null) (isMovie ? 'year' : 'first_air_date_year'): '$year',
      if (!useBearer) 'api_key': key,
    };
    final headers = <String, dynamic>{
      if (useBearer) 'Authorization': 'Bearer $key',
    };
    final response = await _dio.get<dynamic>(
      'https://api.themoviedb.org/3/search/$endpoint',
      queryParameters: queryParams,
      options: Options(headers: headers, followRedirects: false),
    );
    final body = response.data;
    if (body is! Map || body['results'] is! List) {
      throw StateError('Online lookup failed');
    }
    final matches = <OnlineMatch>[];
    for (final item in (body['results'] as List).take(8)) {
      if (item is! Map) continue;
      final title = (item[isMovie ? 'title' : 'name']?.toString().trim() ?? '');
      final original = (item[isMovie ? 'original_title' : 'original_name']
              ?.toString()
              .trim() ??
          '');
      final resolvedTitle = title.isNotEmpty ? title : original;
      if (resolvedTitle.isEmpty) continue;
      String? posterUrl;
      final posterPath = item['poster_path']?.toString();
      if (posterPath != null && _tmdbPosterPattern.hasMatch(posterPath)) {
        posterUrl = 'https://image.tmdb.org/t/p/w342$posterPath';
      }
      matches.add(OnlineMatch(
        provider: OnlineProvider.tmdb,
        id: '${item['id'] ?? resolvedTitle}',
        title: resolvedTitle,
        originalTitle:
            original.isNotEmpty && original != resolvedTitle ? original : null,
        year: _extractYear(item[isMovie ? 'release_date' : 'first_air_date']),
        summary: item['overview']?.toString().trim() ?? '',
        posterUrl: posterUrl,
      ));
    }
    return matches;
  }

  Future<Uint8List> downloadPoster(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (!_allowedPosterUri(uri)) {
      throw ArgumentError('Unsupported poster host');
    }
    try {
      final response = await _dio.getUri<ResponseBody>(
        uri!,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
        ),
      );
      final body = response.data;
      if (body == null || response.statusCode != 200) {
        throw StateError('Poster unavailable');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in body.stream) {
        if (builder.length + chunk.length > _maxPosterBytes) {
          throw StateError('Poster too large');
        }
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (!_looksLikeImage(bytes)) {
        throw StateError('Invalid poster format');
      }
      return bytes;
    } on DioException {
      throw StateError('Poster unavailable');
    }
  }
}
