import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'settings_service.dart';
import 'theme.dart';

/// หน้าต้อนรับ + Loading ก่อนเข้าแอพ
class SplashScreen extends StatefulWidget {
  final Future<void> Function() init;
  final Widget next;
  const SplashScreen({super.key, required this.init, required this.next});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500))
    ..forward();
  late final AnimationController _progress = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2800));
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat(reverse: true);

  late final Animation<double> _logoScale =
      CurvedAnimation(parent: _intro, curve: const Interval(0, 0.6, curve: Curves.elasticOut));
  late final Animation<double> _textFade =
      CurvedAnimation(parent: _intro, curve: const Interval(0.4, 1, curve: Curves.easeOut));
  late final Animation<Offset> _textSlide = Tween(
          begin: const Offset(0, 0.35), end: Offset.zero)
      .animate(CurvedAnimation(
          parent: _intro, curve: const Interval(0.4, 1, curve: Curves.easeOutCubic)));
  late final Animation<double> _bar =
      CurvedAnimation(parent: _progress, curve: Curves.easeInOut);

  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    _progress.forward();
    try {
      await Future.wait([
        widget.init().timeout(const Duration(seconds: 3), onTimeout: () {
          debugPrint('widget.init() timed out after 3 seconds');
        }),
        Future<void>.delayed(const Duration(milliseconds: 1500)),
      ]);
    } catch (e, st) {
      debugPrint('SplashScreen init error: $e\n$st');
    }
    if (!mounted) return;
    setState(() => _ready = true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, _, _) => widget.next,
      transitionsBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  void dispose() {
    _intro.dispose();
    _progress.dispose();
    _pulse.dispose();
    super.dispose();
  }

  String _statusText(double v) {
    if (_ready) return 'พร้อมใช้งานแล้ว';
    if (v < 0.35) return 'กำลังเตรียมระบบ...';
    if (v < 0.7) return 'กำลังโหลดข้อมูลสินค้า...';
    return 'เกือบเสร็จแล้ว...';
  }

  @override
  Widget build(BuildContext context) {
    final shop = context.read<SettingsService>().shopName;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF81C784), kGreen, kGreenDark],
          ),
        ),
        child: Stack(children: [
          const Positioned(top: -90, left: -70, child: _Bubble(300, 0.08)),
          const Positioned(bottom: -120, right: -90, child: _Bubble(380, 0.07)),
          const Positioned(top: 140, right: 90, child: _Bubble(90, 0.10)),
          const Positioned(bottom: 120, left: 110, child: _Bubble(60, 0.10)),
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // โลโก้ + วงกลมเรืองแสงเต้นเบา ๆ
              SizedBox(
                width: 220,
                height: 220,
                child: Stack(alignment: Alignment.center, children: [
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, _) => Container(
                      width: 160 + 50 * _pulse.value,
                      height: 160 + 50 * _pulse.value,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.20 - 0.12 * _pulse.value),
                      ),
                    ),
                  ),
                  ScaleTransition(
                    scale: _logoScale,
                    child: Container(
                      width: 128,
                      height: 128,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 24,
                              offset: Offset(0, 10)),
                        ],
                      ),
                      child: const Icon(Icons.storefront_rounded,
                          size: 72, color: kGreenDark),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              FadeTransition(
                opacity: _textFade,
                child: SlideTransition(
                  position: _textSlide,
                  child: Column(children: [
                    const Text('ยินดีต้อนรับ',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 24,
                            letterSpacing: 1,
                            fontWeight: FontWeight.w500)),
                    const SizedBox(height: 6),
                    Text(shop,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 44,
                            height: 1.3,
                            fontWeight: FontWeight.bold,
                            shadows: [
                              Shadow(
                                  color: Color(0x40000000),
                                  blurRadius: 12,
                                  offset: Offset(0, 3)),
                            ])),
                  ]),
                ),
              ),
              const SizedBox(height: 48),
              // แถบโหลด
              AnimatedBuilder(
                animation: _bar,
                builder: (_, _) => SizedBox(
                  width: 280,
                  child: Column(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: _ready ? 1 : _bar.value,
                        minHeight: 8,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation(Colors.white),
                      ),
                    ),
                    const SizedBox(height: 14),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(_statusText(_bar.value),
                          key: ValueKey(_statusText(_bar.value)),
                          style: const TextStyle(color: Colors.white, fontSize: 16)),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
          const Positioned(
            bottom: 24,
            left: 0,
            right: 0,
            child: Text('NayRoy POS  •  ระบบขายหน้าร้าน',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 13)),
          ),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final double size;
  final double alpha;
  const _Bubble(this.size, this.alpha);

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)),
      );
}
