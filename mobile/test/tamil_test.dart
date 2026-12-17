import 'dart:io';

import 'package:ai_billing/core/api.dart';
import 'package:ai_billing/core/local_store.dart';
import 'package:ai_billing/core/session.dart';
import 'package:ai_billing/core/strings.dart';
import 'package:ai_billing/l10n/tamil.dart';
import 'package:ai_billing/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';
import 'fakes.dart';
import 'phase2_flow_test.dart' show Rig;

/// Reads adjacent string literals ('a' 'b') starting at [i]. Returns the
/// joined text and where it ended, or null when no literal starts there.
(String, int)? _literal(String s, int i) {
  final parts = <String>[];
  while (true) {
    while (i < s.length && ' \t\r\n'.contains(s[i])) {
      i++;
    }
    if (i >= s.length || (s[i] != "'" && s[i] != '"')) break;
    final q = s[i++];
    final b = StringBuffer();
    while (s[i] != q) {
      if (s[i] == r'\') {
        b.write(s[i + 1]);
        i += 2;
        continue;
      }
      b.write(s[i++]);
    }
    i++;
    parts.add(b.toString());
  }
  return parts.isEmpty ? null : (parts.join(), i);
}

/// Every English phrase the app passes to `t(...)` or `plural(...)`.
Set<String> _phrasesInCode() {
  final found = <String>{};
  final call = RegExp(r'(?<![A-Za-z0-9_])(t|plural)\(');
  for (final f in Directory('lib').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    if (f.path.contains('l10n') || f.path.endsWith('strings.dart')) continue;
    final s = f.readAsStringSync();
    for (final m in call.allMatches(s)) {
      var i = m.end;
      if (m.group(1) == 'plural') {
        var depth = 0;
        while (!(s[i] == ',' && depth == 0)) {
          if ('([{'.contains(s[i])) depth++;
          if (')]}'.contains(s[i])) depth--;
          i++;
        }
        final one = _literal(s, i + 1);
        if (one == null) continue;
        found.add(one.$1);
        var j = one.$2;
        while (' \n,'.contains(s[j])) {
          j++;
        }
        final many = _literal(s, j);
        if (many != null) found.add(many.$1);
      } else {
        final lit = _literal(s, i);
        if (lit != null) found.add(lit.$1);
      }
    }
  }
  return found;
}

Set<String> _names(String s) =>
    RegExp(r'\{\w+\}').allMatches(s).map((m) => m.group(0)!).toSet();

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    appLanguage.value = AppLanguage.english;
  });

  test('every phrase on screen has Tamil with the same {names}', () {
    final phrases = _phrasesInCode()
      // Labels kept in lists and translated where they are shown.
      ..addAll(['Cash', 'UPI', 'Card', 'Bank', 'Cheque', 'All', 'Others']);
    expect(phrases.length, greaterThan(200));
    expect(missingIn(AppLanguage.tamil, phrases), isEmpty);
    for (final p in phrases) {
      expect(_names(tamilStrings[p]!), _names(p), reason: p);
    }
    // Nothing left over in the table from words the app no longer shows.
    expect(tamilStrings.keys.toSet().difference(phrases), isEmpty);
  });

  test('t fills names, falls back to English and picks one or many', () {
    expect(t('Sent to {printer}', {'printer': 'PSF588'}), 'Sent to PSF588');
    expect(plural(1, '{n} bill today', '{n} bills today'), '1 bill today');
    expect(plural(3, '{n} bill today', '{n} bills today'), '3 bills today');
    appLanguage.value = AppLanguage.tamil;
    expect(
      t('Sent to {printer}', {'printer': 'PSF588'}),
      'PSF588-க்கு அனுப்பப்பட்டது',
    );
    expect(plural(3, '{n} bill today', '{n} bills today'), 'இன்று 3 பில்கள்');
    expect(t('A phrase nobody translated'), 'A phrase nobody translated');
  });

  testWidgets('switch to Tamil from More, on a small phone, and back', (
    tester,
  ) async {
    final rig = Rig();
    await rig.start(tester, size: const Size(720, 1520), ratio: 2.0);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('more-language')),
      300,
    );
    await tester.ensureVisible(find.byKey(const Key('more-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('more-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('language-ta')));
    await tester.pumpAndSettle();

    // The open screen redraws in Tamil and stays open.
    expect(find.text('மொழி'), findsOneWidget);
    expect(find.text('தமிழ்'), findsOneWidget);
    expect(find.text('மேலும்'), findsWidgets);
    expect(find.text('முகப்பு'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_language'), 'ta');

    // Every main screen draws in Tamil without running out of room.
    await tester.tap(find.text('முகப்பு'));
    await tester.pumpAndSettle();
    expect(find.text('இன்றைய விற்பனை'), findsOneWidget);
    await tester.tap(find.text('பில்கள்'));
    await tester.pumpAndSettle();
    expect(find.text('செலுத்தவில்லை'), findsWidgets);
    await tester.tap(find.text('வாடிக்கையாளர்கள்'));
    await tester.pumpAndSettle();
    expect(find.text('வாடிக்கையாளர்களிடம் வசூலிக்க வேண்டியது'), findsOneWidget);

    await rig.openNewBill(tester);
    expect(find.text('புதிய பில்'), findsWidgets);
    await tester.tap(find.widgetWithText(OutlinedButton, 'சேர்').first);
    await tester.pump();
    expect(find.text('1 பொருள்'), findsOneWidget);
    await tester.tap(find.text('கட்டணம் வாங்கு'));
    await tester.pumpAndSettle();
    expect(find.text('வாடிக்கையாளர் எப்படிச் செலுத்துகிறார்?'), findsOneWidget);
    expect(find.text('ரொக்கம்'), findsOneWidget);
    await tester.tap(find.textContaining('விற்பனையை முடி'));
    await tester.pumpAndSettle();
    expect(find.text('விற்பனை முடிந்தது'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('முடிந்தது'));
    await tester.pumpAndSettle();

    // And back to English.
    await tester.tap(find.text('மேலும்').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('more-language')),
      300,
    );
    await tester.ensureVisible(find.byKey(const Key('more-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('more-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('language-en')));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(prefs.getString('app_language'), 'en');
  });

  testWidgets('the sign-in screen switches language, and the phone '
      'remembers it next time', (tester) async {
    final server = FakeServer();
    Session session() => Session(
      api: ApiClient(
        baseUrl: 'https://shop.test/api',
        httpClient: MockClient(server.handle),
      ),
      store: MemoryStore(),
      printerPort: FakePrinterPort(),
    );

    final first = session();
    await first.restore();
    await tester.pumpWidget(BillingApp(session: first));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    await tester.tap(find.byKey(const Key('login-language')));
    await tester.pumpAndSettle();
    expect(find.text('உள்நுழை'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);

    // A fresh start, like opening the app again tomorrow.
    appLanguage.value = AppLanguage.english;
    final second = session();
    await second.restore();
    expect(appLanguage.value, AppLanguage.tamil);
    await tester.pumpWidget(BillingApp(session: second));
    await tester.pumpAndSettle();
    expect(find.text('AI Billing-க்கு வரவேற்கிறோம்'), findsOneWidget);
  });
}
