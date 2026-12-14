#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="${TMPDIR:-/tmp}/BluetoothCompanionTestPeripheral.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>BluetoothCompanionTestPeripheral</string>
<key>CFBundleIdentifier</key><string>dev.bluetoothcompanion.testperipheral</string>
<key>CFBundleName</key><string>Bluetooth Companion Test Peripheral</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>Advertise a test BLE peripheral for Bluetooth Companion testing.</string>
</dict></plist>
PLIST
swiftc main.swift -o "$app/Contents/MacOS/BluetoothCompanionTestPeripheral"
exec "$app/Contents/MacOS/BluetoothCompanionTestPeripheral"
