# NayRoy POS local patch set (2026-10-27)

Base: unified_esc_pos_printer 3.4.0, copied from the resolved Pub package. Upstream license retained in LICENSE. Referenced by path in the application's pubspec; do not replace with the hosted dependency without porting/reviewing these patches.

Changed Dart sources under lib/src:

- connectors/usb/usb_connector_android.dart: enumerate native USB descriptors; only list Printer Class, CDC or recognized serial-chip vendor candidates; preserve VID/PID/deviceName; target the selected path; await serial configuration; monitor native Printer Class detach and usb_serial detach; release resources after failure.
- platform/usb_platform_channel_android.dart: pass deviceName to native open.
- connectors/bluetooth_connector.dart and connectors/ble_connector.dart: subscribe before starting discovery, propagate start/stream failures instead of falling back to stale bonded results, clean up native connections even after failed writes.

Changed Kotlin sources under android/src/main/kotlin/com/elriztechnology/unified_esc_pos_printer:

- UsbPrinterClassManager.kt: select exactly one matching path; permission timeout/busy handling and Android 13+ receiver flags; handle revoked permission/open/claim failures; propagate device detach; fail zero-byte writes rather than spin; keep partial-write offset handling.
- UnifiedEscPosPrinterPlugin.kt: pass USB identity and forward USB connection events through the shared connection event channel.
- BluetoothClassicManager.kt: reject BLE-only devices for SPP; filter BLE-only scan/bonded results; check Bluetooth enabled and startDiscovery result; explicit receiver flags; secure standard SPP with connect timeout, no guessed/reflection RFCOMM port; bound blocked writes and transmit raw bytes unchanged.
- BleManager.kt: reject disabled Bluetooth, use only the requested writable service/characteristic, remove arbitrary-characteristic fallback, time out missing write callbacks and close the failed link.

Application restrictions are stricter than upstream's platform metadata: BLE is enabled only on Android, USB/Classic on Android/Windows. Discovery is never proof of printer protocol support. Serial candidates are 115200 8N1; unknown vendor USB protocols require a model-specific integration. Write completion is transport completion, not paper-output confirmation.

Validation is recorded in ../../PRINTER_FIX_REPORT.md. No physical printer validation is claimed.
