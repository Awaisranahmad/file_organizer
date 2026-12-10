// Widget tests for the real File Organizer home screen.
//
// The old test in this file was the Flutter counter template: it pumped
// FileOrganizerApp with no providers and expected a counter starting at
// '0'. The real app has no counter, and HomeScreen needs the
// RuleService / PythonService providers that main() supplies, so that
// test failed with a ProviderNotFoundException and then could not find
// the text '0'. These tests pump the app the same way main() does —
// providers included — with getApplicationDocumentsDirectory() pointed
// at a temp dir, so no real rules file is touched. Two test-environment
// quirks are handled here: the home screen needs a desktop-sized
// surface (it overflows the default 800x600 test window), and
// RuleService does real file I/O, which never completes inside the
// test's fake-async zone — so every service call goes through
// tester.runAsync().

import 'dart:io';

import 'package:file_organizer/main.dart';
import 'package:file_organizer/models/rule.dart';
import 'package:file_organizer/services/python_service.dart';
import 'package:file_organizer/services/rule_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  late Directory tempDir;
  late RuleService ruleService;
  late PythonService pythonService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('file_organizer_test');
    // Point path_provider at the temp dir (no real rules.json is read).
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'getApplicationDocumentsDirectory') {
          return tempDir.path;
        }
        return null;
      },
    );

    // Note: RuleService.init() is NOT called here. It does real file I/O,
    // which stalls inside the test's fake-async zone; pumpApp() runs it
    // via tester.runAsync() instead (see below).
    ruleService = RuleService();
    pythonService = PythonService();
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    // Desktop-sized window: the default 800x600 test surface is too
    // short for the home screen (folder card + rules + 200px log panel),
    // so the empty-rules state overflows there.
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // RuleService.init() reads rules.json from disk — real file I/O,
    // which never completes inside the test's fake-async zone, so run
    // it via runAsync() (real async) like any other disk access below.
    await tester.runAsync(ruleService.init);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<RuleService>.value(value: ruleService),
          ChangeNotifierProvider<PythonService>.value(value: pythonService),
        ],
        child: const FileOrganizerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Lets pending real file I/O (e.g. a RuleService save started by a
  /// tap handler) finish before the test ends and tearDown deletes the
  /// temp dir out from under it.
  Future<void> flushIo(WidgetTester tester) async {
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  }

  final testRule = Rule(
    id: 'test-rule-1',
    name: 'Images',
    extensions: ['.jpg', '.png'],
    maxSizeMB: 10.0,
    destinationPath: 'Photos',
  );

  testWidgets('Home screen renders with no rules', (tester) async {
    await pumpApp(tester);

    expect(find.text('File Organizer'), findsOneWidget);
    expect(find.text('Watched Folder'), findsOneWidget);
    expect(find.text('No folder selected'), findsOneWidget);
    expect(find.text('Start Watcher'), findsOneWidget);
    expect(find.text('Stop Watcher'), findsOneWidget);
    expect(find.text('Watcher is INACTIVE'), findsOneWidget);
    expect(find.text('Rules'), findsOneWidget);
    expect(find.text('0 rules'), findsOneWidget);
    expect(find.text('No rules yet.'), findsOneWidget);
    expect(find.text('Add your first rule'), findsOneWidget);
    expect(find.text('Activity Log'), findsOneWidget);

    // Regression: the old counter template is gone — no counter text.
    expect(find.text('0'), findsNothing);
    expect(find.byIcon(Icons.add), findsOneWidget); // the Add Rule button
  });

  testWidgets('Start Watcher with no folder asks for a folder first',
      (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Start Watcher'));
    await tester.pump();

    expect(find.text('Please select a folder first'), findsOneWidget);
    expect(find.text('Watcher is INACTIVE'), findsOneWidget);
  });

  testWidgets('Adding a rule shows its card and updates the count',
      (tester) async {
    await pumpApp(tester);

    await tester.runAsync(() => ruleService.addRule(testRule));
    await tester.pump();

    expect(find.text('1 rules'), findsOneWidget);
    expect(find.text('No rules yet.'), findsNothing);
    expect(find.text('Images'), findsOneWidget);
    expect(find.text('.jpg, .png'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
  });

  testWidgets('Disabling a rule from its card updates the service',
      (tester) async {
    await pumpApp(tester);
    await tester.runAsync(() => ruleService.addRule(testRule));
    await tester.pump();

    expect(ruleService.rules.first.enabled, isTrue);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    // The tap starts a RuleService save (real file I/O); let it land
    // before asserting and before tearDown removes the temp dir.
    await flushIo(tester);

    expect(ruleService.rules.first.enabled, isFalse);
  });

  testWidgets('Add Rule opens the rules editor', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Add Rule'));
    await tester.pumpAndSettle();

    expect(find.text('New Rule'), findsOneWidget);
    expect(find.text('Rule Name *'), findsOneWidget);
    expect(find.text('File Extensions *'), findsOneWidget);
    expect(find.text('Destination Folder *'), findsOneWidget);
  });
}
