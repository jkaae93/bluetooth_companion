# Bluetooth Companion

[English](README.md) | [한국어](https://github.com/jkaae93/bluetooth_companion/blob/main/README.ko.md)

Android 네이티브 Bluetooth API와 iOS Core Bluetooth API로 BLE(Bluetooth Low Energy) Central 기능을 제공하는 Flutter 플러그인입니다. Android에서는 CompanionDeviceManager(CDM)를 통한 기기 연결 등록과 기기 감지도 지원합니다.

**개발 상태:** 초기 개발 단계입니다. 플랫폼 구현은 아직 실제 기기에서 검증되지 않았으며, 안정 버전 출시 전까지 API가 변경될 수 있습니다.

## 요구 사항

| 구성 요소 | 최소 요구 사항 |
| --- | --- |
| Flutter / Dart | Flutter 3.41.6 / Dart 3.11.4 |
| Android BLE | Android 7(API 24) |
| Android CDM 연결 등록 | Android 8(API 26), Companion Device Setup 기능 지원 |
| Android CDM 기기 감지 | Android 12(API 31) |
| iOS BLE | iOS 13 |

Android와 iOS를 지원합니다. BLE 기능은 각 플랫폼의 네이티브 API를 직접 사용하므로 다른 Flutter Bluetooth 패키지가 필요하지 않습니다.

## 설치 및 플랫폼 설정

앱의 `pubspec.yaml`에 플러그인을 추가하세요.

```yaml
dependencies:
  bluetooth_companion: ^0.0.1
```

Android 플러그인의 매니페스트에는 Bluetooth 스캔·연결, 구버전 Android용 위치, Companion 기기 감지 및 부팅 관련 권한이 선언되어 있습니다. 스캔하거나 연결하기 전에 `requestPermissions()`를 호출하세요. Android 11 이하에서 일반 BLE 스캔을 사용하려면 위치 서비스가 켜져 있어야 합니다. `BLUETOOTH_SCAN`에는 `neverForLocation`이 설정되어 있으므로 위치를 추론하는 앱은 호스트 앱의 매니페스트를 용도에 맞게 설정해야 합니다. CDM 연결 등록과 BLE 스캔에 필요한 권한은 서로 다릅니다.

iOS에서는 앱의 `Info.plist`에 Bluetooth 사용 목적을 설명하는 `NSBluetoothAlwaysUsageDescription`을 추가하세요. `requestPermissions()`는 Central Manager의 현재 전원이 켜져 있는지 반환하며, 명시적으로 권한을 요청하거나 권한 상태와 전원 상태를 구분하지 않습니다. 권한 팝업과 표시 시점은 Core Bluetooth가 관리합니다.

## BLE 빠른 시작

```dart
import 'dart:async';
import 'package:bluetooth_companion/bluetooth_companion.dart';

final bluetooth = BluetoothCompanion();
late StreamSubscription<Map<String, dynamic>> subscription;

Future<void> scan() async {
  subscription = bluetooth.events.listen((event) {
    if (event['type'] == 'scan') {
      final device = BleDevice.fromMap(event);
      print('${device.name}: ${device.id} (${device.rssi})');
    }
  });
  if (await bluetooth.requestPermissions()) {
    await bluetooth.startScan(timeout: const Duration(seconds: 10));
  }
}

Future<void> connectAndRead(String deviceId) async {
  await bluetooth.stopScan();
  await bluetooth.connect(deviceId, timeout: const Duration(seconds: 10));
  final characteristics = await bluetooth.discoverServices(deviceId);
  final readable = characteristics.firstWhere(
    (characteristic) => characteristic.properties.contains('read'),
  );
  final value = await bluetooth.read(deviceId, readable.service, readable.uuid);
  print(value);
  // 필요에 따라 bluetooth.write(...) 또는 bluetooth.setNotify(..., true)를 사용합니다.
}

Future<void> cleanup() async {
  await bluetooth.dispose();
  await subscription.cancel();
}
```

기기 ID는 Android에서는 MAC 주소, iOS에서는 Core Bluetooth UUID이며 플랫폼 간에 공유할 수 없습니다. 특성 작업 전에 서비스 탐색을 완료해야 합니다. 호출하는 쪽에서 기기별 GATT 작업을 순차 실행해야 하며, 작업이 겹치면 `BUSY` 오류가 반환됩니다. `connect`의 `timeout`은 기본 30초이며 1ms 이상으로 설정할 수 있습니다. 제한 시간이 지나면 연결 시도를 취소하고 코드가 `TIMEOUT`인 `PlatformException`을 반환합니다. 다른 GATT 작업의 제한 시간은 30초로 유지됩니다. Android에서 GATT 시간 초과가 발생하면 다시 연결하세요.

### 이벤트

`events`는 Map을 전달하는 브로드캐스트 스트림입니다. 작업을 시작하기 전에 구독하세요. 이전 이벤트는 재전송되지 않습니다.

| `type` | 필드 | 플랫폼 |
| --- | --- | --- |
| `adapter` | `state`: `on`, `off`, `unknown`, iOS에서는 `unauthorized` / `unsupported`도 가능 | Android, iOS |
| `scan` | `id`, null일 수 있는 `name`, `rssi` | Android, iOS |
| `connection` | `id`, `state`: `connected` 또는 `disconnected` | Android, iOS |
| `value` | `id`, `service`, `characteristic`, `value`(`Uint8List`) | Android, iOS |
| `presence` | `address`, `appeared` | Android API 31 이상 |
| `error` | `code`, `message`; 비동기 스캔 실패 | Android |

## Android Companion 기기

CDM은 앱과 기기의 연결 관계를 등록하며, GATT 연결을 생성하지는 않습니다. 등록 과정에서는 사용자가 시스템 대화상자에서 기기를 선택해야 합니다. `associate`에는 기기 이름 정규식이나 Bluetooth 주소를 선택적으로 전달할 수 있으며, 사용자가 취소하면 `null`이 반환됩니다.

```dart
Future<void> associate(BluetoothCompanion bluetooth) async {
  if (!await bluetooth.isCompanionSupported()) return;
  final association = await bluetooth.associate(namePattern: '.*My Device.*');
  if (association == null) return;
  final all = await bluetooth.associations();
  print('Associated devices: ${all.length}');
  // Android 12 이상이며, 등록 정보에 주소가 있어야 합니다.
  await bluetooth.observe(association);
  // 감지 중지: await bluetooth.observe(association, enabled: false);
  // 등록 해제: await bluetooth.disassociate(association);
}
```

기기 감지 이벤트는 Flutter 엔진과 스트림 리스너가 활성 상태일 때만 Dart로 전달됩니다. 부팅이나 패키지 업데이트 후 감지 복원을 시도하지만 성공이 보장되지는 않습니다. CDM, 기기 감지 및 백그라운드 실행은 운영체제의 지원 기능과 권한 상태에 영향을 받습니다. 백그라운드 실행 시작과 자동 재연결은 제공하지 않습니다.

## iOS 기기 저장

`saveDevice(id)`, `savedDevices()`, `forgetDevice(id)`는 iOS 기기 UUID 문자열을 `UserDefaults`에 저장하고 조회하거나 삭제합니다. 저장한 UUID로 연결할 때는 Core Bluetooth에 해당 Peripheral 조회를 요청하며, 조회에 실패할 수 있습니다. 이 기능은 로컬 저장 기능으로, Android와 같은 시스템 연결 등록이나 기기 감지는 제공하지 않습니다. 상태 복원과 AccessorySetupKit은 구현되어 있지 않습니다.

## 오류 처리

네이티브 작업 실패는 `PlatformException`으로 전달됩니다. 오류 코드에는 `UNSUPPORTED`, `PERMISSION_DENIED`, `BLUETOOTH_ERROR`, `BUSY`, `TIMEOUT`, `GATT_ERROR`, `DISCONNECTED`, `NOT_FOUND`, `NOT_CONNECTED`, `CONNECT_FAILED`, `INVALID_ARGUMENT`, `ASSOCIATION_FAILED`, `NO_ACTIVITY`, `DETACHED`, `DISPOSED` 등이 있습니다. 코드와 메시지는 플랫폼 및 작업에 따라 달라집니다. Android의 비동기 스캔 실패는 `error` 이벤트로 전달됩니다. 오류 코드와 실행한 작업을 함께 확인하세요. 이 목록이 모든 오류를 포함하거나 안정적인 오류 계약을 보장하는 것은 아닙니다.

## 개발

```sh
flutter pub get
flutter analyze
flutter test
cd example
flutter run
```

예제 앱에는 스캔, 연결, GATT 제어 및 Android CDM 제어 기능이 포함되어 있습니다. GitHub Actions에서는 정적 분석, Dart 테스트, Android 디버그 빌드 및 iOS 시뮬레이터 빌드를 실행하도록 설정되어 있습니다. 이 검사는 실제 기기의 무선 통신 동작을 검증하지 않습니다. 출시 전에 [실제 기기 테스트 계획](https://github.com/jkaae93/bluetooth_companion/blob/main/docs/physical-device-test-plan.md)을 따라 검증하세요.

기존 호스트 앱을 이 패키지로 교체할 때는 [호스트 앱 통합 동등성 계획](https://github.com/jkaae93/bluetooth_companion/blob/main/docs/host-app-integration-parity-plan.md)을 참고하세요. 범용 BLE/CDM 계약과 앱 소유 재연결·프로토콜 파싱·제품 정책을 분리해 검증합니다.

### 광고 이름과 서비스로 스캔 필터링

```dart
await bluetooth.startScan(
  localName: 'Sensor',
  serviceUuid: '0000180d-0000-1000-8000-00805f9b34fb',
  timeout: const Duration(seconds: 10),
);
```

두 필터는 모두 선택 사항이며, 함께 지정하면 두 조건을 모두 만족해야 합니다. 이름은 캐시된 기기 이름이 아닌 광고 데이터의 로컬 이름과 대소문자를 구분하여 정확히 일치해야 합니다. 서비스 UUID는 전체 128비트 UUID 형식이어야 하며 광고 데이터에 포함되어 있어야 합니다. 광고에 로컬 이름이 없으면 이름 필터와 일치하지 않습니다. iOS에서는 백그라운드 광고의 로컬 이름이 생략될 수 있으므로 서비스가 일치해도 이름 필터로 인해 제외될 수 있습니다. iOS 백그라운드 스캔에는 서비스 UUID가 필요하며 시스템 제한이 적용됩니다. 이 스캔 API는 프로세스 내 콜백을 사용하며, Android PendingIntent 스캔, 지속적인 백그라운드 수집, 움직임 기반 정책 또는 SQLite 저장을 구현하지 않습니다.

### 콜백 이벤트 기록(실험적 기능)

네이티브 플러그인이 활성 상태일 때 `configureRecording(notifications: true, advertisements: false)`를 호출하면 알림 콜백을 저장합니다. `advertisements`를 활성화하면 필터와 일치하는 스캔 결과도 저장합니다. `queryRecords(afterId: 0, limit: 100)`으로 조회하고 마지막 ID를 다음 페이지의 기준으로 사용하세요. `clearRecords()`는 모든 기록을 삭제합니다. 값은 원시 바이트이며, `receivedAt`은 Unix 시간 기준 밀리초입니다. Android는 스캔 레코드 바이트를 저장합니다. iOS는 원시 패킷 대신 파싱된 광고 정보를 제공하므로 광고 기록의 값은 null입니다. 움직임 상태는 현재 `unknown`입니다. 기록 설정은 메모리에만 유지되므로 플러그인이 다시 생성되면 활성화해야 합니다. 백그라운드 수집 기능이 아니므로 Flutter 엔진 종료, 연결 해제 및 운영체제 제한으로 기록이 누락될 수 있습니다.

## 라이선스

BSD 3-Clause. 자세한 내용은 [LICENSE](LICENSE)를 참고하세요.
