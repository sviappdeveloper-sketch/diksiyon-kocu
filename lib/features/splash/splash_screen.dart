import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';

/// Animated SVI App intro shown on every cold start.
///
/// Uses one finite timeline (no repeating animations), then moves on to the
/// app; the router decides between the main menu and the signed-in flow.
/// A tap skips the intro.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.next = '/bugun'});

  final String next;

  /// Logo tam görünür halde yaklaşık 3 saniye ekranda kalır.
  static const Duration duration = Duration(milliseconds: 5000);
  static const String sviLogoAsset = 'assets/brand/svi_app_logo.png';

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Color _navyTop = Color(0xFF13315C);
  static const Color _navy = Color(0xFF0B2545);
  static const Color _deep = Color(0xFF06162B);
  static const Color _gold = Color(0xFFF5C542);

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: SplashScreen.duration,
  );
  bool _left = false;

  Animation<double> _interval(
    double begin,
    double end, [
    Curve curve = Curves.easeOut,
  ]) {
    return CurvedAnimation(
      parent: _c,
      curve: Interval(begin, end, curve: curve),
    );
  }

  // Giriş animasyonu ilk ~1,6 sn'de biter; logo ~3 sn sabit kalır,
  // son 0,35 sn'de solar.
  late final _glow = _interval(0.0, 0.3);
  late final _logoScale = _interval(0.05, 0.33, Curves.elasticOut);
  late final _logoFade = _interval(0.05, 0.2);
  late final _sweep = _interval(0.28, 0.48, Curves.easeInOut);
  late final _word = _interval(0.3, 0.5, Curves.easeOutCubic);
  late final _sub = _interval(0.4, 0.6, Curves.easeOutCubic);
  late final _out = _interval(0.93, 1.0, Curves.easeIn);

  /// Animasyon bitti ama oturum/profil henüz yükleniyor: bekle ki üye
  /// Bugün → Başlangıç → Bugün gibi ekranların hızla geçişini görmesin.
  bool _waitingForSession = false;

  bool get _sessionReady {
    final auth = ref.read(authStateProvider);
    if (auth.isLoading || !auth.hasValue) return false;
    if (auth.value == null) return true;
    final profile = ref.read(currentUserProfileProvider);
    return !profile.isLoading && profile.hasValue;
  }

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed) _leave();
    });
    _c.forward();
  }

  void _leave() {
    if (_left || !mounted) return;
    if (!_sessionReady) {
      // En fazla 6 sn daha bekle; ağ yoksa yönlendirici karar verir.
      if (!_waitingForSession) {
        setState(() => _waitingForSession = true);
        Future<void>.delayed(const Duration(seconds: 6), _go);
      }
      return;
    }
    _go();
  }

  void _go() {
    if (_left || !mounted) return;
    _left = true;
    context.go(widget.next);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_waitingForSession) {
      ref.watch(authStateProvider);
      ref.watch(currentUserProfileProvider);
      if (_sessionReady) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _go());
      }
    }
    return Semantics(
      label: 'SVI App, Diksiyon Koçu açılıyor',
      button: true,
      onTap: _leave,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _leave,
        child: Scaffold(
          backgroundColor: _deep,
          body: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final t = _c.value;
              return Opacity(
                opacity: _waitingForSession ? 1 : 1 - _out.value,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Background: deep navy with a growing radial light.
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          radius: 0.6 + 0.8 * _glow.value,
                          colors: const [_navyTop, _navy, _deep],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                    ),
                    // Sound-wave rings expanding from the logo.
                    CustomPaint(painter: _RingsPainter(progress: t)),
                    SafeArea(
                      child: Column(
                        children: [
                          const Spacer(flex: 3),
                          Opacity(
                            opacity: _logoFade.value,
                            child: Transform.scale(
                              scale: 0.55 + 0.45 * _logoScale.value,
                              child: _ShineMask(
                                progress: _sweep.value,
                                child: const _SviMark(size: 132),
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                          Opacity(
                            opacity: _word.value,
                            child: Text(
                              'SVI APP',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 4 + 18 * (1 - _word.value),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Opacity(
                            opacity: _word.value,
                            child: Container(
                              height: 2,
                              width: 140 * _word.value,
                              color: _gold,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Opacity(
                            opacity: _sub.value,
                            child: Transform.translate(
                              offset: Offset(0, 16 * (1 - _sub.value)),
                              child: const Text(
                                'Diksiyon Koçu',
                                style: TextStyle(
                                  color: _gold,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          Opacity(
                            opacity: _sub.value,
                            child: _Equalizer(progress: t),
                          ),
                          const Spacer(flex: 4),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// SVI App logo: the bundled PNG when present, otherwise a drawn monogram.
class _SviMark extends StatelessWidget {
  const _SviMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.24),
        boxShadow: const [
          BoxShadow(color: Color(0x66F5C542), blurRadius: 40, spreadRadius: 2),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        child: Image.asset(
          SplashScreen.sviLogoAsset,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, _, _) => Image.asset(
            'assets/brand/app_icon_1024.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (context, _, _) => _Monogram(size: size),
          ),
        ),
      ),
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF13315C), Color(0xFF0B2545)],
        ),
      ),
      child: Text(
        'SVI',
        style: TextStyle(
          color: const Color(0xFFF5C542),
          fontSize: size * 0.32,
          fontWeight: FontWeight.w900,
          letterSpacing: 2,
        ),
      ),
    );
  }
}

/// Moves a diagonal highlight across [child].
class _ShineMask extends StatelessWidget {
  const _ShineMask({required this.progress, required this.child});

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (progress <= 0 || progress >= 1) return child;
    final center = -0.6 + 2.2 * progress;
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: const [Color(0x00FFFFFF), Color(0x88FFFFFF), Color(0x00FFFFFF)],
        stops: [
          (center - 0.15).clamp(0.0, 1.0),
          center.clamp(0.0, 1.0),
          (center + 0.15).clamp(0.0, 1.0),
        ],
      ).createShader(rect),
      child: child,
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.36);
    final maxR = size.longestSide * 0.55;
    for (var i = 0; i < 3; i++) {
      final start = 0.12 + i * 0.12;
      final local = ((progress - start) / 0.55).clamp(0.0, 1.0);
      if (local <= 0 || local >= 1) continue;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0xFFF5C542).withValues(alpha: 0.45 * (1 - local));
      canvas.drawCircle(
        center,
        70 + maxR * Curves.easeOut.transform(local),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.progress != progress;
}

class _Equalizer extends StatelessWidget {
  const _Equalizer({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 7; i++)
            Container(
              width: 4,
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              height:
                  6 +
                  20 *
                      (0.5 + 0.5 * math.sin(progress * math.pi * 10 + i * 0.9))
                          .abs(),
              decoration: BoxDecoration(
                color: const Color(0xFFF5C542),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}
