import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Encouraging lines sent as local notifications (no server, no data leaves
/// the device).
const motivationMessages = <String>[
  'Bugün 10 dakikan sesinin geleceğine yatırım. Hadi başlayalım!',
  'Her net söylenen kelime bir adım. Bugünün dersi seni bekliyor.',
  'Spikerler de bir gün ilk dersini aldı. Sen yoldasın, devam!',
  'Nefesin güçlendikçe sesin güçlenir. Kısa bir nefes çalışmasına ne dersin?',
  'Serini bozma! Bugün küçük bir pratik bile sayılır.',
  'Sesin senin imzan. Bugün onu biraz daha parlatalım.',
  'Dünkü kaydınla bugünkü kaydın arasındaki farkı duymaya hazır mısın?',
  'Bir tekerleme, üç tekrar, bir gülümseme. Hepsi bu kadar!',
  'İyi konuşmak bir yetenek değil, bir alışkanlık. Alışkanlığını besle.',
  'Bugün sadece bir alıştırma yap. Gerisi kendiliğinden gelir.',
  'Diksiyon kası da çalıştıkça gelişir. Isınma zamanı!',
  'Toplantıda, sunumda, sohbette… Daha net bir sen için 5 dakika ayır.',
  'Vurgu, tonlama, durak. Bugün hangisini parlatıyoruz?',
  'Harika gidiyorsun! Koçun bugünkü programını hazırladı.',
  'Sesini kaydet, dinle, düzelt. Gelişim tam olarak böyle görünür.',
  'Kendine söz ver: bugün bir paragrafı spiker gibi okuyacaksın.',
  'Küçük adımlar, büyük fark. Bugün hangi adımı atıyorsun?',
  'Sesin ne kadar net olursa sözün o kadar güçlü olur.',
  'Biraz nefes, biraz tekerleme, bolca özgüven. Hadi!',
  'Dünden daha iyi olmak için tek gereken bugünkü pratik.',
  'Kelimelerin sonunu yutma, hakkını ver! Bugün bunu çalışalım.',
  'Her gün biraz, her gün daha iyi. Seni bekliyoruz.',
  'Hazırsan mikrofon da hazır. Bugünkü dersine bir göz at.',
  'Gelişimin İlerleme sekmesinde seni bekliyor. Bir göz at!',
];

enum NotificationFrequency { once, twice, thrice }

extension NotificationFrequencyX on NotificationFrequency {
  int get perDay => index + 1;
  String get labelTr => switch (this) {
    NotificationFrequency.once => 'Günde 1',
    NotificationFrequency.twice => 'Günde 2',
    NotificationFrequency.thrice => 'Günde 3',
  };
}

class NotificationSettings {
  const NotificationSettings({
    required this.enabled,
    required this.frequency,
    required this.hour,
    required this.prompted,
  });

  const NotificationSettings.initial()
    : enabled = false,
      frequency = NotificationFrequency.twice,
      hour = 19,
      prompted = false;

  final bool enabled;
  final NotificationFrequency frequency;

  /// Main (evening) reminder hour, 0–23.
  final int hour;

  /// Whether the in-app opt-in card was answered (so it is not shown again).
  final bool prompted;

  /// Hours of the day the reminders fire, earliest first.
  List<int> get hours {
    final extra = switch (frequency) {
      NotificationFrequency.once => const <int>[],
      NotificationFrequency.twice => const [10],
      NotificationFrequency.thrice => const [9, 13],
    };
    final all = {...extra.where((h) => h < hour - 1), hour}.toList()..sort();
    return all;
  }

  NotificationSettings copyWith({
    bool? enabled,
    NotificationFrequency? frequency,
    int? hour,
    bool? prompted,
  }) => NotificationSettings(
    enabled: enabled ?? this.enabled,
    frequency: frequency ?? this.frequency,
    hour: hour ?? this.hour,
    prompted: prompted ?? this.prompted,
  );
}

/// Schedules the next [daysAhead] days of reminders. Re-run on every app
/// start, so as long as the app is opened now and then they keep coming.
class MotivationNotifications {
  MotivationNotifications._();

  static final instance = MotivationNotifications._();

  static const _channelId = 'motivasyon';
  static const _baseId = 7000;
  static const daysAhead = 14;
  static const _maxSlots = 3;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> _init() async {
    if (_initialized || !_supported) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Never ask on start; we ask only after the user opts in.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _initialized = true;
  }

  /// Shows the system permission prompt (Android 13+ / iOS). Returns whether
  /// notifications are allowed.
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    await _init();
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final granted = await android?.requestNotificationsPermission();
      return granted ?? await android?.areNotificationsEnabled() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  Future<void> cancelAll() async {
    if (!_supported) return;
    await _init();
    for (var i = 0; i < daysAhead * _maxSlots; i++) {
      await _plugin.cancel(id: _baseId + i);
    }
  }

  Future<void> reschedule(NotificationSettings settings) async {
    if (!_supported) return;
    await _init();
    await cancelAll();
    if (!settings.enabled) return;

    final now = tz.TZDateTime.now(tz.local);
    final messages = [...motivationMessages]..shuffle(Random(now.day));
    var slot = 0;
    var msg = 0;
    for (var day = 0; day < daysAhead; day++) {
      for (final hour in settings.hours) {
        final date = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + day,
          hour,
        );
        if (!date.isAfter(now)) continue;
        final body = messages[msg % messages.length];
        final details = NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            'Motivasyon hatırlatmaları',
            channelDescription: 'Günlük pratik için teşvik edici hatırlatmalar',
            styleInformation: BigTextStyleInformation(body),
          ),
          iOS: const DarwinNotificationDetails(),
        );
        try {
          await _plugin.zonedSchedule(
            id: _baseId + slot,
            title: 'Diksiyon Koçu',
            body: body,
            scheduledDate: date,
            notificationDetails: details,
            // Inexact: no exact-alarm permission needed (store friendly).
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        } catch (_) {
          // A device that refuses one schedule should not stop the rest.
        }
        slot++;
        msg++;
        if (slot >= daysAhead * _maxSlots) return;
      }
    }
  }
}

