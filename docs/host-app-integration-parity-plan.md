# 호스트 앱 통합 동등성 계획

## 목적과 범위

`bluetooth_companion`은 Android와 iOS에서 네이티브 BLE central 및 GATT 기능을 제공하는 범용 Flutter 플러그인이다. Android CDM, iOS peripheral ID 저장은 각 플랫폼의 고유 기능으로 제공한다. 이 계획은 플러그인 자체의 공개 API 계약과 특정 호스트 앱이 기존 BLE 구현을 교체할 때 필요한 앱별 동등성 검증을 구분한다.

## 플러그인 자체 계약

| 범위 | 계약 | 검증 |
| --- | --- | --- |
| BLE central | 권한/adapter 상태, 광고 스캔·필터, 연결·해제, 서비스 탐색, characteristic read/write/notify, 이벤트 전달 | Android와 iOS에서 API 단위 테스트 및 실기기 GATT 시험 |
| 연결 식별자 | Android 주소와 iOS CoreBluetooth UUID를 각 플랫폼에서 사용하며 서로 교환하지 않음 | 스캔 결과부터 연결, GATT 작업, 해제까지 ID 일관성 확인 |
| Android CDM | 지원 여부, association 생성/취소/조회/삭제, presence 관찰 | 지원 API 수준별 CDM 실기기 시험 |
| iOS 기기 저장 | peripheral UUID 저장·조회·삭제. Android CDM과 같은 OS association/presence를 약속하지 않음 | 앱 재시작 후 ID 조회 및 retrieve 연결 시도 확인 |
| 오류와 자원 | GATT 요청 직렬화, timeout/error 반환, dispose 시 scan/연결 정리 | 중복 요청, 권한 거부, radio/peripheral 소실, dispose 검증 |

플러그인 릴리스 게이트는 이 범용 계약과 지원 플랫폼의 테스트에 한정한다. 자동 재연결, 기기별 UUID/명령 프레이밍, 데이터 파싱, 근무시간, 앱 lifecycle, 알람 및 사용자 화면 흐름은 범용 API에 포함되지 않는다.

## 호스트 앱 교체 절차

기존 BLE 의존성을 새 플러그인으로 교체하는 앱은 먼저 앱의 기존 외부 동작을 자체 acceptance criteria로 기록한다. 이후 앱 계층에 transport adapter를 두고 UI·도메인 프로토콜과 네이티브 BLE 호출을 분리한다.

1. **기준선**: 기존 앱에서 연결 성공률, 연결 및 첫 데이터 시간, 연결 상태 전이, 샘플 payload와 도메인 parser 결과를 기록한다.
2. **어댑터 이식**: 앱의 정책에 맞게 권한 요청, 스캔 필터, 이미 저장된 ID의 연결, GATT 탐색/구독, 취소 및 오류 매핑을 구현한다. 재연결과 프로토콜은 앱이 이미 소유한 계층에서 유지한다.
3. **회귀 비교**: 기존/신규 transport에 같은 payload fixture를 입력해 parser 결과와 도메인 이벤트를 비교한다. notify 재구독, 연결 끊김·복구, 사용자 취소도 앱의 지원 요구에 따라 포함한다.
4. **실기기 A/B**: 같은 휴대전화, peripheral, OS 설정으로 기존 구현과 새 adapter를 번갈아 시험한다. 연결 경로와 반복 횟수는 해당 앱의 SLA에 맞춰 사전에 정한다. OS가 제한하는 백그라운드 동작은 플랫폼 지원 계약과 앱 요구사항을 따로 판정한다.
5. **앱 출시 게이트**: 앱이 정한 연결 성공률/지연 목표, 도메인 데이터 동등성, 실패 복구 기준을 충족해야 한다. 이 결과는 해당 앱의 마이그레이션 승인이지 범용 플러그인의 보편적 동작 보장은 아니다.

## 앱별 검증 예시

예를 들어 호스트 앱이 이름 기반 검색 후 association을 시도하고, association된 기기에는 저장 ID로 바로 연결하며 실패 시 scan으로 복구한다면 해당 순서를 앱 기준선으로 기록한다. 앱에서 재연결, watchdog, 모델별 프로토콜, 데이터 parsing 또는 백그라운드 동작을 제공한다면 그 동작과 golden payload를 앱 adapter 회귀시험에 추가한다. 이런 제품별 정책은 플러그인 자체에 복사하거나 다른 사용자에게 요구하지 않는다.

## 결과 기록

각 실행에 앱/플러그인 커밋, 기기 모델·OS/API, peripheral 펌웨어/GATT 정의, 기존/신규 구현, 반복 횟수, 연결 및 첫 payload 시간, 성공률, parser 결과, 오류·로그 위치를 기록한다. 공유 결과에서는 기기 ID와 MAC 주소를 마스킹한다.
