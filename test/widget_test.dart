import 'package:flutter_test/flutter_test.dart';

import 'package:manga_reader_mobile/main.dart';

void main() {
  testWidgets('Library screen renders app bar', (WidgetTester tester) async {
    await tester.pumpWidget(const MangaReaderMobileApp());
    expect(find.text('Manga Library'), findsOneWidget);
  });
}
