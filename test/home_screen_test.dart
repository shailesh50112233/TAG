import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tag/screens/home_screen.dart';
import 'package:tag/services/assistant.dart';
import 'package:tag/theme.dart';

void main() {
  // Measure with the app's real fonts, not the test placeholder.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader('Outfit')
          ..addFont(rootBundle.load('assets/fonts/Outfit-400.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Outfit-500.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Outfit-600.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Outfit-700.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Outfit-800.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Outfit-900.ttf')))
        .load();
  });

  Future<Assistant> open(WidgetTester t, {double text = 1, bool dark = false}) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Assistant();
    await t.pumpWidget(
      MaterialApp(
        theme: dark ? TagTheme.dark() : TagTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(size: const Size(360, 720), textScaler: TextScaler.linear(text)),
          child: HomeScreen(assistant: a, onLock: () {}),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    return a;
  }

  /// How visible the page holding [f] is, whatever else is stacked on it.
  double opacity(WidgetTester t, Finder f) => t
      .widget<FadeTransition>(
        find.ancestor(of: f, matching: find.byType(FadeTransition), matchRoot: true).first,
      )
      .opacity
      .value;

  testWidgets('tabs switch both ways', (t) async {
    await open(t);
    final settings = find.text('Accessibility service');
    for (var i = 0; i < 2; i++) {
      await t.tap(find.text('Settings').last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(
        t
            .widget<AnimatedOpacity>(
              find.ancestor(of: settings, matching: find.byType(AnimatedOpacity)).first,
            )
            .opacity,
        1,
      );
      await t.tap(find.text('Home').last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(opacity(t, find.ancestor(of: settings, matching: find.byType(Scaffold)).first), 0);
    }
    await t.pumpWidget(const SizedBox());
  });

  for (final (scale, dark) in [(1.0, false), (1.3, false), (1.3, true)]) {
    testWidgets('fits a small phone at text size $scale${dark ? ', dark' : ''}', (t) async {
      final a = await open(t, text: scale, dark: dark);
      a.lang = ListenLang.hindi;
      a.listening = true;
      a.partial = 'यूट्यूब पर अरिजीत सिंह का गाना चलाओ';
      a.messages.add(ChatMessage(Speaker.tag, 'x' * 80, chip: 'Open YouTube'));
      a.clear();
      await t.pump(const Duration(milliseconds: 400));
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -500));
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpWidget(const SizedBox());
    });
  }
}
