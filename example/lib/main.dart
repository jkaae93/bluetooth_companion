import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:bluetooth_companion/bluetooth_companion.dart';

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});
  @override
  Widget build(BuildContext context) => const MaterialApp(home: Example());
}

class Example extends StatefulWidget {
  const Example({super.key});
  @override
  State<Example> createState() => _ExampleState();
}

class _ExampleState extends State<Example> {
  final ble = BluetoothCompanion();
  final devices = <String, BleDevice>{};
  final value = TextEditingController();
  final nameFilter = TextEditingController();
  final serviceFilter = TextEditingController();
  final deviceIdInput = TextEditingController();
  final connectionTimeout = TextEditingController(text: '30000');
  final records = <Map<String, dynamic>>[];
  Duration? get connectTimeout {
    final ms = int.tryParse(connectionTimeout.text);
    if (ms == null || ms < 1) return null;
    // Duration stores signed 64-bit microseconds.
    if (ms > 0x7fffffffffffffff ~/ Duration.microsecondsPerMillisecond) {
      return null;
    }
    return Duration(milliseconds: ms);
  }

  bool recordingNotifications = true;
  bool recordingAdvertisements = false;
  StreamSubscription<Map<String, dynamic>>? subscription;
  List<BleCharacteristic> characteristics = [];
  List<CompanionAssociation> associations = [];
  String? selected;
  String status = 'Ready';
  @override
  void initState() {
    super.initState();
    subscription = ble.events.listen((e) {
      if (!mounted) return;
      setState(() {
        if (e['type'] == 'scan') {
          final d = BleDevice.fromMap(e);
          devices[d.id] = d;
        }
        switch (e['type']) {
          case 'adapter':
            status = 'Bluetooth: ${e['state']}';
          case 'presence':
            status = 'Presence ${e['address']}: ${e['appeared']}';
          case 'value':
            status = 'Value: ${e['value']}';
          case 'error':
            status = 'Error ${e['code']}: ${e['message']}';
          default:
            status = e.toString();
        }
      });
    });
  }

