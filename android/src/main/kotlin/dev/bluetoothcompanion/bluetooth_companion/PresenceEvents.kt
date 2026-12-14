package dev.bluetoothcompanion.bluetooth_companion

// Kept independent of CompanionDeviceService, which is unavailable before API 31.
internal object PresenceEvents {
    var listener: ((String, Boolean) -> Unit)? = null
}
