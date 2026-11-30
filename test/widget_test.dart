import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:manga_reader_mobile/main.dart';
import 'package:manga_reader_mobile/services/library_service.dart';

void main() {
  testWidgets('Library screen renders app bar', (WidgetTester tester) async {
    await tester.pumpWidget(const MangaReaderMobileApp());
    expect(find.text('Manga Library'), findsOneWidget);
  });

  test('scanLibrary returns empty for empty dir', () async {
    final tempDir = await Directory.systemTemp.createTemp('manga_scan_test_');
    try {
      final entries = await LibraryService.scanLibrary(tempDir);
      expect(entries, isEmpty);
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('scanLibrary finds manga with chapters', () async {
    final tempDir = await Directory.systemTemp.createTemp('manga_lib_test_');
    try {
      // Create: tempDir/Test Manga/chapter 1/001.jpg
      final chDir = Directory('${tempDir.path}${Platform.pathSeparator}Test Manga${Platform.pathSeparator}chapter 1');
      await chDir.create(recursive: true);
      // Write a minimal valid JPEG (smallest valid JFIF)
      final imgFile = File('${chDir.path}${Platform.pathSeparator}001.jpg');
      await imgFile.writeAsBytes([
        0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
        0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0xFF, 0xD9,
      ]);

      final entries = await LibraryService.scanLibrary(tempDir);
      expect(entries.length, 1);
      expect(entries.first.name, 'Test Manga');
      expect(entries.first.chapterCount, 1);
      expect(entries.first.coverPath?.path, imgFile.path);
    } finally {
      await tempDir.delete(recursive: true);
    }
  });
}
