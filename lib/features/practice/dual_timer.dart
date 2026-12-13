import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

String formatClock(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  return '${(s ~/ 60).toString().padLeft(2, '0')}:'
      '${(s % 60).toString().padLeft(2, '0')}';
}

/// Which clock is large: count-up (true) or countdown (false). Remembered on
/// the device.
final countUpPrimaryProvider = NotifierProvider<CountUpPrimaryNotifier, bool>(
  CountUpPrimaryNotifier.new,
);

class CountUpPrimaryNotifier extends Notifier<bool> {
  static const _key = 'timer_count_up_primary';

  @override
  bool build() {
    SharedPreferences.getInstance().then((p) {
      final v = p.getBool(_key);
      if (v != null) state = v;
    });
    return false;
  }

  void set(bool value) {
    state = value;
    SharedPreferences.getInstance().then((p) => p.setBool(_key, value));
  }
}

/// Count-up and countdown run together. The one the user taps becomes the
/// big ring; the other shrinks to a quiet pill under it.
class DualTimer extends ConsumerWidget {
  const DualTimer({
    super.key,
    required this.elapsedSeconds,
    required this.totalSeconds,
    required this.statusText,
    this.highlightStatus = false,
  });

  final int elapsedSeconds;
  final int totalSeconds;
  final String statusText;
  final bool highlightStatus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final countUpBig = ref.watch(countUpPrimaryProvider);
    final remaining = (totalSeconds - elapsedSeconds).clamp(0, totalSeconds);
    final elapsed = elapsedSeconds.clamp(0, totalSeconds);
    final total = totalSeconds <= 0 ? 1 : totalSeconds;

    final bigText = formatClock(countUpBig ? elapsed : remaining);
    final bigLabel = countUpBig ? 'Geçen süre' : 'Kalan süre';
    final smallText = formatClock(countUpBig ? remaining : elapsed);
    final smallLabel = countUpBig ? 'Kalan' : 'Geçen';
    final progress = countUpBig ? elapsed / total : remaining / total;

    const tabular = [FontFeature.tabularFigures()];

    return Column(
      children: [
        GestureDetector(
          onTap: () => ref.read(countUpPrimaryProvider.notifier).set(!countUpBig),
          child: SizedBox(
            width: 220,
            height: 220,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 220,
                  height: 220,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: progress),
                    duration: const Duration(milliseconds: 400),
                    builder: (context, value, _) => CircularProgressIndicator(
                      value: value,
                      strokeWidth: 12,
                      backgroundColor: colorScheme.surfaceContainerHighest,
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: ScaleTransition(scale: anim, child: child),
                  ),
                  child: Column(
                    key: ValueKey(countUpBig),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        bigLabel,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        bigText,
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontFeatures: tabular,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        statusText,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: highlightStatus
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                          fontWeight: highlightStatus
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Tooltip(
          message: 'Büyütmek için dokun',
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () =>
                ref.read(countUpPrimaryProvider.notifier).set(!countUpBig),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                border: Border.all(color: colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    countUpBig ? Icons.hourglass_bottom : Icons.timer_outlined,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '$smallLabel $smallText',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: tabular,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.swap_vert,
                    size: 14,
                    color: colorScheme.outline,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
