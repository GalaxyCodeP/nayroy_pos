# รายงานแก้ไขเครื่องพิมพ์ POS — 27 ตุลาคม 2026

แก้ไฟล์จริงในโปรเจกต์และ build ได้แล้ว แต่ **ยังไม่รับรองผลบนเครื่องพิมพ์จริง** เพราะไม่มี Android หรือเครื่องพิมพ์ให้ทดสอบในสภาพแวดล้อมนี้ การทดสอบ transport โดยใช้ fixtures อยู่ใน `test/` เท่านั้น ระบบใช้งานจริงเรียก native APIs ไม่มีรายการเครื่องพิมพ์จำลอง

## โครงสร้างและหลักฐานปัญหา

- แอป Flutter 3.47.7 / Dart 3.13.5, Android Kotlin และ Windows C++; SQLite (`sqflite`/FFI), Provider, SharedPreferences; ไม่มีเว็บ API สำหรับ USB/Bluetooth ในเส้นทางนี้
- `lib/printer_service.dart` เดิมมี `scanUsbPrinters()` ที่รวม native `usbListDevices` แต่ `_sendUsb()` กลับสแกนใหม่ผ่าน `PrinterManager.scanPrinters()` เท่านั้น รายการที่มาจาก native เพิ่มเติมจึงไม่ได้ถูกใช้เป็นแหล่งเดียวกันตอนเปิดเครื่อง นี่เป็นข้อผิดพลาดของเส้นทางโค้ด ไม่ใช่หลักฐานว่าเครื่องทุกเครื่องจะหายจากรายการ
- สแกนผ่าน `PrinterManager.scanAll()` เดิมกลืนข้อผิดพลาดด้วย `onError: (_) {}` ทำให้การสแกนล้มเหลวดูคล้ายไม่พบอุปกรณ์
- USB ใช้เพียง VID:PID เป็น key ทำให้เครื่องรุ่นเดียวกันหลายเครื่องชนกัน; diagnostic code แสดงอุปกรณ์ทุกชนิดรวมถึง non-printer
- `print_bluetooth_thermal` 1.2.5 ที่ติดตั้งเดิมมี `handleWriteBytes()` สร้าง `ByteArray(lista.size + 1)` และเติม newline ที่ตำแหน่ง 0 ทุกครั้ง ขณะที่แอปแบ่ง raster เป็นชุดละ 2048 ไบต์ จึงแทรกไบต์กลาง payload ภาพได้ นอกจากนี้ `checkConnectionStatus()` ส่งช่องว่างจริง และแอปไม่ได้ตรวจว่า socket เดิมเป็น MAC ที่เพิ่งเลือกหรือไม่
- `MainActivity.pairBluetooth()` เดิมส่งผล `createBond()` กลับทันที; UI ให้ผู้ใช้กด “จับคู่แล้ว” แทนการยืนยันจากระบบ สแกนไม่แยก BLE/Classic และไม่ตรวจผล `startDiscovery()`
- ข้อความไทยในไฟล์พิมพ์เดิมเป็น mojibake (`à¸...`) จริง แม้อ่าน UTF-8; แก้ให้เป็นข้อความไทย ไม่ใช่แค่เปลี่ยน code page เครื่องพิมพ์
- ใน native USB ของ dependency เดิม `written < 0` ไม่ครอบคลุมการเขียนได้ 0 ไบต์ ซึ่งอาจวนไม่สิ้นสุด; BLE เดิม fallback ไปยัง characteristic ใดก็ได้ที่เขียนได้ ซึ่งไม่ยืนยันว่าเป็นช่องรับข้อมูลเครื่องพิมพ์

ไม่มี runtime log จากเครื่อง Android ของผู้ใช้ จึงยังระบุไม่ได้ว่าปัจจัยใดเป็นต้นเหตุของอุปกรณ์หน้างาน (เช่น OTG, ไฟเลี้ยง, สิทธิ์, รุ่น/โปรโตคอล หรือ firmware) หลักฐานข้างต้นเป็นบั๊กที่ตรวจยืนยันจาก source ไม่ใช่ผลการทดลองฮาร์ดแวร์

