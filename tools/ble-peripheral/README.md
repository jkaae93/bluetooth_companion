# macOS BLE 테스트 주변기기

macOS와 Xcode Command Line Tools가 필요하다. 저장소 루트에서 실행한다.

```sh
./tools/ble-peripheral/run.sh
```

처음 실행할 때 Bluetooth 접근을 허용한다. `Advertising`이 출력되면 Android 앱에서 스캔한다. 터미널을 열어 둔 상태에서 Ctrl+C로 종료할 수 있다. 빌드된 임시 앱은 macOS의 임시 디렉터리에 생성된다.

- 광고 이름: `Mac-BLE-Test` (macOS 및 수신 환경에 따라 이름이 표시되지 않을 수 있으므로 서비스 UUID로도 검색한다)
- 서비스 UUID: `12345678-1234-5678-1234-56789ABCDEF0`
- characteristic UUID: `12345678-1234-5678-1234-56789ABCDEF1`
- 지원 속성: read, write, write without response, notify
- 초기 읽기 값: UTF-8 `hello from Mac`. 쓰면 해당 바이트가 다음 읽기 값이 된다.
- 알림: 구독 중 5초마다 UTF-8 `notification 1`, `notification 2` 등의 값이 전송된다. 읽기 값과는 별개다.

연결·구독, 읽기, 쓰기, 알림은 실행한 터미널에서 확인한다. 알림 전송 버퍼가 가득 차면 해당 값은 건너뛴다. 이 도구는 실기기 계획의 기본 GATT 검증용이며 모든 peripheral 동작이나 Android CDM 호환성을 보장하지 않는다.
