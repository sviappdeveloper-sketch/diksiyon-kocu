import 'package:diksiyon_kocu/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App renders 4 Turkish tabs and switches between them', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: DiksiyonKocuApp()));
    await tester.pumpAndSettle();

    final navBar = find.byType(NavigationBar);
    expect(navBar, findsOneWidget);

    for (final label in ['Bugün', 'Dersler', 'Stüdyo', 'İlerleme']) {
      expect(
        find.descendant(of: navBar, matching: find.text(label)),
        findsOneWidget,
      );
    }

    // Initially on Bugün tab.
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Bugün')),
      findsOneWidget,
    );

    // Switch through remaining tabs and verify each placeholder screen renders.
    for (final label in ['Dersler', 'Stüdyo', 'İlerleme', 'Bugün']) {
      await tester.tap(
        find.descendant(of: navBar, matching: find.text(label)),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text(label)),
        findsOneWidget,
      );
    }
  });
}