สำรอง source ก่อนแก้ไว้ที่ `../_backups/printer-fix-20261027/` ไม่มี Git repository ในโฟลเดอร์นี้ จึงไม่ได้สร้าง commit

## ไฟล์ที่เปลี่ยน

| ไฟล์ | การเปลี่ยนแปลง |
| --- | --- |
| `lib/printer_service.dart` | คงรูปแบบใบเสร็จเดิม, แก้ข้อความไทย, raster bytes ตรงตามคำสั่ง, ป้องกันคำสั่งซ้อน, ปล่อย image resources, cut/drawer ตามความสามารถที่ตั้งไว้ |
| `lib/printer_connection.dart` (ใหม่) | เป็นเจ้าของสถานะและ connection, ตรวจอุปกรณ์ที่เลือก, ไม่ใช้ MAC เดิมเมื่อเปลี่ยนเครื่อง, ข้อผิดพลาดภาษาไทย, ไม่มี retry พิมพ์อัตโนมัติ |
| `lib/printer_transport.dart` (ใหม่) | เรียก native USB/Classic/BLE และ TCP ผ่าน dependency เดียว; สแกนจาก connector โดยตรงเพื่อไม่กลืน error; ปฏิเสธแพลตฟอร์มที่ไม่ได้รองรับ |
| `lib/settings_service.dart` | บันทึกชนิด Bluetooth, UUID, การยืนยัน ESC/POS, cutter, drawer และ pin โดยยังใช้ค่า enum PrinterType เดิม |
| `lib/settings_screen.dart` | ค้นหา/เลือก/ต่อ/ตัดต่อ, สถานะจริง, ป้องกันกดซ้ำ, ตั้ง default ผ่านอุปกรณ์ที่บันทึก, BLE UUID และ capability controls; reset capability เมื่อเปลี่ยนเครื่อง |
| `android/app/src/main/kotlin/com/example/nayroy_pos/MainActivity.kt` | เอา custom Bluetooth channel ที่ UI ไม่ใช้แล้วออก ให้ plugin ดูแล permission/discovery/socket และ Android pairing เพียงชุดเดียว |
| `pubspec.yaml`, `pubspec.lock` | ใช้ local patched dependency และถอดตัวส่ง Bluetooth ที่แทรก newline |
| `packages/unified_esc_pos_printer/` (ใหม่) | เก็บ source 3.4.0 พร้อม LICENSE และแพตช์ที่ reproducible; รายละเอียดใน `LOCAL_PATCHES.md` |
| `test/printer_test.dart` (ใหม่) | unit/widget/channel tests สำหรับการเลือกอุปกรณ์ สถานะ ข้อมูลไบต์ สิทธิ์ และข้อผิดพลาด |
| `test/sales_integration_test.dart` (ใหม่) | SQLite integration test ในฐานข้อมูลชั่วคราว ไม่แตะฐานข้อมูลร้าน |
| `scripts/build-printer-debug.ps1` (ใหม่) | build Android โดยกำหนด temporary socket directory เฉพาะ process แล้วคืนค่า environment |

Flutter สร้าง plugin registrant/รายการ plugin ของ Android/Windows ใหม่หลังถอด dependency ตามปกติ ไม่แก้ schema ฐานข้อมูล การคำนวณ ตะกร้า หน้าขาย รายงาน หรือประวัติ

## Dependency และเอกสารอ้างอิง