  Future<void> run(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => status = e.toString());
    }
  }

  Future<void> _configureRecording() => ble.configureRecording(
    notifications: recordingNotifications,
    advertisements: recordingAdvertisements,
  );

  @override
  void dispose() {
    subscription?.cancel();
    value.dispose();
    nameFilter.dispose();
    serviceFilter.dispose();
    deviceIdInput.dispose();
    connectionTimeout.dispose();
    ble.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bluetooth Companion')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(status, key: const Key('status')),
        TextField(
          key: const Key('name-filter'),
          controller: nameFilter,
          decoration: const InputDecoration(
            labelText: 'Advertised name (optional)',
          ),
        ),
        TextField(
          key: const Key('service-filter'),
          controller: serviceFilter,
          decoration: const InputDecoration(
            labelText: 'Service UUID (optional)',
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            ElevatedButton(
              onPressed: () => run(() async {
                final granted = await ble.requestPermissions();
                setState(() => status = 'Permission: $granted');
              }),
              child: const Text('Permissions'),
            ),
            ElevatedButton(
              onPressed: () => run(
                () => ble.startScan(
                  timeout: const Duration(seconds: 15),
                  localName: nameFilter.text.isEmpty ? null : nameFilter.text,
                  serviceUuid: serviceFilter.text.isEmpty
                      ? null
                      : serviceFilter.text,
                ),
              ),
              child: const Text('Scan'),
            ),
            ElevatedButton(
              onPressed: () => run(ble.stopScan),
              child: const Text('Stop'),
            ),
            ElevatedButton(
              key: const Key('associate'),
              onPressed: () => run(() async {
                final a = await ble.associate();
                if (a != null) {
                  associations = await ble.associations();
                  setState(() => status = 'Associated: ${a.address}');
                }
              }),
              child: const Text('Associate (Android)'),
            ),
            ElevatedButton(
              onPressed: () => run(() async {
                associations = await ble.associations();
                setState(() {});
              }),
              child: const Text('Associations'),
            ),
          ],
        ),
        SwitchListTile(
          title: const Text('Record notification values'),
          value: recordingNotifications,
          onChanged: (enabled) => run(() async {
            recordingNotifications = enabled;
            await _configureRecording();
            setState(() {});
          }),
        ),
        SwitchListTile(
          title: const Text('Record advertisements'),
          value: recordingAdvertisements,
          onChanged: (enabled) => run(() async {
            recordingAdvertisements = enabled;
            await _configureRecording();
            setState(() {});
          }),
        ),
        Wrap(
          spacing: 8,
          children: [
            ElevatedButton(
              onPressed: () => run(() async {
                records
                  ..clear()
                  ..addAll(await ble.queryRecords(limit: 100));
                setState(() {});
              }),
              child: const Text('Load event records'),
            ),
            ElevatedButton(
              onPressed: () => run(() async {
                await ble.clearRecords();
                records.clear();
                setState(() {});
              }),
              child: const Text('Clear event records'),
            ),
          ],
        ),
        for (final record in records)
          ListTile(
            title: Text('${record['kind']} · ${record['deviceId']}'),
            subtitle: Text(
              'ID ${record['id']} · ${record['value'] ?? record['rssi'] ?? ''}',
            ),
          ),
        if (Platform.isIOS) ...[
          TextField(
            key: const Key('saved-device-id'),
            controller: deviceIdInput,
            decoration: const InputDecoration(labelText: 'iOS peripheral UUID'),
          ),
          Wrap(
            spacing: 8,
            children: [
              ElevatedButton(
                onPressed: () => run(() => ble.saveDevice(deviceIdInput.text)),
                child: const Text('Save device UUID'),
              ),
              ElevatedButton(
                onPressed: () => run(() async {
                  final saved = await ble.savedDevices();
                  setState(() => status = 'Saved UUIDs: ${saved.join(', ')}');
                }),
                child: const Text('List saved UUIDs'),
              ),
              ElevatedButton(
                onPressed: () =>
                    run(() => ble.forgetDevice(deviceIdInput.text)),
                child: const Text('Forget UUID'),
              ),
            ],
          ),
        ],
        for (final a in associations)
          ListTile(
            title: Text(a.address ?? '${a.id}'),
            subtitle: Text(a.name ?? ''),
            trailing: Wrap(
              children: [
                IconButton(
                  onPressed: () => run(() => ble.observe(a)),
                  icon: const Icon(Icons.visibility),
                ),
                IconButton(
                  onPressed: () => run(() async {
                    await ble.disassociate(a);
                    associations = await ble.associations();
                    setState(() => status = 'Removed: ${a.address ?? a.id}');
                  }),
                  icon: const Icon(Icons.delete),
                ),
              ],
            ),
          ),
        TextField(
          key: const Key('connection-timeout'),
          controller: connectionTimeout,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Connection timeout (ms)',
            errorText: connectTimeout == null
                ? 'Enter a valid timeout of at least 1 ms'
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        for (final d in devices.values)
          ListTile(
            enabled: connectTimeout != null,
            title: Text(d.name ?? 'Unknown'),
            subtitle: Text('${d.id}  RSSI: ${d.rssi}'),
            onTap: () => run(() async {
              final timeout = connectTimeout;
              if (timeout == null) return;
              FocusScope.of(context).unfocus();
              await ble.connect(d.id, timeout: timeout);
              selected = d.id;
              if (Platform.isIOS) await ble.saveDevice(d.id);
              characteristics = await ble.discoverServices(d.id);
              setState(() {});
            }),
            trailing: IconButton(
              onPressed: () => run(() => ble.disconnect(d.id)),
              icon: const Icon(Icons.link_off),
            ),
          ),
        if (selected != null) ...[
          Text('Connected: $selected'),
          TextField(
            controller: value,
            decoration: const InputDecoration(labelText: 'Write text'),
          ),
          for (final c in characteristics)
            ListTile(
              title: Text(c.uuid),
              subtitle: Text('${c.service}\n${c.properties.join(', ')}'),
              trailing: Wrap(
                children: [
                  IconButton(
                    onPressed: () => run(() async {
                      final v = await ble.read(selected!, c.service, c.uuid);
                      setState(() => status = v.toString());
                    }),
                    icon: const Icon(Icons.download),
                  ),
                  IconButton(
                    onPressed: () => run(
                      () => ble.write(
                        selected!,
                        c.service,
                        c.uuid,
                        Uint8List.fromList(utf8.encode(value.text)),
                      ),
                    ),
                    icon: const Icon(Icons.upload),
                  ),
                  IconButton(
                    onPressed: () => run(
                      () => ble.setNotify(selected!, c.service, c.uuid, true),
                    ),
                    icon: const Icon(Icons.notifications),
                  ),
                ],
              ),
            ),
        ],
      ],
    ),
  );
}
