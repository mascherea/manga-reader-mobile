import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'library_service.dart';

/// Service to discover chapters and download manga panels from websites.
class DownloadService {
  static final _chapterSlugRegex =
      RegExp(r'(?:chapter|ch)[-_]?(\d+(?:[.-]\d+)?)/?$', caseSensitive: false);
  static const _skipKeywords = [
    'ko-fi.com',
    'kofiimg',
    'gravatar',
    'logo',
    'avatar',
    'favicon',
    'banner',
  ];

  final http.Client _client;
  final Map<String, String> _headers;

  DownloadService._(this._client, this._headers);

  factory DownloadService({required String referer}) {
    final client = http.Client();
    final headers = {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
      'Referer': referer,
    };
    return DownloadService._(client, headers);
  }

  void dispose() {
    _client.close();
  }

  static Uri _safeUri(String url) {
    final fixed = url.contains(' ') ? url.replaceAll(' ', '%20') : url;
    return Uri.parse(fixed);
  }

  /// Fetch a URL with retries.
  Future<http.Response> _fetchWithRetry(String url, {int retries = 3}) async {
    final uri = _safeUri(url);
    Object? lastError;

    for (var attempt = 1; attempt <= retries; attempt++) {
      try {
        final response = await _client
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 25));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response;
        }
        lastError = 'HTTP ${response.statusCode}';
      } catch (e) {
        lastError = e;
      }
      if (attempt < retries) {
        await Future.delayed(Duration(milliseconds: 1200 * attempt));
      }
    }
    throw Exception('Failed to fetch $url: $lastError');
  }

  /// Discover all chapter URLs from a series index page.
  Future<List<RemoteChapter>> discoverChapters(String indexUrl) async {
    final response = await _fetchWithRetry(indexUrl);
    final document = html_parser.parse(response.body);
    final baseUri = _safeUri(indexUrl);
    final baseHost = baseUri.host;

    final seen = <String>{};
    final chapters = <RemoteChapter>[];

    for (final a in document.querySelectorAll('a[href]')) {
      final href = a.attributes['href']?.trim();
      if (href == null || href.isEmpty) continue;

      Uri parsedUri;
      try {
        parsedUri = baseUri.resolveUri(_safeUri(href));
      } catch (_) {
        continue;
      }
      final fullUrl = parsedUri.toString();

      if (parsedUri.host != baseHost || seen.contains(fullUrl)) continue;
      final path = parsedUri.path.toLowerCase();
      if (!path.contains('chapter') && !path.contains('/ch-')) continue;

      seen.add(fullUrl);

      final match = _chapterSlugRegex.firstMatch(parsedUri.path);
      if (match != null) {
        final rawNum = match.group(1)!.replaceAll('-', '.');
        final parts = rawNum.split('.').map(int.parse).toList();
        final displayNum = parts.join('.');
        final sortKey = parts.length > 1 ? parts : [parts[0], 0];

        chapters.add(RemoteChapter(
          sortKey: sortKey,
          folderName: 'chapter $displayNum',
          url: fullUrl,
        ));
      }
    }

    chapters.sort();
    return chapters;
  }

  /// Extract panel image URLs from a chapter page.
  Future<List<String>> extractPanelUrls(String chapterUrl) async {
    final response = await _fetchWithRetry(chapterUrl);
    final document = html_parser.parse(response.body);
    final baseUri = _safeUri(chapterUrl);

    final panels = <String>[];
    final seen = <String>{};

    for (final img in document.querySelectorAll('img')) {
      final classes = (img.attributes['class'] ?? '').toLowerCase();
      final src = img.attributes['data-src']?.trim() ??
          img.attributes['data-lazy-src']?.trim() ??
          img.attributes['src']?.trim() ??
          '';

      if (src.isEmpty || src.startsWith('data:')) continue;

      final combined = '$classes $src'.toLowerCase();
      if (_skipKeywords.any((kw) => combined.contains(kw))) continue;

      final hasLazyload = img.attributes.containsKey('lazyload');
      final hasDataSrc = img.attributes.containsKey('data-src');
      final hasDataLazySrc = img.attributes.containsKey('data-lazy-src');
      final hasImagePath =
          combined.contains('/images/') || combined.contains('/uploads/');

      if (!hasLazyload && !hasDataSrc && !hasDataLazySrc && !hasImagePath) {
        continue;
      }

      Uri resolved;
      try {
        resolved = baseUri.resolveUri(_safeUri(src));
      } catch (_) {
        continue;
      }
      final fullUrl = resolved.toString();
      if (!seen.contains(fullUrl)) {
        seen.add(fullUrl);
        panels.add(fullUrl);
      }
    }

    return panels;
  }

  /// Download a single panel image to a file.
  Future<bool> downloadPanel(
    String panelUrl,
    File dest, {
    bool force = false,
  }) async {
    if (!force && await dest.exists() && (await dest.length()) > 0) {
      return false;
    }

    final response = await _fetchWithRetry(panelUrl);
    final tmp = File('${dest.path}.part');
    await tmp.writeAsBytes(response.bodyBytes);
    await tmp.rename(dest.path);
    return true;
  }

  /// Get file extension from a panel URL.
  static String panelExtension(String url) {
    try {
      final path = _safeUri(url).path.toLowerCase();
      final dot = path.lastIndexOf('.');
      if (dot >= 0) {
        final ext = path.substring(dot);
        if (['.jpg', '.jpeg', '.png', '.webp', '.gif'].contains(ext)) {
          return ext;
        }
      }
    } catch (_) {}
    return '.jpg';
  }

  /// Check if a chapter is within the requested range.
  static bool chapterInRange(RemoteChapter ch, double? start, double? end) {
    final numStr = ch.folderName.replaceFirst('chapter ', '');
    final numVal = double.tryParse(numStr) ?? 0;
    if (start != null && numVal < start) return false;
    if (end != null && numVal > end) return false;
    return true;
  }

  /// Download an entire manga series with bounded concurrent panel downloads.
  Future<int> downloadSeries({
    required String seriesUrl,
    required Directory outputDir,
    double? start,
    double? end,
    int concurrency = 5,
    bool Function()? isCancelled,
    void Function(int current, int total, String message)? onProgress,
  }) async {
    onProgress?.call(0, 0, 'Fetching chapter list from $seriesUrl...');

    var chapters = await discoverChapters(seriesUrl);
    chapters = chapters.where((ch) => chapterInRange(ch, start, end)).toList();

    final total = chapters.length;
    if (total == 0) {
      onProgress?.call(0, 0, 'No chapters found at that URL.');
      return 0;
    }

    await LibraryService.ensureNoMedia(outputDir.parent);
    await LibraryService.ensureNoMedia(outputDir);

    var completedChapters = 0;

    for (var idx = 0; idx < total; idx++) {
      if (isCancelled?.call() == true) {
        onProgress?.call(idx, total, 'Download cancelled.');
        break;
      }

      final ch = chapters[idx];
      final panelUrls = await extractPanelUrls(ch.url);
      final chDir = Directory('${outputDir.path}${Platform.pathSeparator}${ch.folderName}');
      if (!await chDir.exists()) {
        await chDir.create(recursive: true);
      }

      final width = panelUrls.length.toString().length.clamp(3, 10);
      var downloaded = 0;
      var skipped = 0;

      for (var offset = 0; offset < panelUrls.length; offset += concurrency) {
        if (isCancelled?.call() == true) break;

        final endBatch = (offset + concurrency).clamp(0, panelUrls.length);
        final batchFutures = <Future<bool?>>[];

        for (var pIdx = offset; pIdx < endBatch; pIdx++) {
          final pUrl = panelUrls[pIdx];
          final ext = panelExtension(pUrl);
          final fileName = '${(pIdx + 1).toString().padLeft(width, '0')}$ext';
          final dest = File('${chDir.path}${Platform.pathSeparator}$fileName');

          batchFutures.add(
            downloadPanel(pUrl, dest).then<bool?>((v) => v).catchError((_) => null),
          );
        }

        final results = await Future.wait(batchFutures);
        for (final res in results) {
          if (res == true) {
            downloaded++;
          } else {
            skipped++;
          }
        }
      }

      completedChapters++;
      onProgress?.call(
        idx + 1,
        total,
        '[${idx + 1}/$total] ${ch.folderName}: $downloaded downloaded, $skipped skipped',
      );
    }

    return completedChapters;
  }
}

/// Represents a discovered chapter from a remote site.
class RemoteChapter implements Comparable<RemoteChapter> {
  final List<int> sortKey;
  final String folderName;
  final String url;

  const RemoteChapter({
    required this.sortKey,
    required this.folderName,
    required this.url,
  });

  @override
  int compareTo(RemoteChapter other) {
    for (var i = 0; i < sortKey.length && i < other.sortKey.length; i++) {
      final cmp = sortKey[i].compareTo(other.sortKey[i]);
      if (cmp != 0) return cmp;
    }
    return sortKey.length.compareTo(other.sortKey.length);
  }
}

/// Sanitize a string for use as a folder name.
String sanitizeFolderName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_').trim();
  return cleaned.isEmpty ? 'manga' : cleaned;
}
