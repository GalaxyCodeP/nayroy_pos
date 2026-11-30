import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PrinterType { none, lan, bluetooth, usb }

class SettingsService extends ChangeNotifier {
  late SharedPreferences _p;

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
    _p = await SharedPreferences.getInstance();
    shopName = _p.getString('shopName') ?? shopName;
    // ชื่อเริ่มต้นเดิมที่เคยบันทึกไว้ -> เปลี่ยนเป็นชื่อร้านใหม่
    if (shopName == 'ร้านของฉัน' || shopName.trim().isEmpty) {
      shopName = 'หลานนายร้อย';
    }
    address = _p.getString('address') ?? address;
    logoPath = _p.getString('logoPath') ?? logoPath;
    phone = _p.getString('phone') ?? phone;
    footer = _p.getString('footer') ?? footer;
    promptPayId = _p.getString('promptPayId') ?? promptPayId;
    printerType =
        PrinterType.values[(_p.getInt('printerType') ?? 0).clamp(
          0,
          PrinterType.values.length - 1,
        )];
    lanIp = _p.getString('lanIp') ?? lanIp;
    lanPort = _p.getInt('lanPort') ?? lanPort;
    btMac = _p.getString('btMac') ?? btMac;
    btName = _p.getString('btName') ?? btName;
    usbIdentifier = _p.getString('usbIdentifier') ?? usbIdentifier;
    usbName = _p.getString('usbName') ?? usbName;
    btBle = _p.getBool('btBle') ?? btBle;
    bleServiceUuid = _p.getString('bleServiceUuid') ?? bleServiceUuid;
    bleWriteUuid = _p.getString('bleWriteUuid') ?? bleWriteUuid;
    escPosConfirmed = _p.getBool('escPosConfirmed') ?? escPosConfirmed;
    cutterSupported = _p.getBool('cutterSupported') ?? cutterSupported;
    drawerSupported = _p.getBool('drawerSupported') ?? drawerSupported;
    drawerPin5 = _p.getBool('drawerPin5') ?? drawerPin5;
    printerModel = _p.getString('printerModel') ?? printerModel;
    paperMm = _p.getInt('paperMm') ?? paperMm;
    autoPrint = _p.getBool('autoPrint') ?? autoPrint;
    openDrawerOnCash = _p.getBool('openDrawerOnCash') ?? openDrawerOnCash;
  }

  /// คืนค่าโรงงาน: ล้างค่าที่บันทึกไว้ทั้งหมด แล้วกลับไปใช้ค่าเริ่มต้น
  Future<void> resetToDefaults() async {
    await _p.clear();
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
    await _p.setString('shopName', shopName);
    await _p.setString('logoPath', logoPath);
    await _p.setString('address', address);
    await _p.setString('phone', phone);
    await _p.setString('footer', footer);
    await _p.setString('promptPayId', promptPayId);
    await _p.setInt('printerType', printerType.index);
    await _p.setString('lanIp', lanIp);
    await _p.setInt('lanPort', lanPort);
    await _p.setString('btMac', btMac);
    await _p.setString('btName', btName);
    await _p.setString('usbIdentifier', usbIdentifier);
    await _p.setString('usbName', usbName);
    await _p.setBool('btBle', btBle);
    await _p.setString('bleServiceUuid', bleServiceUuid);
    await _p.setString('bleWriteUuid', bleWriteUuid);
    await _p.setBool('escPosConfirmed', escPosConfirmed);
    await _p.setBool('cutterSupported', cutterSupported);
    await _p.setBool('drawerSupported', drawerSupported);
    await _p.setBool('drawerPin5', drawerPin5);
    await _p.setString('printerModel', printerModel);
    await _p.setInt('paperMm', paperMm);
    await _p.setBool('autoPrint', autoPrint);
    await _p.setBool('openDrawerOnCash', openDrawerOnCash);
    notifyListeners();
  }
}
