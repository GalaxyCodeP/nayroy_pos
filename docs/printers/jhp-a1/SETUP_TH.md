# PHOMARK JHP-A1 — USB OTG แบบออฟไลน์

ข้อมูลยืนยันจากฉลากผู้ใช้: PHOMARK JHP-A1, กระดาษ 80 mm, USB+LAN+BT, ESC/POS, แหล่งจ่าย 24 V 1.25 A, cash drawer output 24 V 1 A ฉลากไม่ได้ระบุ Wi-Fi หรือ BLE และไม่ได้ระบุ USB VID/PID/interface จึงไม่ใส่ค่าที่เดาลงในโปรแกรม

## APK และสิ่งที่เพิ่ม

APK ใหม่อยู่ที่ `../../../NAYROY-POS-JHP-A1-USB-debug.apk` เพิ่มปุ่มตั้งค่า JHP-A1 → USB → 80 mm (renderer เดิม 576 dots) และบันทึกชื่อ profile ไว้ การใช้ profile ล้าง USB ที่เคยเลือกเพื่อให้เลือกเครื่องนี้จริงใหม่ แต่ยังไม่อ้างว่าเชื่อมต่อสำเร็จ ไม่เปิด cutter/drawer หรือยืนยัน raster ให้เอง

เพิ่มหน้าข้อมูล USB แบบอ่านอย่างเดียว: VID/PID, device path, ชื่อ, สิทธิ์, interface class/subclass/protocol และ endpoint direction/type/max-packet-size จาก Android UsbManager โดยไม่เปิด device ไม่ส่งคำสั่ง และไม่ใส่ serial number ลงในรายงาน อุปกรณ์ vendor-specific ที่ตัวค้นหาเครื่องพิมพ์ไม่รองรับยังปรากฏในหน้านี้ได้เพื่อวินิจฉัย

## ตั้งค่าใช้งาน

1. จ่ายไฟเครื่องพิมพ์ด้วยอะแดปเตอร์ของเครื่อง สาย USB OTG ใช้ส่งข้อมูล ไม่ใช้แทนอะแดปเตอร์เครื่องพิมพ์
2. ต่อสาย USB ข้อมูลจากเครื่องพิมพ์เข้าตัวแปลง OTG ของแท็บเล็ต/โทรศัพท์ Android ที่รองรับ USB Host
3. เปิด POS → ตั้งค่า → **ตั้งค่า PHOMARK JHP-A1 • USB OTG • 80 mm**
4. กด **ค้นหา USB** และเลือกอุปกรณ์ที่ตรงกับเครื่องจริง อาจแสดงชื่อทั่วไปจาก firmware แทน PHOMARK/JHP-A1 ได้
5. ตรวจการรองรับ ESC/POS raster (GS v 0) จากคู่มือ/ผู้จำหน่าย เปิดสวิตช์ยืนยันในแอป แล้วกด **เชื่อมต่อ / เชื่อมต่อใหม่** ยอมรับหน้าต่างอนุญาต USB ของ Android
6. กด **ทดสอบพิมพ์** ตรวจตัวอักษรไทย สระ/วรรณยุกต์ ราคา ยอดรวม และความกว้างบนกระดาษจริง หากมีใบมีดหรือลิ้นชักให้เปิดใช้หลังยืนยันกับฮาร์ดแวร์แล้ว
7. เมื่อถอด/เสียบใหม่ หาก device path เปลี่ยน ให้ค้นหาและเลือกใหม่ก่อนเชื่อมต่อ ไม่สั่งพิมพ์ซ้ำอัตโนมัติหลัง write error

ทุกขั้นตอนใช้งาน USB นี้ไม่ต้องมีอินเทอร์เน็ต ระบบขายเก็บข้อมูลในอุปกรณ์เหมือนเดิม

## ถ้าค้นหาไม่พบ/พิมพ์ไม่ได้

- กด **ข้อมูล USB OTG สำหรับตรวจปัญหา** แล้วคัดลอกข้อมูล
- ถ้า Android ไม่เห็น USB เลย ให้ตรวจสายข้อมูล OTG/USB Host พอร์ต และไฟเครื่องพิมพ์ก่อน
- ถ้าเห็นอุปกรณ์ แต่ไม่มีรายการเครื่องพิมพ์ ให้ใช้ descriptor ตรวจ driver/protocol โดยเฉพาะ class 255/vendor-specific ห้ามเปิด interface แบบเดาสุ่มเพียงเพราะเป็นชื่อรุ่นเดียวกัน
- `hasPermission=false` ก่อนเชื่อมต่อเป็นเรื่องปกติ การขอสิทธิ์เกิดตอนเปิดอุปกรณ์
- ถ้ามีหลายอุปกรณ์ ให้ถอด USB อื่นชั่วคราวแล้วเปรียบเทียบข้อมูล เพื่อระบุตัวเครื่องพิมพ์อย่างถูกต้อง
- ถ้าเครื่องพิมพ์พิมพ์ self-test เองไม่ได้ ให้แก้ปัญหาที่เครื่อง/กระดาษก่อน ไม่ถือว่าเป็นปัญหา POS

## เอกสารที่ตรวจ

- [หน้า JHP-A1 พร้อมลิงก์คู่มือและ command reference](https://zeonwon.net/product/324.html)
- [คู่มือ JHP-A1 ที่ดาวน์โหลดจากหน้านั้น](https://zeonwon.net/media/download/f015b99df38336726a91004ed2d219fc)
- [JHP-A series Android command reference](https://zeonwon.net/media/download/e9b9e2e79df203b578fa3086def09a24)

คู่มือซีรีส์ที่ค้นพบใช้ประกอบการตรวจ ไม่ใช่หลักฐานว่า firmware ของ PHOMARK ที่รีแบรนด์ทุกเครื่องเหมือนกัน ต้องทดสอบกับเครื่องผู้ใช้จริง ไฟล์ PDF ต้นฉบับถูกอ่านอย่างเดียว ไม่ได้แก้เนื้อหา

## ผลทดสอบรอบนี้

- `flutter test`: ผ่าน 21 tests รวมสอง tests ใหม่ยืนยันว่ารายงาน USB แสดง vendor-specific interface ได้โดยไม่เปิดอุปกรณ์/ส่งข้อมูล และไม่เผย serial number
- `flutter analyze`: ไม่มี issues
- Android debug APK: build ผ่านด้วย `scripts/build-printer-debug.ps1`
- ยังไม่มีเครื่องพิมพ์ JHP-A1/Android ต่อกับสภาพแวดล้อมนี้ จึงยังไม่ยืนยัน discovery, permission, งานพิมพ์จริง หรือ cutter/drawer บนเครื่องผู้ใช้
- Windows build ของรอบก่อนผ่าน; รอบนี้เน้น Android USB OTG ไม่ได้ build Windows ซ้ำ

ไฟล์แอปที่เปลี่ยนรอบนี้: `lib/settings_service.dart`, `lib/settings_screen.dart`, `lib/usb_diagnostics.dart`, `test/usb_diagnostics_test.dart`, และ native `UsbPrinterClassManager.kt` (เพิ่ม USB descriptors สำหรับวินิจฉัยเท่านั้น ไม่มีการเดา interface ใหม่)
