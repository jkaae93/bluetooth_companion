# 실기기 Bluetooth 테스트 계획

## 목표

Android와 iOS에서 플러그인의 BLE central 흐름을 실제 주변기기로 확인하고, Android CDM 및 이벤트 기록 기능의 지원 범위와 실패 동작을 검증한다. 시뮬레이터 빌드나 채널 mock 통과는 실기기 합격을 대신하지 않는다.

## 테스트 장비 및 조건

- Android 휴대전화: 우선 Android 10 (API 29, 현재 확인된 LG G7 `LM-G710N`)에서 BLE 기본 기능을 실행한다. CDM은 Android 12 (API 31) 이상 기기가 추가로 필요하다. 가능하면 Android 13 이상과 Android 16 이상 기기를 더해 연관 ID 및 새 presence API 경로를 확인한다.
- iPhone: iOS 13 이상 실기기. iOS 버전, 모델, 앱 설치 방식, Bluetooth 권한 상태를 기록한다.
- BLE 주변기기: 광고 이름과 서비스 UUID를 설정할 수 있고, 읽기·쓰기·알림 characteristic을 제공하는 장치 1대. 매 회차 같은 펌웨어와 GATT 구성을 사용한다. 테스트 전 서비스 UUID, characteristic UUID, 속성, 예상 payload를 기록한다.
- 주변기기는 각 테스트 시작 전 광고하도록 하고, 연결 가능한 거리(초기 약 1 m)에 둔다. 휴대전화 배터리 절약 모드, OS 버전, Bluetooth와 위치 서비스 상태도 기록한다.

## 준비

1. 최신 브랜치에서 `flutter analyze`, 패키지 및 example 테스트, Android debug 빌드와 iOS simulator 빌드가 통과한 커밋을 기록한다.
2. USB 또는 Xcode를 통해 example을 각 실기기에 설치하고 실행한다. Android 10은 위치 서비스와 위치 권한을 허용한다. Android 12 이상은 Nearby devices 권한을 허용한다. iOS에서는 시스템 Bluetooth 권한을 허용한다.
3. example의 이벤트 기록을 켜고, 테스트 전 기존 기록을 지운다. 이벤트 화면을 열어 두고 화면 녹화 또는 로그 캡처를 준비한다.
4. 연결 ID, 장치명, 광고 UUID, GATT 예상값을 테스트 시트에 적는다. MAC 주소와 주변기기 식별 정보는 외부 공유본에서 마스킹한다.

## 테스트 시나리오

### BLE 기본 경로 — Android와 iOS 각각 수행

1. 권한을 허용하고 adapter 상태가 `on`인지 확인한다. Bluetooth를 껐을 때 상태 이벤트가 `off`로 바뀌고 다시 켜면 `on`으로 돌아오는지 확인한다.
2. 필터 없이 15초 스캔한다. 주변기기 `scan` 이벤트에 플랫폼별 ID, 이름, RSSI가 들어오고 제한 시간이 지나면 스캔이 멈추는지 확인한다.
3. 이름 필터를 정확히 일치·불일치로 각각 실행한다. 일치하는 장치만 나오고, 대소문자가 다른 이름은 이 구현의 대소문자 구분 동작대로 제외되는지 확인한다.
4. 128-bit 서비스 UUID 필터를 일치·불일치로 실행한다. UUID가 광고되지 않는 peripheral은 결과에서 빠지는지 확인한다. 필터 두 개를 함께 지정했을 때 두 조건을 모두 만족해야 결과에 포함되는지 확인한다.
5. 검색된 장치에 연결한다. `connection`의 `connected` 상태를 확인한 뒤 서비스 탐색 결과가 준비된 주변기기 정의와 일치하는지 대조한다.
6. 읽기 characteristic에서 미리 정한 payload를 읽고, 쓰기 characteristic에 payload를 보낸 뒤 주변기기 측에서 수신값을 확인한다. write without response도 지원 속성이 있는 characteristic에서 별도로 확인한다.
7. 알림을 켜고 주변기기에서 값을 바꿔 `value` 이벤트의 ID·service·characteristic·바이트가 예상과 일치하는지 확인한다. 알림을 끈 뒤 후속 값이 더 이상 이벤트로 오지 않는지 확인한다.
8. 정상 연결 해제, 주변기기 전원 끄기, 휴대전화 Bluetooth 끄기를 각각 시험한다. 연결 해제 이벤트와 다음 요청의 오류가 일관되며 앱이 멈추지 않는지 기록한다. 연결 후 `dispose()` 실행 뒤 스캔과 연결 자원이 정리되는지 확인한다.

### 권한 및 실패 경로

- 권한을 거부한 상태에서 권한 API 결과와 스캔 실패를 기록한다. OS 설정에서 권한을 다시 허용한 뒤 앱 재실행 없이 회복되는지 확인한다.
- Android 10에서는 위치 권한 또는 위치 서비스가 꺼진 경우와 켜진 경우를 비교한다. Android 12 이상에서는 Nearby devices 거부·허용을 비교한다.
- Bluetooth가 꺼진 상태에서 스캔을 요청해 반환 오류를 기록한다. 주변기기 전원을 끈 뒤 연결을 시도해 실패/timeout과 재시도 가능성을 확인한다.
- GATT 작업 중 앱 화면을 백그라운드로 보내거나 example 화면을 닫아 플러그인을 dispose한다. 작업 완료 또는 실패가 정해진 시간 내 반환되고 이후 이벤트가 이전 화면에 전달되지 않는지 확인한다.
- 동시 GATT 요청은 호출 측이 직렬화해야 한다. 별도 진단으로 중복 요청 시 `BUSY`가 반환되는 동작을 확인하되 기본 합격 경로에서는 요청을 한 번에 하나씩 보낸다.

