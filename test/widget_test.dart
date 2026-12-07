import 'package:flutter_test/flutter_test.dart';
import 'package:akoryy/main.dart';

void main() {
  testWidgets('App renders main navigation tabs and My Wave header',
      (WidgetTester tester) async {
    await tester.pumpWidget(const AkoryyApp());
    await tester.pump();

    expect(find.text('Моя волна'), findsOneWidget);
    expect(find.text('Главная'), findsOneWidget);
    expect(find.text('Поиск'), findsAtLeastNWidgets(1));
    expect(find.text('Плейлисты'), findsOneWidget);

    await tester.tap(find.text('Плейлисты'));
    await tester.pump();
    expect(find.text('Понравившиеся'), findsAtLeastNWidgets(1));
    expect(find.text('Скачанные'), findsAtLeastNWidgets(1));
  });
}
