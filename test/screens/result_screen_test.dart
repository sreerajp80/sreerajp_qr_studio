import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sreerajp_qr_studio/l10n/gen/app_localizations.dart';
import 'package:sreerajp_qr_studio/l10n/fallback_localizations.dart';
import 'package:sreerajp_qr_studio/models/app_message.dart';
import 'package:sreerajp_qr_studio/models/code_content_type.dart';
import 'package:sreerajp_qr_studio/models/dom_sandbox_result.dart';
import 'package:sreerajp_qr_studio/models/safety_check_result.dart';
import 'package:sreerajp_qr_studio/providers/scan_provider.dart';
import 'package:sreerajp_qr_studio/screens/result_screen.dart';
import 'package:sreerajp_qr_studio/services/dom_sandbox_service.dart';
import 'package:sreerajp_qr_studio/services/stego_qr_service.dart';
import 'package:sreerajp_qr_studio/services/url_safety_service.dart';

import '../helpers/accessibility_checks.dart';

/// Returns a fixed mix of checks: 1 failed, 2 passed, 2 skipped.
class _FakeUrlSafetyService extends UrlSafetyService {
  final bool withFailure;
  _FakeUrlSafetyService({this.withFailure = true});

  @override
  Future<bool> isActiveProbingEnabled() async => false;

  @override
  Future<List<SafetyCheckResult>> runAllChecks(String url) async => [
    const SafetyCheckResult(
      checkName: AppMessage(AppMessageKey.checkNameHttps),
      passed: true,
      message: AppMessage(AppMessageKey.sslValid),
    ),
    const SafetyCheckResult(
      checkName: AppMessage(AppMessageKey.checkNamePattern),
      passed: true,
      message: AppMessage(AppMessageKey.sslValid),
    ),
    SafetyCheckResult(
      checkName: const AppMessage(AppMessageKey.checkNameShortener),
      passed: !withFailure,
      message: const AppMessage(AppMessageKey.shortenerPossibleRandomPath),
    ),
    const SafetyCheckResult(
      checkName: AppMessage(AppMessageKey.checkNameVirusTotal),
      passed: true,
      message: AppMessage(AppMessageKey.virusTotalSkippedNoKey),
      skipped: true,
    ),
    const SafetyCheckResult(
      checkName: AppMessage(AppMessageKey.checkNamePhishTank),
      passed: true,
      message: AppMessage(AppMessageKey.phishTankSkippedDisabled),
      skipped: true,
    ),
  ];
}

