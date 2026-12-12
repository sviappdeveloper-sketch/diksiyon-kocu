import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/recorder_service.dart';
import '../auth/auth_service.dart';
import '../auth/profile_avatar_button.dart';
import 'onboarding_providers.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const List<int> _dailyOptions = [10, 15, 20, 30];

  final PageController _pageController = PageController();
  int _pageIndex = 0;
  bool _showDailyTimeStep = false;
  int _selectedMinutes = 15;
  bool _isSaving = false;
  MicrophonePermissionState? _micState;
  bool _aiConsent = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _requestMicPermission() async {
    final result = await ref
        .read(microphonePermissionProvider)
        .requestPermission();
    if (!mounted) return;
    setState(() {
      _micState = result;
    });
  }

  void _nextPage() {
    if (_pageIndex < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      setState(() {
        _showDailyTimeStep = true;
      });
    }
  }

  Future<void> _startPlacement() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
    });

    final user = ref.read(authStateProvider).value;
    if (user != null) {
      try {
        await ref.read(saveAiConsentProvider)(user.uid);
      } catch (error, stackTrace) {
        developer.log(
          'Failed to save AI consent during onboarding',
          name: 'OnboardingScreen',
          error: error,
          stackTrace: stackTrace,
        );
      }
      try {
        await ref.read(saveMinutesPerDayProvider)(user.uid, _selectedMinutes);
      } catch (error, stackTrace) {
        developer.log(
          'Failed to save minutesPerDay during onboarding',
          name: 'OnboardingScreen',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (!mounted) return;
    setState(() {
      _isSaving = false;
    });
    context.go('/seviye-testi');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_showDailyTimeStep) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Icon(Icons.schedule, size: 64, color: colorScheme.primary),
                const SizedBox(height: 20),
                Text(
                  'Günde ne kadar çalışabilirsin?',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Haftalık çalışma planını bu süreye göre hazırlayacağız.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final minutes in _dailyOptions)
                      ChoiceChip(
                        label: Text('$minutes dk'),
                        selected: _selectedMinutes == minutes,
                        onSelected: (_) {
                          setState(() {
                            _selectedMinutes = minutes;
                          });
                        },
                      ),
                  ],
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _isSaving ? null : _startPlacement,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_forward),
                  label: const Text('Seviye testine geç'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const Align(
              alignment: Alignment.centerRight,
              child: ProfileAvatarButton(),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() {
                    _pageIndex = index;
                  });
                },
                children: [
                  const _OnboardingPage(
                    icon: Icons.record_voice_over,
                    title: 'Diksiyon Koçu\'na Hoş Geldin',
                    description: 'Sesini bir haber spikeri gibi kullanmayı öğren. Yapay zekâ koçun telaffuz, vurgu, tonlama ve hızını dinleyip sana özel geri bildirim verir.',
                  ),
                  const _OnboardingPage(
                    icon: Icons.headphones,
                    title: 'En İyi Sonuç İçin',
                    description: 'Sessiz bir ortam ve kulaklık önerilir.\n\nBöylece sesindeki ince vurgular ve telaffuz ayrıntıları çok daha net değerlendirilir.',
                  ),
                  _OnboardingPage(
                    icon: Icons.mic,
                    title: 'Mikrofon İzni',
                    description: 'Alıştırmalarda sesini kaydedip değerlendirebilmek için mikrofon iznine ihtiyacımız var. Kayıtların cihazında saklanır; yalnızca puanlanırken yapay zekâya gönderilir.',
                    extra: Column(
                      children: [
                        const SizedBox(height: 20),
                        FilledButton.tonalIcon(
                          onPressed: _requestMicPermission,
                          icon: Icon(
                            _micState == MicrophonePermissionState.granted
                                ? Icons.check_circle
                                : Icons.mic_none,
                          ),
                          label: Text(
                            _micState == MicrophonePermissionState.granted
                                ? 'Mikrofon izni verildi'
                                : 'Mikrofon izni ver',
                          ),
                        ),
                        const SizedBox(height: 16),
                        CheckboxListTile(
                          value: _aiConsent,
                          onChanged: (v) =>
                              setState(() => _aiConsent = v ?? false),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Değerlendirme için kayıtlarımın yapay zekâ '
                            'hizmeti Google Gemini\'ye gönderilmesini kabul '
                            'ediyorum.',
                          ),
                          subtitle: GestureDetector(
                            onTap: () => context.push('/yasal/gizlilik'),
                            child: const Text(
                              'Gizlilik Politikası',
                              style: TextStyle(
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ),
                        if (_micState != null &&
                            _micState != MicrophonePermissionState.granted) ...[
                          const SizedBox(height: 10),
                          Text(
                            'İzni daha sonra ayarlardan da açabilirsin.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 3; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: _pageIndex == i ? 24 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _pageIndex == i
                                ? colorScheme.primary
                                : colorScheme.outlineVariant,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _pageIndex == 2 && !_aiConsent
                        ? null
                        : _nextPage,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: Text(_pageIndex == 2 ? 'Devam' : 'İleri'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({
    required this.icon,
    required this.title,
    required this.description,
    this.extra,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - 56).clamp(0, double.infinity),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 48,
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 28),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                description,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.55,
                ),
              ),
              ?extra,
            ],
          ),
        ),
      ),
    );
  }
}
