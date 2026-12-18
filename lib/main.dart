import 'lan.dart';
import 'lan_screen.dart';

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'database.dart';
import 'history_screen.dart';
import 'categories_screen.dart';
import 'reports_screen.dart';
import 'pos_state.dart';
import 'printer_service.dart';
import 'products_screen.dart';
import 'sell_screen.dart';
import 'settings_screen.dart';
import 'settings_service.dart';
import 'splash_screen.dart';
import 'theme.dart';
import 'update_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exception}');
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: Colors.white,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(
            child: Text(
              'เกิดข้อผิดพลาดในการโหลดหน้าจอ:\n${details.exceptionAsString()}',
              style: const TextStyle(color: Colors.red, fontSize: 14),
            ),
          ),
        ),
      ),
    );
  };

  // ทดสอบบน Windows/Linux ได้ (Android ใช้ sqflite ปกติ)
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
    try {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    } catch (e) {
      debugPrint('sqfliteFfiInit error: $e');
    }
  }

  try {
    await initializeDateFormatting('th');
  } catch (e) {
    debugPrint('initializeDateFormatting error: $e');
  }

  final settings = SettingsService();
  try {
    await settings.load();
  } catch (e) {
    debugPrint('settings.load error: $e');
  }

  // POS ต้องเปิดจอค้างไว้
  try {
    WakelockPlus.enable();
  } catch (e) {
    debugPrint('WakelockPlus error: $e');
  }

  try {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  } catch (e) {
    debugPrint('SystemUiMode error: $e');
  }

  try {
    lan.settings = settings;
    await lan.init();
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text('เปิดฐานข้อมูลไม่ได้ ห้ามล้างข้อมูลหรือถอนการติดตั้ง'),
          ),
        ),
      ),
    );
    return;
  }
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        Provider(create: (_) => PrinterService(settings)),
        ChangeNotifierProvider(create: (_) => PosState()),
      ],
      child: const NayRoyApp(),
    ),
  );
}

class NayRoyApp extends StatelessWidget {
  const NayRoyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NayRoy POS',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: SplashScreen(
        init: () async {
          await AppDatabase.instance.searchProducts('', limit: 1);
        },
        next: const HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        if (!const bool.fromEnvironment('LAN_TRIAL'))
          UpdateService.checkAndPrompt(context);
      }
    });
  }

  static const _pages = <Widget>[
    SellScreen(),
    ProductsScreen(),
    CategoriesScreen(),
    ReportsScreen(),
    HistoryScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final cartCount = context.select<PosState, int>((p) => p.count);
    return Scaffold(
      body: ValueListenableBuilder<bool>(
        valueListenable: lan.locked,
        builder: (context, locked, child) =>
            AbsorbPointer(absorbing: locked, child: child),
        child: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              labelType: NavigationRailLabelType.all,
              onDestinationSelected: (i) {
                if (lan.client && (i == 1 || i == 2)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('จัดการสินค้าและหมวดหมู่ที่เครื่องหลัก'),
                    ),
                  );
                  return;
                }
                setState(() => _index = i);
              },
              leading: ListenableBuilder(
                listenable: lan,
                builder: (ctx, _) => IconButton(
                  tooltip: 'ซิงก์ Wi-Fi',
                  onPressed: () async {
                    if (_index != 5) setState(() => _index = 5);
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const LanScreen()),
                    );
                  },
                  icon: Icon(
                    Icons.wifi,
                    color: lan.client
                        ? (lan.online ? Colors.green : Colors.red)
                        : lan.server != null
                        ? Colors.green
                        : null,
                  ),
                ),
              ),
              destinations: [
                NavigationRailDestination(
                  icon: Badge(
                    isLabelVisible: cartCount > 0,
                    label: Text('$cartCount'),
                    child: const Icon(Icons.point_of_sale),
                  ),
                  label: const Text('ขาย'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.inventory_2),
                  label: Text('สินค้า'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.category),
                  label: Text('หมวดหมู่'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.analytics_outlined),
                  label: Text('ยอดขาย'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.receipt_long),
                  label: Text('ประวัติ'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.settings),
                  label: Text('ตั้งค่า'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            // ไม่ใช้ IndexedStack เพื่อให้ตัวดักสแกนทำงานเฉพาะหน้า "ขาย"
            Expanded(child: _pages[_index]),
          ],
        ),
      ),
    );
  }
}