final notificationSettingsProvider =
    NotifierProvider<NotificationSettingsNotifier, NotificationSettings>(
      NotificationSettingsNotifier.new,
    );

class NotificationSettingsNotifier extends Notifier<NotificationSettings> {
  static const _kEnabled = 'notif_enabled';
  static const _kFrequency = 'notif_frequency';
  static const _kHour = 'notif_hour';
  static const _kPrompted = 'notif_prompted';

  @override
  NotificationSettings build() {
    _load();
    return const NotificationSettings.initial();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final loaded = NotificationSettings(
      enabled: prefs.getBool(_kEnabled) ?? false,
      frequency:
          NotificationFrequency.values[(prefs.getInt(_kFrequency) ?? 1).clamp(
            0,
            NotificationFrequency.values.length - 1,
          )],
      hour: (prefs.getInt(_kHour) ?? 19).clamp(0, 23),
      prompted: prefs.getBool(_kPrompted) ?? false,
    );
    state = loaded;
    if (loaded.enabled) {
      // Top up the schedule every time the app starts.
      await MotivationNotifications.instance.reschedule(loaded);
    }
  }

  Future<void> _save(NotificationSettings next) async {
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabled, next.enabled);
    await prefs.setInt(_kFrequency, next.frequency.index);
    await prefs.setInt(_kHour, next.hour);
    await prefs.setBool(_kPrompted, next.prompted);
    await MotivationNotifications.instance.reschedule(next);
  }

  /// Turns reminders on (asking for permission) or off. Returns false when
  /// the user denied the permission.
  Future<bool> setEnabled(bool enabled) async {
    if (enabled) {
      final granted = await MotivationNotifications.instance
          .requestPermission();
      if (!granted) {
        await _save(state.copyWith(enabled: false, prompted: true));
        return false;
      }
    }
    await _save(state.copyWith(enabled: enabled, prompted: true));
    return true;
  }

  Future<void> setFrequency(NotificationFrequency frequency) =>
      _save(state.copyWith(frequency: frequency));

  Future<void> setHour(int hour) => _save(state.copyWith(hour: hour));

  Future<void> dismissPrompt() => _save(state.copyWith(prompted: true));
}
