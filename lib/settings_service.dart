import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PrinterType { none, lan, bluetooth, usb }

class SettingsService extends ChangeNotifier {
  SharedPreferences? _p;

  Future<SharedPreferences> _prefs() async =>
      _p ??= await SharedPreferences.getInstance();

  String shopName = 'หลานนายร้อย';
  String logoPath = '';
  String address = '';
  String phone = '';
  String footer = 'ขอบคุณที่อุดหนุนค่ะ';
  String promptPayId = '';

  PrinterType printerType = PrinterType.none;
  String lanIp = '';
  int lanPort = 9100;
  String btMac = '';
  String btName = '';
  String usbIdentifier = '';
  String usbName = '';
  bool btBle = false;
  String bleServiceUuid = '';
  String bleWriteUuid = '';
  bool escPosConfirmed = false;
  bool cutterSupported = false;
  bool drawerSupported = false;
  bool drawerPin5 = false;
  String printerModel = '';
  int paperMm = 58; // 58 หรือ 80
  bool autoPrint = true;
  bool openDrawerOnCash = true;

  int get paperDots => paperMm == 80 ? 576 : 384;

  /// Label-confirmed defaults only. No guessed USB identity or connection success.
  void useJhpA1UsbProfile() {
    printerModel = 'PHOMARK JHP-A1';
    printerType = PrinterType.usb;
    paperMm = 80;
    // Clear the selected USB device so this profile cannot target another printer.
    usbIdentifier = '';
    usbName = '';
    escPosConfirmed = false;
    cutterSupported = false;
    drawerSupported = false;
    drawerPin5 = false;
  }

  Future<void> load() async {
    final p = await _prefs();
    shopName = p.getString('shopName') ?? shopName;
    // ชื่อเริ่มต้นเดิมที่เคยบันทึกไว้ -> เปลี่ยนเป็นชื่อร้านใหม่
    if (shopName == 'ร้านของฉัน' || shopName.trim().isEmpty) {
      shopName = 'หลานนายร้อย';
    }
    address = p.getString('address') ?? address;
    logoPath = p.getString('logoPath') ?? logoPath;
    phone = p.getString('phone') ?? phone;
    footer = p.getString('footer') ?? footer;
    promptPayId = p.getString('promptPayId') ?? promptPayId;
    printerType =
        PrinterType.values[(p.getInt('printerType') ?? 0).clamp(
          0,
          PrinterType.values.length - 1,
        )];
    lanIp = p.getString('lanIp') ?? lanIp;
    lanPort = p.getInt('lanPort') ?? lanPort;
    btMac = p.getString('btMac') ?? btMac;
    btName = p.getString('btName') ?? btName;
    usbIdentifier = p.getString('usbIdentifier') ?? usbIdentifier;
    usbName = p.getString('usbName') ?? usbName;
    btBle = p.getBool('btBle') ?? btBle;
    bleServiceUuid = p.getString('bleServiceUuid') ?? bleServiceUuid;
    bleWriteUuid = p.getString('bleWriteUuid') ?? bleWriteUuid;
    escPosConfirmed = p.getBool('escPosConfirmed') ?? escPosConfirmed;
    cutterSupported = p.getBool('cutterSupported') ?? cutterSupported;
    drawerSupported = p.getBool('drawerSupported') ?? drawerSupported;
    drawerPin5 = p.getBool('drawerPin5') ?? drawerPin5;
    printerModel = p.getString('printerModel') ?? printerModel;
    paperMm = p.getInt('paperMm') ?? paperMm;
    autoPrint = p.getBool('autoPrint') ?? autoPrint;
    openDrawerOnCash = p.getBool('openDrawerOnCash') ?? openDrawerOnCash;
  }

  /// คืนค่าโรงงาน: ล้างค่าที่บันทึกไว้ทั้งหมด แล้วกลับไปใช้ค่าเริ่มต้น
  Future<void> resetToDefaults() async {
    final p = await _prefs();
    await p.clear();
    shopName = 'หลานนายร้อย';
    logoPath = '';
    address = '';
    phone = '';
    footer = 'ขอบคุณที่อุดหนุนค่ะ';
    promptPayId = '';
    printerType = PrinterType.none;
    lanIp = '';
    lanPort = 9100;
    btMac = '';
    btName = '';
    usbIdentifier = '';
    usbName = '';
    btBle = false;
    bleServiceUuid = '';
    bleWriteUuid = '';
    escPosConfirmed = false;
    cutterSupported = false;
    drawerSupported = false;
    drawerPin5 = false;
    printerModel = '';
    paperMm = 58;
    autoPrint = true;
    openDrawerOnCash = true;
    await save();
  }

  Future<void> save() async {
    final p = await _prefs();
    await p.setString('shopName', shopName);
    await p.setString('logoPath', logoPath);
    await p.setString('address', address);
    await p.setString('phone', phone);
    await p.setString('footer', footer);
    await p.setString('promptPayId', promptPayId);
    await p.setInt('printerType', printerType.index);
    await p.setString('lanIp', lanIp);
    await p.setInt('lanPort', lanPort);
    await p.setString('btMac', btMac);
    await p.setString('btName', btName);
    await p.setString('usbIdentifier', usbIdentifier);
    await p.setString('usbName', usbName);
    await p.setBool('btBle', btBle);
    await p.setString('bleServiceUuid', bleServiceUuid);
    await p.setString('bleWriteUuid', bleWriteUuid);
    await p.setBool('escPosConfirmed', escPosConfirmed);
    await p.setBool('cutterSupported', cutterSupported);
    await p.setBool('drawerSupported', drawerSupported);
    await p.setBool('drawerPin5', drawerPin5);
    await p.setString('printerModel', printerModel);
    await p.setInt('paperMm', paperMm);
    await p.setBool('autoPrint', autoPrint);
    await p.setBool('openDrawerOnCash', openDrawerOnCash);
    notifyListeners();
  }
}
