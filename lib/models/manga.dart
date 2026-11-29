import 'dart:io';

/// Represents a manga series in the library.
class MangaEntry {
  final String name;
  final Directory path;
  final int chapterCount;
  final File? coverPath;

  const MangaEntry({
    required this.name,
    required this.path,
    required this.chapterCount,
    this.coverPath,
  });
}

/// Represents a single chapter with its page image files.
class Chapter {
  final String name;
  final List<File> pages;

  const Chapter({
    required this.name,
    required this.pages,
  });
}