- เปลี่ยน `unified_esc_pos_printer: 3.4.0` เป็น path `packages/unified_esc_pos_printer` (ฐาน version เดิม) เพื่อแก้ native/Dart transport โดยไม่แก้ global Pub cache: [package](https://pub.dev/packages/unified_esc_pos_printer), [source ผู้พัฒนา](https://github.com/elrizwiraswara/unified_esc_pos_printer)
- ถอด `print_bluetooth_thermal: ^1.2.5`; ไม่เพิ่มไลบรารี transport ใหม่ ใช้ `usb_serial` เดิมแบบ transitive สำหรับ serial-chip/CDC ที่รองรับและค่า 115200 8N1
- Pub ถอด transitive ที่ไม่ต้องใช้แล้ว: `jni_flutter`, `objective_c`, `path_provider`, `path_provider_android`, `path_provider_foundation`, `win_ble`
- Android USB ต้อง enumerate, ขอสิทธิ์, เปิด device/claim interface และส่ง bulk transfer บน worker thread: [Android USB host](https://developer.android.com/develop/connectivity/usb/host)
- Classic ใช้ discovery/bonded devices และ RFCOMM SPP; การยอมรับ socket ยืนยันการเชื่อมต่อได้ แต่ไม่ยืนยันว่ากระดาษออก: [ค้นหา Bluetooth](https://developer.android.com/develop/connectivity/bluetooth/find-bluetooth-devices), [เชื่อมต่อ Bluetooth](https://developer.android.com/develop/connectivity/bluetooth/connect-bluetooth-devices)
- Android 12+ ต้อง runtime permissions สำหรับ SCAN/CONNECT; Android รุ่นก่อนหน้าต้อง Location สำหรับการค้นหา: [Bluetooth permissions](https://developer.android.com/develop/connectivity/bluetooth/bt-permissions)
- BLE ใช้ GATT คนละเส้นทางกับ SPP และต้องมี UUID จากผู้ผลิต: [Android BLE](https://developer.android.com/develop/connectivity/bluetooth/ble/ble-overview)
- สลิปใช้ `GS v 0` raster ซึ่งไม่ใช่คำสั่งที่เครื่องทุกรุ่นรองรับ และ Epson จัดเป็น obsolete command; คงไว้เพื่อเข้ากับรูปแบบเดิม ต้องตรวจรุ่นก่อนใช้: [Epson GS v 0](https://download4.epson.biz/sec_pubs/pos/reference_en/escpos/gs_lv_0.html)

## วิธีใช้งาน

1. เปิด **ตั้งค่า → เครื่องพิมพ์ใบเสร็จ + ลิ้นชักเก็บเงิน** เลือก USB, Bluetooth หรือ LAN เดิม
2. **USB Android:** เปิดเครื่องพิมพ์ ต่อสายข้อมูลผ่าน OTG/USB host กดค้นหา เลือกชื่อและ path ให้ตรงเครื่อง กดเชื่อมต่อ แล้วอนุญาตหน้าต่าง Android USB การค้นหาเองไม่ต้องขออนุญาตเปิด device
3. **USB Windows:** ติดตั้งเครื่องพิมพ์/driver ใน Windows ก่อน เลือกคิวของเครื่องที่รับ RAW ESC/POS ได้ รายการเป็นคิว Windows ซึ่งอาจรวมคิวเครือข่ายหรือ PDF; ห้ามเลือก PDF/XPS หรือเครื่องที่ไม่รองรับ ESC/POS การเปิดคิวไม่ยืนยันสาย USB หรือกระดาษ
4. **Bluetooth Classic/SPP:** ปิดสวิตช์ BLE เปิด Bluetooth และ discoverable mode ของเครื่องพิมพ์ อนุญาต Nearby devices/Location ตาม Android กดค้นหาและเลือกเครื่อง กดเชื่อมต่อและยืนยันหน้าต่าง pairing ของระบบ (หรือจับคู่ใน Settings ก่อน) Windows ให้จับคู่ใน Settings ก่อนค้นหา ถ้าปิด Bluetooth อยู่ให้เปิดจาก Settings แล้วลองใหม่
5. **BLE Android:** เปิดสวิตช์ BLE ค้นหาและเลือกอุปกรณ์ ใส่ service UUID และ write characteristic UUID แบบเต็ม 128-bit ตามคู่มือรุ่นนั้น ต้องเป็น characteristic ที่รับ ESC/POS จริง หากไม่พบ UUID ที่กำหนดจะไม่ fallback ไปเขียน service อื่น
6. ยืนยันจากคู่มือว่าเครื่องรองรับ **ESC/POS raster (GS v 0)** ตั้ง 58 mm/80 mm เปิด cutter/drawer เฉพาะรุ่นที่มีและรองรับ เลือก drawer pin 2 หรือ 5 ตามคู่มือ ค่าเริ่มต้นปิด cutter/drawer
7. บันทึก เครื่องที่เลือกคือ default ของแอป กด **เชื่อมต่อ / เชื่อมต่อใหม่ → ทดสอบพิมพ์** ตรวจภาษาไทย ตัวเลข ยอดเงิน ความกว้าง และวันที่บนกระดาษจริง
8. ถอดสาย/ปิดเครื่องแล้วต่อกลับ กดเชื่อมต่อใหม่; ถ้า USB path เปลี่ยนหรืออัปเดตจากค่า VID:PID เดิมให้ค้นหาและเลือกใหม่เพื่อไม่เปิดผิดเครื่องที่รุ่นเดียวกัน ไม่ reconnect พร้อมพิมพ์ซ้ำเอง

สถานะ “เชื่อมต่อช่องทางแล้ว” หมายถึงเปิด transport ได้ ส่วน “ส่งข้อมูลแล้ว” หมายถึง API รับ/ส่งข้อมูลตามความสามารถของ transport **ไม่ใช่ print-completion acknowledgement** หาก error หลังส่งบางส่วน ให้ตรวจสลิปก่อนพิมพ์ซ้ำจากประวัติ บิลขายถูกบันทึกก่อนการพิมพ์เหมือนเดิม

## ผลการทดสอบจริงในสภาพแวดล้อมนี้

| การตรวจ | ผล |
| --- | --- |
| `flutter analyze` | ผ่าน ไม่มี issues (`printer-analyze.log`) |
| `flutter test` | ผ่าน 19 tests (`printer-tests.log`) |
| POS เดิม 4 tests | ผ่าน: เงิน/ราคา, PromptPay, การเพิ่ม/ปิดขายสินค้า, จำนวนรายการพิเศษ |
| SQLite integration | ผ่าน: บันทึกสินค้า/ขาย, ส่วนลด/ยอดรวม/เงินทอน, รายการบิล, ยอดขายรายวัน, ยกเลิกบิล; ใช้ฐานข้อมูลชั่วคราว |
| Printer unit/widget/channel 14 tests | ผ่าน: UI connect/disconnect, scan ไม่อ้าง connected, exact USB path, หลุด/ต่อใหม่, ไม่มีเครื่อง, permission denied, Classic เปลี่ยน MAC, BLE UUID validation, raster framing, ไม่เติม byte, duplicate-in-flight, partial failure ไม่ retry, capability controls และ persistence |
| Android debug APK | ผ่านด้วย `scripts/build-printer-debug.ps1`; ดู `printer-build.log` |
| Windows debug build | ผ่าน; ดู `printer-windows-build.log` |
| USB discovery/open/write กับฮาร์ดแวร์จริง | ยังไม่ได้ทดสอบ |
| Bluetooth Classic / BLE discovery/pair/write กับฮาร์ดแวร์จริง | ยังไม่ได้ทดสอบ |
| ภาษาไทยบนกระดาษ, cutter, drawer, paper-out และถอดสายจริง | ยังไม่ได้ทดสอบ |

การทดสอบ fixtures/channel ยืนยันการทำงานของซอฟต์แวร์และรูปแบบคำสั่ง ไม่ได้แทนที่ acceptance test กับเครื่องจริง `adb devices -l` ไม่พบอุปกรณ์ Android จึงไม่มี logcat หน้างาน; การ query Windows printer ผ่าน CIM คืน Generic failure และไม่ใช้ผลนั้นอ้างว่ามี/ไม่มีเครื่องพิมพ์

Build ครั้งแรกไม่ผ่านด้วย `Unable to establish loopback connection` จาก JBR 25 temporary Unix-domain socket (เกิดก่อน compile แอป) การตั้ง `jdk.net.unixdomain.tmpdir` เป็นโฟลเดอร์สั้นเฉพาะผู้ใช้แก้ได้ ไม่เปลี่ยน global Flutter/JDK settings สคริปต์ build เก็บ workaround นี้ไว้แล้ว

ผล build Android ปัจจุบัน: `build/app/outputs/flutter-apk/app-debug.apk` เป็น debug APK สำหรับทดสอบ ไม่ใช่ release ที่ลงนามสำหรับเผยแพร่; Windows ต้องใช้ทั้งโฟลเดอร์ `build/windows/x64/runner/Debug/` เพราะมี DLL และ data ประกอบ

## ข้อจำกัดและ acceptance test ที่ต้องทำหน้างาน

- รองรับ USB/Classic ในแอป Android และ Windows; BLE เปิดใช้งานเฉพาะ Android ในชุดแก้นี้ ไม่อ้างรองรับเว็บ/iOS/macOS/Linux สำหรับการเชื่อมต่อเหล่านี้ LAN เดิมยังมี
- Android USB Printer Class ต้องมี bulk-OUT endpoint; serial-chip/CDC ใช้ 115200 8N1 เดิม ยังไม่มี UI เปลี่ยน baud/parity/interface สำหรับรุ่นพิเศษ; vendor-specific USB ที่ไม่ใช่ Printer Class/CDC/chip ที่รู้จักต้องเพิ่ม SDK/profile ตามรุ่น
- USB path เป็น identity ในการเสียบครั้งนั้น ไม่ถือว่า VID/PID ระบุเครื่องจริงได้ถาวร เมื่อเปลี่ยน path ให้เลือกใหม่
- ชื่ออุปกรณ์/การค้นพบไม่ได้พิสูจน์ว่าเป็นเครื่องพิมพ์หรือรองรับ ESC/POS; ต้องยืนยันจากคู่มือและทดสอบจริง BLE UUID ไม่มีค่ากลางที่ใช้ได้กับทุกเครื่อง
- ไม่ query paper/cover/ink หรือ print-complete status แบบสากล เพราะไม่มีรุ่น/คำสั่ง response profile; Windows spooler อาจรับงานแม้เครื่องออฟไลน์ จึงไม่แสดงว่า “พิมพ์สำเร็จ”
- ใช้ Flutter/system font fallback สำหรับภาษาไทย; แก้ source encoding และตรวจ raster framing แล้ว แต่ต้องตรวจวรรณยุกต์/สระบน Android และกระดาษของรุ่นใช้งานจริง
- ปฏิเสธคำสั่งใหม่เมื่อมีงานเครื่องพิมพ์ค้าง เพื่อกันกดซ้ำ/สลับอุปกรณ์กลางงาน หากขายบิลใหม่ระหว่างงานเดิมให้ตรวจข้อความแจ้งและพิมพ์บิลที่บันทึกแล้วจากประวัติ ไม่ retry อัตโนมัติหลัง write error
- Classic ใช้ secure SPP UUID ที่ระบบรองรับ ไม่มี reflection เดา RFCOMM channel 1; รุ่นที่ต้อง insecure RFCOMM หรือ SDK เฉพาะยังต้องยืนยัน profile

ก่อนใช้งานหน้าร้าน ให้บันทึกรุ่นเครื่องพิมพ์, Android/Windows version และ connection profile แล้วทดสอบ: (1) USB ค้นหา/อนุญาต/พิมพ์ (2) Classic จับคู่/ต่อ/พิมพ์ และ BLE เฉพาะรุ่นรองรับ (3) ปฏิเสธสิทธิ์แล้วให้สิทธิ์ใหม่ (4) ถอดสาย/ปิด Bluetooth ระหว่างส่งและตอนว่าง (5) ต่อใหม่โดยไม่พิมพ์ซ้ำเอง (6) กระดาษหมด/เปิดฝาและข้อความตามขีดจำกัดที่ระบุ (7) ขายเงินจริงหนึ่งบิล ตรวจยอดและประวัติเทียบสลิป พร้อมตรวจ cutter/drawer หากเปิดใช้
