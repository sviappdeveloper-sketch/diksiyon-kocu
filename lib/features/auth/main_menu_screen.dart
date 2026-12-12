import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'account_service.dart';
import 'auth_service.dart';

/// Ana menü for signed-out users: guest tour, Apple / Google sign-in and
/// e-mail membership.
class MainMenuScreen extends ConsumerStatefulWidget {
  const MainMenuScreen({super.key});

  /// Sign in with Apple is offered on Apple platforms (App Store 4.8).
  static bool get showApple =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  ConsumerState<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends ConsumerState<MainMenuScreen> {
  static const Color _navyTop = Color(0xFF13315C);
  static const Color _navy = Color(0xFF0B2545);
  static const Color _gold = Color(0xFFF5C542);

  String? _busy; // 'google' | 'apple'
  String? _errorMessage;

  Future<void> _run(String id, Future<void> Function() action) async {
    if (_busy != null) return;
    setState(() {
      _busy = id;
      _errorMessage = null;
    });
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Giriş sırasında beklenmeyen bir hata oluştu. Lütfen tekrar deneyin.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _busy != null;

    ButtonStyle pill(Color bg, Color fg) => FilledButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      disabledBackgroundColor: bg.withValues(alpha: 0.6),
      minimumSize: const Size.fromHeight(54),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
      textStyle: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );

    Widget spinner(Color color) => SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2, color: color),
    );

    return Scaffold(
      backgroundColor: _navy,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_navyTop, _navy],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(26),
                        child: Image.asset(
                          'assets/brand/app_icon_1024.png',
                          width: 104,
                          height: 104,
                          semanticLabel: 'Diksiyon Koçu logosu',
                          errorBuilder: (context, _, _) =>
                              const SizedBox(width: 104, height: 104),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'Diksiyon Koçu',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sesini bir spiker gibi kullanmayı öğren.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: _gold,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 32),
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE4E1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: Color(0xFF8B1A1A),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: const Color(0xFF8B1A1A),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (MainMenuScreen.showApple) ...[
                      FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () => _run('apple', () async {
                                await ref
                                    .read(accountServiceProvider)
                                    .signInWithApple();
                              }),
                        style: pill(Colors.black, Colors.white),
                        icon: _busy == 'apple'
                            ? spinner(Colors.white)
                            : const Icon(Icons.apple, size: 24),
                        label: const Text('Apple ile giriş yap'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () => _run('google', () async {
                              await ref
                                  .read(authServiceProvider)
                                  .signInWithGoogle();
                            }),
                      style: pill(Colors.white, _navy),
                      icon: _busy == 'google'
                          ? spinner(_navy)
                          : const _GoogleBadge(),
                      label: Text(
                        _busy == 'google'
                            ? 'Giriş yapılıyor...'
                            : 'Google ile giriş yap',
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => context.push('/eposta?mod=kayit'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white70),
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(27),
                        ),
                      ),
                      icon: const Icon(Icons.mail_outline),
                      label: const Text('E-posta ile üye ol'),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => context.push('/eposta?mod=giris'),
                      style: TextButton.styleFrom(foregroundColor: _gold),
                      child: const Text(
                        'Zaten üye misin? E-posta ile giriş yap',
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Divider(color: Colors.white24),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      onPressed: busy ? null : () => context.push('/tur'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0x33F5C542),
                        foregroundColor: _gold,
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(27),
                        ),
                      ),
                      icon: const Icon(Icons.explore_outlined),
                      label: const Text('Gezinmek istiyorum'),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Üye olmadan programı ve kademeleri incele.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white60,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Devam ederek ',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white54,
                          ),
                        ),
                        _LegalLink(
                          label: 'Kullanım Koşulları',
                          onTap: () => context.push('/yasal/kosullar'),
                        ),
                        Text(
                          ' ve ',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white54,
                          ),
                        ),
                        _LegalLink(
                          label: 'Gizlilik Politikası',
                          onTap: () => context.push('/yasal/gizlilik'),
                        ),
                        Text(
                          '\'nı kabul edersin.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white54,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Svi App Developer',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white38,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LegalLink extends StatelessWidget {
  const _LegalLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Colors.white,
            decoration: TextDecoration.underline,
            decorationColor: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _GoogleBadge extends StatelessWidget {
  const _GoogleBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF0B2545), width: 1.5),
      ),
      child: const Text(
        'G',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 14,
          color: Color(0xFF0B2545),
        ),
      ),
    );
  }
}
