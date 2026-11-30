import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:manga_reader_mobile/main.dart';
import 'package:manga_reader_mobile/services/library_service.dart';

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
}
