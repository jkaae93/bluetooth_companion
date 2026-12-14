import 'dart:async';

import 'package:bluetooth_companion/bluetooth_companion.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methods = MethodChannel('bluetooth_companion/methods');
  const eventChannel = EventChannel('bluetooth_companion/events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late StreamController<Object?> emittedEvents;

  setUp(() {
    calls.clear();
    emittedEvents = StreamController<Object?>.broadcast();
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'adapterState':
          return 'on';
        case 'requestPermissions':
        case 'isCompanionSupported':
          return true;
        case 'read':
          return Uint8List.fromList([0x01, 0x02]);
        case 'discoverServices':
          return [
            {
              'service': 'service-uuid',
              'uuid': 'characteristic-uuid',
              'properties': ['read', 'notify'],
            },
          ];
        case 'associations':
          return [
            {'id': 7, 'address': 'aa:bb:cc', 'name': 'Sensor'},
          ];
        case 'savedDevices':
          return ['A0000000-0000-0000-0000-000000000000'];
        case 'queryRecords':
          return [
            {
              'id': 3,
              'kind': 'notification',
              'deviceId': 'device-1',
              'value': Uint8List.fromList([0x01, 0x02]),
            },
          ];
        case 'clearRecords':
          return 1;
        default:
          return null;
      }
    });
    messenger.setMockStreamHandler(
      eventChannel,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          emittedEvents.stream.listen(sink.success);
        },
      ),
    );
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockStreamHandler(eventChannel, null);
    await emittedEvents.close();
  });

  test('connection timeout is sent in milliseconds for one attempt', () async {
    final bluetooth = BluetoothCompanion();
    await bluetooth.connect(
      'device-1',
      timeout: const Duration(milliseconds: 1250),
    );
    expect(calls.single.method, 'connect');
    expect(calls.single.arguments, {'deviceId': 'device-1', 'timeoutMs': 1250});

    await bluetooth.connect('device-2');
    expect(calls.last.arguments, {'deviceId': 'device-2'});
  });

  test('rejects connection timeouts below one millisecond', () async {
    final bluetooth = BluetoothCompanion();
    for (final timeout in const [
      Duration(milliseconds: -1),
      Duration.zero,
      Duration(microseconds: 999),
    ]) {
      await expectLater(
        bluetooth.connect('device-1', timeout: timeout),
        throwsArgumentError,
      );
    }
    expect(calls, isEmpty);
  });

  test(
    'maps discovered BLE models and forwards scan and GATT arguments',
    () async {
      final bluetooth = BluetoothCompanion();

      expect(await bluetooth.adapterState(), 'on');
      expect(await bluetooth.requestPermissions(), isTrue);
      await bluetooth.startScan(
        timeout: const Duration(seconds: 4),
        localName: 'Sensor',
        serviceUuid: '0000180d-0000-1000-8000-00805f9b34fb',
      );
      expect(calls.last.method, 'startScan');
      expect(calls.last.arguments, {
        'timeoutMs': 4000,
        'localName': 'Sensor',
        'serviceUuid': '0000180d-0000-1000-8000-00805f9b34fb',
      });

      await bluetooth.stopScan();
      await bluetooth.connect('device-1');
      expect(calls[calls.length - 2].method, 'stopScan');
      expect(calls.last.arguments, {'deviceId': 'device-1'});

      final characteristics = await bluetooth.discoverServices('device-1');
      expect(characteristics.single.service, 'service-uuid');
      expect(characteristics.single.properties, ['read', 'notify']);

      expect(
        await bluetooth.read('device-1', 'service-uuid', 'characteristic-uuid'),
        [1, 2],
      );
      await bluetooth.write(
        'device-1',
        'service-uuid',
        'characteristic-uuid',
        Uint8List.fromList([0xA, 0xB]),
        withoutResponse: true,
      );
      expect(calls.last.arguments, {
        'deviceId': 'device-1',
        'service': 'service-uuid',
        'characteristic': 'characteristic-uuid',
        'value': Uint8List.fromList([0xA, 0xB]),
        'withoutResponse': true,
      });
      await bluetooth.setNotify(
        'device-1',
        'service-uuid',
        'characteristic-uuid',
        true,
      );
      expect(calls.last.arguments['enabled'], isTrue);
      await bluetooth.disconnect('device-1');
      await bluetooth.dispose();
      expect(
        calls.map((c) => c.method),
        containsAll(['disconnect', 'dispose']),
      );
    },
  );

  test(
    'validates scan filters and record pagination before platform calls',
    () async {
      final bluetooth = BluetoothCompanion();

      await expectLater(
        bluetooth.startScan(localName: ''),
        throwsArgumentError,
      );
      await expectLater(
        bluetooth.startScan(serviceUuid: '180d'),
        throwsArgumentError,
      );
      await expectLater(
        bluetooth.queryRecords(afterId: -1),
        throwsArgumentError,
      );
      await expectLater(bluetooth.queryRecords(limit: 0), throwsArgumentError);
      await expectLater(
        bluetooth.queryRecords(limit: 1001),
        throwsArgumentError,
      );
      expect(calls, isEmpty);
    },
  );

  test('records events and returns paginated data', () async {
    final bluetooth = BluetoothCompanion();
    await bluetooth.configureRecording(
      notifications: true,
      advertisements: true,
    );
    expect(calls.last.arguments, {
      'notifications': true,
      'advertisements': true,
    });

    final records = await bluetooth.queryRecords(afterId: 2, limit: 10);
    expect(calls.last.arguments, {'afterId': 2, 'limit': 10});
    expect(records.single['kind'], 'notification');
    expect(records.single['value'], [1, 2]);
    expect(await bluetooth.clearRecords(), 1);

    final received = <Map<String, dynamic>>[];
    final subscription = bluetooth.events.listen(received.add);
    emittedEvents.add({
      'type': 'scan',
      'id': 'device-1',
      'name': 'Sensor',
      'rssi': -45,
    });
    await Future<void>.delayed(Duration.zero);
    expect(received.single, {
      'type': 'scan',
      'id': 'device-1',
      'name': 'Sensor',
      'rssi': -45,
    });
    await subscription.cancel();
  });

  test(
    'preserves the generic scan-to-notification transport contract',
    () async {
      final bluetooth = BluetoothCompanion();
      final scanResult = Completer<Map<String, dynamic>>();
      final notification = Completer<Map<String, dynamic>>();
      final subscription = bluetooth.events.listen((event) {
        if (event['type'] == 'scan') scanResult.complete(event);
        if (event['type'] == 'value') notification.complete(event);
      });

      await bluetooth.startScan(
        localName: 'Sensor',
        timeout: const Duration(seconds: 10),
      );
      emittedEvents.add({
        'type': 'scan',
        'id': 'peripheral-id',
        'name': 'Sensor',
        'rssi': -48,
      });
      final found = await scanResult.future;
      expect(found['name'], 'Sensor');

      await bluetooth.stopScan();
      await bluetooth.connect(found['id'] as String);
      final characteristics = await bluetooth.discoverServices(
        found['id'] as String,
      );
      final receive = characteristics.single;
      await bluetooth.setNotify(
        found['id'] as String,
        receive.service,
        receive.uuid,
        true,
      );
      final payload = Uint8List.fromList([0xA1, 0x02, 0x7F]);
      emittedEvents.add({
        'type': 'value',
        'id': found['id'],
        'service': receive.service,
        'characteristic': receive.uuid,
        'value': payload,
      });

      final received = await notification.future;
      expect(received['id'], found['id']);
      expect(received['service'], receive.service);
      expect(received['characteristic'], receive.uuid);
      expect(received['value'], payload);
      expect(calls.map((call) => call.method).toList(), [
        'startScan',
        'stopScan',
        'connect',
        'discoverServices',
        'setNotify',
      ]);
      await subscription.cancel();
    },
  );

  test('supports the existing-association direct-connect path', () async {
    final bluetooth = BluetoothCompanion();
    final association = (await bluetooth.associations()).single;

    // The host app can reuse an approved Android CDM address without scanning.
    await bluetooth.connect(association.address!);

    expect(calls.map((call) => call.method), ['associations', 'connect']);
    expect(calls.last.arguments, {'deviceId': 'AA:BB:CC'});
  });

  test('maps CDM associations and iOS saved device identifiers', () async {
    final bluetooth = BluetoothCompanion();
    expect(await bluetooth.isCompanionSupported(), isTrue);
    final association = (await bluetooth.associations()).single;
    expect(association.id, 7);
    expect(association.address, 'AA:BB:CC');
    expect(association.name, 'Sensor');

    await bluetooth.observe(association, enabled: false);
    expect(calls.last.method, 'observe');
    expect(calls.last.arguments, {
      'id': 7,
      'address': 'AA:BB:CC',
      'enabled': false,
    });
    await bluetooth.disassociate(association);
    expect(calls.last.method, 'disassociate');

    await bluetooth.saveDevice('A0000000-0000-0000-0000-000000000000');
    expect(await bluetooth.savedDevices(), [
      'A0000000-0000-0000-0000-000000000000',
    ]);
    await bluetooth.forgetDevice('A0000000-0000-0000-0000-000000000000');
    expect(calls.last.arguments, {
      'deviceId': 'A0000000-0000-0000-0000-000000000000',
    });
  });

  test('returns null when association is cancelled', () async {
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      if (call.method == 'associate') return null;
      return null;
    });
    expect(
      await BluetoothCompanion().associate(namePattern: 'Sensor.*'),
      isNull,
    );
    expect(calls.single.arguments, {
      'namePattern': 'Sensor.*',
      'address': null,
    });
  });

  test('propagates native platform errors', () async {
    messenger.setMockMethodCallHandler(methods, (_) async {
      throw PlatformException(code: 'PERMISSION_DENIED');
    });
    await expectLater(
      BluetoothCompanion().connect('device-1'),
      throwsA(
        isA<PlatformException>().having(
          (e) => e.code,
          'code',
          'PERMISSION_DENIED',
        ),
      ),
    );
  });
}