### Android CDM — API 26 이상, presence는 API 31 이상

1. `isCompanionSupported()` 결과와 기기의 companion setup 기능 여부를 기록한다. API 26–30과 API 31 이상에서 실행한다.
2. 광고 중인 주변기기를 이름 필터와 주소 필터로 각각 association한다. OS 선택/승인 UI에서 기기를 승인하고 association 목록의 ID·주소·이름이 반환값과 맞는지 확인한다.
3. association UI를 취소하고 `associate()`가 null을 반환하는지 확인한다. 잘못된 필터와 기기 미발견 때 반환 오류도 기록한다.
4. API 31 이상에서 association의 presence 관찰을 시작한다. 앱이 foreground이고 event stream 구독 중일 때 주변기기 접근·이탈에 `presence` 이벤트가 전달되는지 확인한다. RSSI 변동으로 이벤트가 반복될 수 있으므로 출현/이탈 이벤트와 연결 상태를 혼동하지 않는다.
5. 앱 프로세스 종료, 재부팅, 앱 업데이트 후 관찰 복원 여부를 별도 기록한다. 현재 설계는 Dart 이벤트 수신이나 앱 자동 실행을 보장하지 않으므로, 이 항목은 지원 보장 합격 조건이 아니라 기기별 동작 관찰이다.
6. association을 제거하고 목록에서 사라지는지, 더 이상 해당 association의 presence 이벤트가 오지 않는지 확인한다. 관찰 중지 후에도 association은 유지되는지 구분해 확인한다.
7. API 33 이상 및 API 36 이상 기기에서 association ID 기반과 최신 presence API 경로를 각각 기록한다.

### 이벤트 기록 저장소 — 각 플랫폼

1. `configureRecording(notifications: true, advertisements: true)`를 설정하고 스캔 및 알림을 발생시킨다.
2. `queryRecords(afterId: 0, limit: 100)`에서 ID 오름차순, `kind`, 기기 ID, 시각, RSSI 또는 value를 확인한다. 다음 페이지는 마지막 ID를 `afterId`로 넣어 중복·누락이 없는지 검사한다.
3. Android 광고 기록은 scan record bytes가 저장되는지 확인한다. iOS는 광고 payload가 구조화되어 기록되며 raw bytes가 없을 수 있음을 반영해 필드별 기대값을 확인한다.
4. 앱/플러그인을 재생성한 뒤 recording 설정이 초기화되는지 확인하고 다시 켠다. `clearRecords()` 후 조회 결과가 비어 있는지 확인한다.
5. 기록 중 주변기기 연결을 끊고 다시 연결해 데이터가 새 기록으로 들어오는지, 저장 오류 이벤트가 발생하면 오류 코드와 재현 절차가 남는지 확인한다.

## 합격 기준

- Android와 iOS에서 스캔 → 연결 → 서비스/characteristic 탐색 → 읽기·쓰기·알림 → 정상 해제가 각각 3회 연속 성공한다.
- 이름 및 UUID 필터가 입력 조건에 맞게 결과를 제한하고, 이벤트의 device ID와 payload가 주변기기 측 결과와 일치한다.
- 권한 거부, Bluetooth 꺼짐, 주변기기 소실은 앱 정지나 무한 대기를 만들지 않고 기록 가능한 오류 또는 상태로 끝난다.
- CDM은 지원 기기에서 승인·취소·목록·해제 동작이 일치한다. presence 관찰은 API 31 이상에서 구독 중인 foreground 앱에 나타난 접근·이탈 콜백이 전달되어야 한다.
- 이벤트 기록 조회의 페이지 경계에 중복·누락이 없고, clear 후 결과가 비어 있어야 한다.
- OS가 제한하는 백그라운드 실행, 프로세스 종료 중 이벤트, iOS 재실행 복원은 지원 보장으로 판정하지 않고 관찰 결과와 한계를 남긴다.

## 호스트 앱 교체 동등성 시험

기존 BLE 구현을 이 플러그인으로 교체하는 앱은 [호스트 앱 통합 동등성 계획](host-app-integration-parity-plan.md)에 따라 자체 A/B 기준을 정한다. 동일 휴대전화와 peripheral에서 기존 adapter와 신규 adapter를 번갈아 실행하고, 앱이 보장하는 연결 경로, 성공률·지연, 연결 상태, payload와 도메인 parser 결과, 실패 복구를 비교한다. 앱별 프로토콜과 재연결 정책은 해당 앱의 게이트로 판정하며 범용 플러그인의 기본 합격 기준으로 간주하지 않는다.

앱별 프로토콜, 재연결, watchdog 또는 백그라운드 동작이 있다면 해당 앱의 SLA와 payload fixture를 사용한다. 이런 앱 정책은 플러그인의 범용 합격 기준에 포함하지 않는다.

## 결과 기록 양식

| 항목 | 기록 |
| --- | --- |
| 날짜 / 테스터 / 앱 커밋 | |
| 휴대전화 모델 / OS / API | |
| 주변기기 모델 / 펌웨어 / GATT 정의 | |
| 권한 / Bluetooth / 위치 서비스 상태 | |
| 시나리오 / 반복 횟수 | |
| 기대 결과 / 실제 결과 | |
| 성공률 / 오류 코드 / 재현 순서 | |
| 로그·화면 녹화 파일 위치 | |
| 결함 링크 / 후속 조치 | |

## 실행 명령

```sh
flutter run -d <android-device-id> --debug
flutter run -d <ios-device-id> --debug
```

기기 ID는 `flutter devices`에서 확인한다. Android CDM 승인, Bluetooth 권한 대화상자, iOS 권한 대화상자는 실제 기기 화면을 기록하고, 익명화한 logcat/Xcode 콘솔 로그를 함께 보관한다.
