import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/manga.dart';

/// Service to scan, manage, and persist the manga library.
///
/// Uses the same folder structure as the desktop app:
/// `library/<Manga Name>/chapter 1/001.jpg`
///
/// On Android, when storage permission is granted, stores directly under
/// `/storage/emulated/0/MangaReader/library` so folders are visible and
/// manageable in the device's file manager.
class LibraryService {
  static const _imageExtensions = {'.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp'};
  static final _numberRegex = RegExp(r'(\d+(?:\.\d+)?)');
  static const _customPathKey = 'custom_library_path';
  static const androidPublicRoot = '/storage/emulated/0/MangaReader/library';
  static const _mediaChannel = MethodChannel('com.mascherea.manga_reader_mobile/media');

  /// Create a `.nomedia` file inside [dir] so Android Gallery/MediaStore ignores manga images.
  static Future<void> ensureNoMedia(Directory dir) async {
    try {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final noMedia = File('${dir.path}${Platform.pathSeparator}.nomedia');
      final createdNow = !await noMedia.exists();
      if (createdNow) {
        await noMedia.create();
      }
      if (Platform.isAndroid && createdNow) {
        try {
          await _mediaChannel.invokeMethod('scanPath', {'path': noMedia.path});
        } catch (_) {
          // Ignore when running outside Android or in unit tests
        }
      }
    } catch (_) {
      // Ignore filesystem errors on restricted folders
    }
  }

  /// Check whether public external storage access is granted on Android.
  static Future<bool> hasPublicStorageAccess() async {
    if (!Platform.isAndroid) return true;
    if (await Permission.manageExternalStorage.isGranted) return true;
    if (await Permission.storage.isGranted) return true;
    return false;
  }

  /// Request storage permission on Android so `MangaReader/library` is accessible.
  static Future<bool> requestPublicStorageAccess() async {
    if (!Platform.isAndroid) return true;

    var manageStatus = await Permission.manageExternalStorage.status;
    if (!manageStatus.isGranted) {
      manageStatus = await Permission.manageExternalStorage.request();
    }
    if (manageStatus.isGranted) return true;

    var storageStatus = await Permission.storage.status;
    if (!storageStatus.isGranted) {
      storageStatus = await Permission.storage.request();
    }
    return storageStatus.isGranted;
  }

  /// Resolve the active library directory.
  static Future<Directory> getLibraryDir() async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getString(_customPathKey);
    if (custom != null && custom.trim().isNotEmpty) {
      final dir = Directory(custom.trim());
      try {
        await ensureNoMedia(dir);
        return dir;
      } catch (_) {
        // Fall through to defaults if custom path is inaccessible
      }
    }

    if (Platform.isAndroid && await hasPublicStorageAccess()) {
      final publicDir = Directory(androidPublicRoot);
      try {
        await ensureNoMedia(publicDir);
        return publicDir;
      } catch (_) {
        // Fall through to app-specific external storage
      }
    }

    if (Platform.isAndroid) {
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        final libDir = Directory('${extDir.path}/library');
        await ensureNoMedia(libDir);
        return libDir;
      }
    }

    final appDir = await getApplicationDocumentsDirectory();
    final libDir = Directory('${appDir.path}/library');
    await ensureNoMedia(libDir);
    return libDir;
  }

  /// Save or clear a custom library path.
  static Future<void> setCustomLibraryPath(String? path) async {
    final prefs = await SharedPreferences.getInstance();
    if (path == null || path.trim().isEmpty) {
      await prefs.remove(_customPathKey);
    } else {
      await prefs.setString(_customPathKey, path.trim());
    }
  }

  /// Scan the library folder for manga series.
  static Future<List<MangaEntry>> scanLibrary(Directory libraryDir) async {
    if (!await libraryDir.exists()) return [];
    await ensureNoMedia(libraryDir);

    final entries = <MangaEntry>[];
    await for (final entity in libraryDir.list()) {
      if (entity is! Directory) continue;
      final chapters = await scanChapters(entity);
      if (chapters.isEmpty) continue;

      File? cover;
      if (chapters.isNotEmpty && chapters.first.pages.isNotEmpty) {
        cover = chapters.first.pages.first;
      }

      entries.add(MangaEntry(
        name: _basename(entity.path),
        path: entity,
        chapterCount: chapters.length,
        coverPath: cover,
      ));
    }

    entries.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return entries;
  }

  /// Scan chapters inside a manga folder.
  static Future<List<Chapter>> scanChapters(Directory mangaDir) async {
    if (!await mangaDir.exists()) return [];

    final chapters = <Chapter>[];
    await for (final entity in mangaDir.list()) {
      if (entity is! Directory) continue;

      final pages = <File>[];
      await for (final file in entity.list()) {
        if (file is File) {
          final dot = file.path.lastIndexOf('.');
          final ext = dot >= 0 ? file.path.substring(dot).toLowerCase() : '';
          if (_imageExtensions.contains(ext)) {
            pages.add(file);
          }
        }
      }

      if (pages.isNotEmpty) {
        pages.sort((a, b) => _basename(a.path).toLowerCase().compareTo(_basename(b.path).toLowerCase()));
        chapters.add(Chapter(
          name: _basename(entity.path),
          pages: pages,
        ));
      }
    }

    chapters.sort((a, b) => _compareChapterNames(a.name, b.name));
    return chapters;
  }

  /// Delete a manga folder and all its chapters from the library.
  static Future<void> deleteManga(MangaEntry entry) async {
    if (await entry.path.exists()) {
      await entry.path.delete(recursive: true);
    }
  }

  /// Delete a single chapter folder from a manga directory.
  static Future<void> deleteChapter(Directory mangaDir, String chapterName) async {
    final chapterDir = Directory('${mangaDir.path}${Platform.pathSeparator}$chapterName');
    if (await chapterDir.exists()) {
      await chapterDir.delete(recursive: true);
    }
  }

  /// Save reading position.
  static Future<void> saveReadingPosition({
    required String mangaName,
    required String chapterName,
    required int page,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_manga', mangaName);
    await prefs.setString('last_chapter_$mangaName', chapterName);
    await prefs.setInt('last_page_$mangaName', page);
  }

  /// Load reading position for a manga.
  static Future<Map<String, dynamic>> loadReadingPosition(String mangaName) async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'chapter': prefs.getString('last_chapter_$mangaName') ?? '',
      'page': prefs.getInt('last_page_$mangaName') ?? 0,
    };
  }

  static String _basename(String fullPath) {
    final normalized = fullPath.replaceAll('\\', '/');
    final parts = normalized.split('/').where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? fullPath : parts.last;
  }

  static int _compareChapterNames(String a, String b) {
    final aMatch = _numberRegex.firstMatch(a);
    final bMatch = _numberRegex.firstMatch(b);

    if (aMatch != null && bMatch != null) {
      final aNums = aMatch.group(1)!.split('.').map((p) => int.tryParse(p) ?? 0).toList();
      final bNums = bMatch.group(1)!.split('.').map((p) => int.tryParse(p) ?? 0).toList();
      final maxLen = aNums.length > bNums.length ? aNums.length : bNums.length;
      for (var i = 0; i < maxLen; i++) {
        final av = i < aNums.length ? aNums[i] : 0;
        final bv = i < bNums.length ? bNums[i] : 0;
        final cmp = av.compareTo(bv);
        if (cmp != 0) return cmp;
      }
    }
    return a.toLowerCase().compareTo(b.toLowerCase());
  }
}