class _FakeDomSandboxService extends DomSandboxService {
  @override
  Future<DomSandboxResult> analyzeAndRender(
    String url, {
    bool activeProbing = false,
  }) async => DomSandboxResult(
    url: url,
    blockedScriptsCount: 0,
    blockedTrackersCount: 0,
    blockedIframesCount: 0,
    hasOpenRedirect: false,
    sslValid: true,
    sslDetails: const AppMessage(AppMessageKey.sslValid),
    isSanitized: true,
    statusMessage: const AppMessage(AppMessageKey.domStatusSafe),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<ScanProvider> pumpResult(
    WidgetTester tester, {
    bool withFailure = true,
    Locale locale = const Locale('en'),
  }) async {
    // Phone-sized screen so "visible without scrolling" means something.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    const url = 'https://l.ead.me/bfbQcY';
    final provider = ScanProvider(
      urlSafetyService: _FakeUrlSafetyService(withFailure: withFailure),
      domSandboxService: _FakeDomSandboxService(),
    );
    provider.setScanResult(url, CodeContentType.url);
    await tester.runAsync(() => provider.checkUrlSafety(url));

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            FallbackMaterialLocalizationsDelegate(),
            FallbackCupertinoLocalizationsDelegate(),
            FallbackWidgetsLocalizationsDelegate(),
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ResultScreen(),
        ),
      ),
    );
    await tester.pump();
    return provider;
  }

  bool isOnScreen(WidgetTester tester, Finder finder) {
    final rect = tester.getRect(finder);
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    return rect.top >= 0 && rect.bottom <= size.height;
  }

  group('ResultScreen legacy crypto note', () {
    const passphrase = 'note-test-passphrase';
    const noteKey = Key('legacyCryptoFormatNote');

    Future<ScanProvider> pumpStego(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      final payload = StegoQrService().createStegoPayload(
        secretPayload: 'hidden text',
        passphrase: passphrase,
        decoyText: 'Plain decoy',
      );
      final provider = ScanProvider(
        urlSafetyService: _FakeUrlSafetyService(),
        domSandboxService: _FakeDomSandboxService(),
      );
      provider.setScanResult(payload, CodeContentType.text);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: ResultScreen(),
          ),
        ),
      );
      await tester.pump();
      return provider;
    }

    testWidgets('No note while the StegoQR layer is locked', (tester) async {
      await pumpStego(tester);
      expect(find.byKey(noteKey), findsNothing);
    });

    testWidgets('Note shows after unlocking a v1 StegoQR', (tester) async {
      final provider = await pumpStego(tester);
      await tester.runAsync(
        () async => provider.unlockStegoWithPassphrase(passphrase),
      );
      await tester.pump();

      expect(find.byKey(noteKey), findsOneWidget);
      expect(
        find.text(
          'Old encryption format. It is weaker, and changes to the '
          'content cannot be detected.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Right passphrase after a wrong one removes the red error', (
      tester,
    ) async {
      final provider = await pumpStego(tester);
      await tester.runAsync(
        () async => provider.unlockStegoWithPassphrase('wrong passphrase'),
      );
      await tester.pump();
      expect(find.byIcon(Icons.error_outline), findsOneWidget);

      await tester.runAsync(
        () async => provider.unlockStegoWithPassphrase(passphrase),
      );
      await tester.pump();
      expect(find.byIcon(Icons.lock_open), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsNothing);
    });

    testWidgets('Empty passphrase keeps the dialog open with a message', (
      tester,
    ) async {
      await pumpStego(tester);
      await tester.tap(find.widgetWithIcon(OutlinedButton, Icons.key));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Passphrase cannot be empty'), findsOneWidget);

      // Typing removes the message again.
      await tester.enterText(find.byType(TextField), 'x');
      await tester.pump();
      expect(find.text('Passphrase cannot be empty'), findsNothing);
    });
  });

  group('ResultScreen narrow screen (720 px wide)', () {
    Future<void> pumpNarrowStego(WidgetTester tester, Locale locale) async {
      // 720 x 1600 px at 2.0 = 360 x 800 dp, a common small phone.
      tester.view.physicalSize = const Size(720, 1600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final payload = StegoQrService().createStegoPayload(
        secretPayload: 'hidden text',
        passphrase: 'pw',
        decoyText: 'Plain decoy',
      );
      final provider = ScanProvider(
        urlSafetyService: _FakeUrlSafetyService(),
        domSandboxService: _FakeDomSandboxService(),
      );
      provider.setScanResult(payload, CodeContentType.text);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              FallbackMaterialLocalizationsDelegate(),
              FallbackCupertinoLocalizationsDelegate(),
              FallbackWidgetsLocalizationsDelegate(),
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ResultScreen(),
          ),
        ),
      );
      await tester.pump();
    }

    for (final code in ['en', 'ml', 'sa']) {
      testWidgets('No button text is cut off in $code', (tester) async {
        await pumpNarrowStego(tester, Locale(code));
        expect(tester.takeException(), isNull);

        // Buttons only: the test font draws every letter as a wide box, so
        // a free-standing title looks far longer here than on a phone.
        final buttonText = find.descendant(
          of: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          matching: find.byType(RichText),
        );
        final cutOff = <String>[];
        for (final element in buttonText.evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          if (paragraph.didExceedMaxLines) {
            cutOff.add(paragraph.text.toPlainText());
          }
        }
        expect(cutOff, isEmpty);
      });
    }
  });

  group('ResultScreen compact layout', () {
    testWidgets('Open, Copy, Share and More are visible without scrolling', (
      tester,
    ) async {
      await pumpResult(tester);

      for (final label in ['Open in Browser', 'Copy', 'Share']) {
        final finder = find.text(label);
        expect(finder, findsOneWidget, reason: label);
        expect(isOnScreen(tester, finder), isTrue, reason: label);
      }
      expect(find.byTooltip('More actions'), findsOneWidget);
    });

    testWidgets('Verdict card shows failed count and checks passed', (
      tester,
    ) async {
      await pumpResult(tester);

      // The one finding is a low "possible short link" note (10 points), so
      // the link is still safe: green, with the note counted.
      expect(find.text('No serious issues (1 note)'), findsOneWidget);
      expect(find.text('🛡️ 90% Safe'), findsOneWidget);
      // 3 checks ran (2 skipped are not counted), 2 of them passed.
      expect(find.textContaining('2 of 3 checks passed'), findsOneWidget);
    });

    testWidgets('Passed and skipped checks are folded by default', (
      tester,
    ) async {
      await pumpResult(tester);

      expect(find.text('Show 2 passed'), findsOneWidget);
      expect(find.text('2 skipped'), findsOneWidget);
      expect(find.text('VirusTotal'), findsNothing);

      await tester.ensureVisible(find.text('2 skipped'));
      await tester.tap(find.text('2 skipped'));
      await tester.pump();

      expect(find.text('VirusTotal'), findsOneWidget);
      expect(find.text('Set up in Settings'), findsOneWidget);
    });

    testWidgets('More sheet holds Scan another, but no Decrypt for a link', (
      tester,
    ) async {
      await pumpResult(tester);

      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();

      // A plain link is not encrypted, so "Decrypt" is not offered.
      expect(find.text('Decrypt Payload'), findsNothing);
      expect(find.text('Scan Another Code'), findsOneWidget);
    });

    testWidgets('Confirm dialog names the issue count', (tester) async {
      await pumpResult(tester);

      await tester.tap(find.text('Open in Browser'));
      await tester.pumpAndSettle();

      expect(
        find.text('This link has 1 issue. Open it anyway?'),
        findsOneWidget,
      );
    });

    testWidgets('Copy and Share have a real size for TalkBack', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpResult(tester);

      for (final label in ['Copy', 'Share']) {
        final node = tester.getSemantics(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(OutlinedButton),
          ),
        );
        expect(node.rect.isEmpty, isFalse, reason: label);
        expect(node.flagsCollection.isButton, isTrue, reason: label);
      }
      handle.dispose();
    });

    testWidgets('No failures shows the no-issues verdict', (tester) async {
      await pumpResult(tester, withFailure: false);

      expect(find.text('No issues found'), findsOneWidget);
      expect(find.textContaining('3 of 3 checks passed'), findsOneWidget);
    });

    for (final code in ['en', 'ml', 'sa']) {
      testWidgets('Lays out without overflow in $code', (tester) async {
        await pumpResult(tester, locale: Locale(code));
        expect(tester.takeException(), isNull);
        expectAllIconButtonsHaveTooltips(tester);
        await tester.tap(
          find.byTooltip(
            lookupAppLocalizations(Locale(code)).tooltipResultMoreActions,
          ),
        );
        // Any overflow is reported by the framework and fails the test.
        await tester.pumpAndSettle();
      });
    }
  });
}
