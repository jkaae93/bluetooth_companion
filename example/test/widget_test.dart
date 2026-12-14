import 'package:bluetooth_companion_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const methods = MethodChannel('bluetooth_companion/methods');
  const events = EventChannel('bluetooth_companion/events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  Future<void> emitScan() async {
    await messenger.handlePlatformMessage(
      events.name,
      events.codec.encodeSuccessEnvelope({
        'type': 'scan',
        'id': 'device-1',
        'name': 'Sensor',
        'rssi': -50,
      }),
      null,
    );
  }

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'adapterState':
          return 'on';
        case 'requestPermissions':
          return true;
        case 'associations':
        case 'queryRecords':
        case 'discoverServices':
          return <Object?>[];
        default:
          return null;
      }
    });
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, sink) {}),
    );
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockStreamHandler(events, null);
  });

  testWidgets('shows scan and native operation controls', (tester) async {
    await tester.pumpWidget(const ExampleApp());
    await tester.pump();

    expect(find.text('Bluetooth Companion'), findsOneWidget);
    expect(find.byKey(const Key('name-filter')), findsOneWidget);
    expect(find.byKey(const Key('service-filter')), findsOneWidget);
    expect(find.byKey(const Key('associate')), findsOneWidget);
    expect(find.text('Record notification values'), findsOneWidget);
    expect(find.text('Load event records'), findsOneWidget);

    await tester.tap(find.text('Permissions'));
    await tester.pumpAndSettle();
    expect(calls.any((call) => call.method == 'requestPermissions'), isTrue);
    expect(find.text('Permission: true'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('name-filter')), 'Sensor');
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    final scan = calls.lastWhere((call) => call.method == 'startScan');
    expect(scan.arguments['localName'], 'Sensor');

    await emitScan();
    await tester.pump();
    expect(find.text('Sensor'), findsWidgets);
  });

  testWidgets(
    'validates and applies the timeout when tapping a scanned device',
    (tester) async {
      await tester.pumpWidget(const ExampleApp());
      await tester.pump();
      await emitScan();
      await tester.pumpAndSettle();

      final field = find.byKey(const Key('connection-timeout'));
      final device = find.text('Sensor');
      expect(tester.widget<TextField>(field).controller!.text, '30000');
      for (final input in ['', '0']) {
        await tester.enterText(field, input);
        await tester.pumpAndSettle();
        expect(find.textContaining('at least 1 ms'), findsOneWidget);
        await tester.ensureVisible(device);
        await tester.tap(device);
        await tester.pumpAndSettle();
        expect(calls.where((call) => call.method == 'connect'), isEmpty);
      }

      await tester.enterText(field, '1250');
      await tester.pumpAndSettle();
      await tester.ensureVisible(device);
      await tester.tap(device);
      await tester.pumpAndSettle();
      expect(calls.singleWhere((call) => call.method == 'connect').arguments, {
        'deviceId': 'device-1',
        'timeoutMs': 1250,
      });
    },
  );

  testWidgets('updates status when an association is removed', (tester) async {
    var associated = false;
    messenger.setMockMethodCallHandler(methods, (call) async {
      switch (call.method) {
        case 'associate':
          associated = true;
          return {'address': 'AA:BB:CC:DD:EE:FF'};
        case 'associations':
          return associated
              ? [
                  {'address': 'AA:BB:CC:DD:EE:FF'},
                ]
              : [];
        case 'disassociate':
          associated = false;
          return null;
        default:
          return null;
      }
    });

    await tester.pumpWidget(const ExampleApp());
    await tester.tap(find.byKey(const Key('associate')));
    await tester.pumpAndSettle();
    expect(find.text('Associated: AA:BB:CC:DD:EE:FF'), findsOneWidget);

    await tester.ensureVisible(find.byIcon(Icons.delete));
    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();
    expect(find.text('Removed: AA:BB:CC:DD:EE:FF'), findsOneWidget);
    expect(find.text('Associated: AA:BB:CC:DD:EE:FF'), findsNothing);
    expect(find.byIcon(Icons.delete), findsNothing);
  });
}
