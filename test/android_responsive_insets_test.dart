import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/core/widgets/app_bottom_sheet.dart';
import 'package:dr_room/features/admin/admin_dashboard_shell.dart';
import 'package:dr_room/features/emergency/emergency_sos_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _harness({
  required Size size,
  required EdgeInsets viewPadding,
  EdgeInsets viewInsets = EdgeInsets.zero,
  required Widget child,
}) {
  return MaterialApp(
    locale: const Locale('ckb'),
    supportedLocales: const [
      Locale('ckb'),
      Locale('kmr'),
      Locale('ar'),
      Locale('en'),
    ],
    localizationsDelegates: const [
      CkbMaterialLocalizations(),
      CkbWidgetLocalizations(),
      CkbCupertinoLocalizations(),
      ...GlobalMaterialLocalizations.delegates,
    ],
    builder: (context, inner) {
      final base = MediaQuery.of(context);
      return MediaQuery(
        data: base.copyWith(
          size: size,
          viewPadding: viewPadding,
          padding: viewPadding,
          viewInsets: viewInsets,
        ),
        child: inner ?? const SizedBox.shrink(),
      );
    },
    home: child,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AppInsets responsive geometry', () {
    testWidgets('clears Android 3-button nav, gesture nav, iOS home indicator, and keyboard cleanly', (
      tester,
    ) async {
      Future<({double clearance, double floating, double scrollable, double maxH})>
          measure({
        required Size size,
        required EdgeInsets viewPadding,
        EdgeInsets viewInsets = EdgeInsets.zero,
      }) async {
        late double clearance;
        late double floating;
        late double scrollable;
        late double maxH;

        await tester.pumpWidget(
          _harness(
            size: size,
            viewPadding: viewPadding,
            viewInsets: viewInsets,
            child: Builder(
              builder: (context) {
                clearance = AppInsets.bottomBarClearance(context, extra: 20);
                floating = AppInsets.floatingBottomOffset(
                  context,
                  fallback: 16,
                  extraAboveBar: 10,
                );
                scrollable = AppInsets.scrollableBottomClearance(
                  context,
                  extra: 24,
                );
                maxH = AppInsets.sheetMaxHeight(context, ratio: 0.88, topGap: 12);
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        return (
          clearance: clearance,
          floating: floating,
          scrollable: scrollable,
          maxH: maxH,
        );
      }

      // 1. Android 3-button navigation bar (48dp)
      final android3Btn = await measure(
        size: const Size(400, 800),
        viewPadding: const EdgeInsets.only(top: 24, bottom: 48),
      );
      expect(android3Btn.clearance, 68.0);
      expect(android3Btn.floating, 58.0);
      expect(android3Btn.scrollable, 72.0);
      expect(android3Btn.maxH, lessThanOrEqualTo(800 - 24 - 12));

      // 2. Android gesture navigation bar (24dp)
      final androidGesture = await measure(
        size: const Size(400, 800),
        viewPadding: const EdgeInsets.only(top: 24, bottom: 24),
      );
      expect(androidGesture.clearance, 44.0);
      expect(androidGesture.floating, 34.0);
      expect(androidGesture.scrollable, 48.0);

      // 3. iPhone home indicator (34pt)
      final iphone = await measure(
        size: const Size(393, 852),
        viewPadding: const EdgeInsets.only(top: 59, bottom: 34),
      );
      expect(iphone.clearance, 54.0);
      expect(iphone.floating, 44.0);

      // 4. Hardware navigation / 0 bottom inset fallback
      final zeroInset = await measure(
        size: const Size(400, 800),
        viewPadding: const EdgeInsets.only(top: 24),
      );
      expect(zeroInset.clearance, 20.0);
      expect(zeroInset.floating, 16.0);
      expect(zeroInset.scrollable, 24.0);

      // 5. Software keyboard open on Android 3-button nav: does not double-add 48dp
      final keyboardOpen = await measure(
        size: const Size(400, 800),
        viewPadding: const EdgeInsets.only(top: 24, bottom: 48),
        viewInsets: const EdgeInsets.only(bottom: 280),
      );
      expect(keyboardOpen.clearance, 300.0);

      // 6. Compact phone screen clamps sheet height inside visible area
      final compact = await measure(
        size: const Size(340, 520),
        viewPadding: const EdgeInsets.only(top: 28, bottom: 48),
      );
      expect(compact.maxH, lessThanOrEqualTo(520 - 28 - 12));
    });
  });

  group('Android 48dp navbar widget verification', () {
    testWidgets(
      'AppBottomSheetContainer places last detail row above 48dp Android navbar without shadows',
      (tester) async {
        const screenSize = Size(400, 800);
        const navBottom = 48.0;

        await tester.pumpWidget(
          _harness(
            size: screenSize,
            viewPadding: const EdgeInsets.only(top: 24, bottom: navBottom),
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showAppModalBottomSheet<void>(
                        context: context,
                        builder: (_) => AppBottomSheetContainer(
                          topRadius: 28,
                          extraBottomPadding: 22,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              ListTile(title: Text('Admin User')),
                              ListTile(title: Text('185.106.30.210')),
                            ],
                          ),
                        ),
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final ipRect = tester.getRect(find.text('185.106.30.210'));
        expect(
          ipRect.bottom,
          lessThanOrEqualTo(screenSize.height - navBottom - 16),
          reason: 'IP text inside modal sheet must clear Android 48dp navbar',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AppBottomSheetContainer handles compact viewport without overflow',
      (tester) async {
        await tester.pumpWidget(
          _harness(
            size: const Size(320, 420),
            viewPadding: const EdgeInsets.only(top: 24, bottom: 48),
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showAppModalBottomSheet<void>(
                        context: context,
                        builder: (_) => AppBottomSheetContainer(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(
                              12,
                              (i) => ListTile(title: Text('Detail Row $i')),
                            ),
                          ),
                        ),
                      );
                    },
                    child: const Text('open-tall'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open-tall'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'EmergencySosModal renders all emergency cards above Android 48dp navbar without BoxShadow',
      (tester) async {
        const screenSize = Size(400, 800);
        const navBottom = 48.0;

        await tester.pumpWidget(
          _harness(
            size: screenSize,
            viewPadding: const EdgeInsets.only(top: 24, bottom: navBottom),
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => EmergencySosModal.show(context),
                    child: const Text('sos'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('sos'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        final bloodBankFinder = find.text('بانکی خوێنی ناوەندی بەپەلە');
        expect(bloodBankFinder, findsOneWidget);
        final cardRect = tester.getRect(bloodBankFinder);
        expect(
          cardRect.bottom,
          lessThanOrEqualTo(screenSize.height - navBottom - 10),
          reason: 'Last SOS contact must sit clearly above 48dp Android navbar',
        );

        for (final c in tester.widgetList<Container>(find.byType(Container))) {
          final deco = c.decoration;
          if (deco is BoxDecoration) {
            expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
          }
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AdminDashboardShell floating bottom navbar sits above Android 48dp navbar without shadow',
      (tester) async {
        const screenSize = Size(400, 800);
        const navBottom = 48.0;

        await tester.pumpWidget(
          _harness(
            size: screenSize,
            viewPadding: const EdgeInsets.only(top: 24, bottom: navBottom),
            child: const AdminDashboardShell(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // Find the floating navigation bar Container inside PositionedDirectional
        final navContainerFinder = find.byWidgetPredicate((w) {
          return w is Container &&
              w.constraints?.maxHeight == 68 &&
              w.decoration is BoxDecoration;
        });
        expect(navContainerFinder, findsOneWidget);

        final navRect = tester.getRect(navContainerFinder);
        expect(
          navRect.bottom,
          lessThanOrEqualTo(screenSize.height - navBottom - 8),
          reason: 'Admin floating bottom navbar must clear 48dp Android navbar',
        );

        final navContainer = tester.widget<Container>(navContainerFinder);
        final deco = navContainer.decoration! as BoxDecoration;
        expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Source-level regression guards', () {
    test('all feature modal sheets use showAppModalBottomSheet instead of raw showModalBottomSheet', () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);

      final rawCallers = <String>[];
      final rawCallRegex = RegExp(r'\bshowModalBottomSheet\s*(?:<[^>]+>)?\s*\(');

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final normalized = entity.path.replaceAll('\\', '/');
        if (normalized.endsWith('lib/core/widgets/app_bottom_sheet.dart')) {
          continue;
        }
        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final trimmed = lines[i].trimLeft();
          if (trimmed.startsWith('//') || trimmed.startsWith('///')) continue;
          if (rawCallRegex.hasMatch(lines[i])) {
            rawCallers.add('$normalized:${i + 1}');
          }
        }
      }

      expect(
        rawCallers,
        isEmpty,
        reason: 'Raw showModalBottomSheet calls must migrate to showAppModalBottomSheet',
      );
    });
  });
}
