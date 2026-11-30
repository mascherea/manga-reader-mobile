import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'package:manga_reader_mobile/main.dart';
import 'package:manga_reader_mobile/services/library_service.dart';

// Valid 1x1 transparent PNG
final _samplePngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  testWidgets('Library screen renders app bar', (WidgetTester tester) async {
    await tester.pumpWidget(const MangaReaderMobileApp());
    expect(find.text('Manga Library'), findsOneWidget);
  });

  test('ensureNoMedia creates .nomedia and scanLibrary ignores it', () async {
    final tempDir = await Directory.systemTemp.createTemp('manga_nomedia_test_');
    try {
      await LibraryService.ensureNoMedia(tempDir);
      final noMediaFile = File('${tempDir.path}${Platform.pathSeparator}.nomedia');
      expect(await noMediaFile.exists(), isTrue);

      final entries = await LibraryService.scanLibrary(tempDir);
      expect(entries, isEmpty);
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('hideExistingImages renames images to .manga and engine still decodes them', () async {
    final tempDir = await Directory.systemTemp.createTemp('manga_hide_test_');
    try {
      final chDir = Directory('${tempDir.path}${Platform.pathSeparator}Test Manga${Platform.pathSeparator}chapter 1');
      await chDir.create(recursive: true);
      final oldFile = File('${chDir.path}${Platform.pathSeparator}001.jpg');
      await oldFile.writeAsBytes(_samplePngBytes);

      final renamedCount = await LibraryService.hideExistingImages(tempDir);
      expect(renamedCount, 1);
      expect(await oldFile.exists(), isFalse);

      final hiddenFile = File('${chDir.path}${Platform.pathSeparator}001.manga');
      expect(await hiddenFile.exists(), isTrue);

      final entries = await LibraryService.scanLibrary(tempDir);
      expect(entries.length, 1);
      expect(entries.first.chapterCount, 1);
      expect(entries.first.coverPath?.path, hiddenFile.path);

      final codec = await ui.instantiateImageCodec(await hiddenFile.readAsBytes());
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 1);
      expect(frame.image.height, 1);
      frame.image.dispose();
      codec.dispose();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });
}
