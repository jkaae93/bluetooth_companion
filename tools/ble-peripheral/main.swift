import Foundation
import CoreBluetooth

final class TestPeripheral: NSObject, CBPeripheralManagerDelegate {
    let serviceUUID = CBUUID(string: "12345678-1234-5678-1234-56789ABCDEF0")
    let characteristicUUID = CBUUID(string: "12345678-1234-5678-1234-56789ABCDEF1")
    var manager: CBPeripheralManager!
    var characteristic: CBMutableCharacteristic?
    var value = Data("hello from Mac".utf8)
    var counter = 0
    var timer: Timer?

    func start() {
        manager = CBPeripheralManager(delegate: self, queue: nil)
        print("Starting BLE test peripheral; waiting for Bluetooth authorization/state...")
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        print("Bluetooth state: \(peripheral.state.rawValue)")
        guard peripheral.state == .poweredOn else {
            if peripheral.state == .unauthorized { print("Allow Bluetooth access in System Settings > Privacy & Security > Bluetooth.") }
            return
        }
        peripheral.removeAllServices()
        let characteristic = CBMutableCharacteristic(type: characteristicUUID,
            properties: [.read, .write, .writeWithoutResponse, .notify],
            value: nil, permissions: [.readable, .writeable])
        self.characteristic = characteristic
        let service = CBMutableService(type: serviceUUID, primary: true)
        service.characteristics = [characteristic]
        peripheral.add(service)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error = error { print("Service error: \(error)"); return }
        peripheral.startAdvertising([CBAdvertisementDataLocalNameKey: "Mac-BLE-Test", CBAdvertisementDataServiceUUIDsKey: [serviceUUID]])
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error = error { print("Advertising error: \(error)"); return }
        print("Advertising Mac-BLE-Test\nService: \(serviceUUID)\nCharacteristic: \(characteristicUUID)\nRead: hello from Mac; writes update value; notifications every 5 seconds")
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        guard request.offset <= value.count else { peripheral.respond(to: request, withResult: .invalidOffset); return }
        request.value = value.subdata(in: request.offset..<value.count)
        peripheral.respond(to: request, withResult: .success)
        print("Read: \(value as NSData)")
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        guard let first = requests.first else { return }
        for request in requests {
            guard request.offset == 0, let bytes = request.value else {
                peripheral.respond(to: first, withResult: .invalidOffset); return
            }
            value = bytes
            print("Write: \(bytes as NSData) (\(String(data: bytes, encoding: .utf8) ?? "non-UTF8"))")
        }
        peripheral.respond(to: first, withResult: .success)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        print("Subscribed: \(central.identifier)")
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
                guard let self = self, let characteristic = self.characteristic else { return }
                self.counter += 1
                let data = Data("notification \(self.counter)".utf8)
                let sent = self.manager.updateValue(data, for: characteristic, onSubscribedCentrals: nil)
                print("Notification \(self.counter): \(sent ? "sent" : "buffer full")")
            }
        }
    }
    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        print("Unsubscribed: \(central.identifier)")
    }
}

setbuf(stdout, nil)
let peripheral = TestPeripheral()
peripheral.start()
RunLoop.main.run()
