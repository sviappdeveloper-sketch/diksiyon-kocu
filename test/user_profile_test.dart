import 'package:diksiyon_kocu/core/data/models/user_profile.dart';
import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserProfile & UserRepository initial data', () {
    test('buildInitialUserData sets ARCHITECTURE §7 defaults', () {
      final createdAt = DateTime.utc(2026, 12, 10);
      final data = UserRepository.buildInitialUserData(
        uid: 'uid-1',
        displayName: 'Ayşe Yılmaz',
        photoUrl: 'https://example.com/avatar.png',
        createdAt: createdAt,
      );

      expect(data['displayName'], 'Ayşe Yılmaz');
      expect(data['photoUrl'], 'https://example.com/avatar.png');
      expect(data['createdAt'], createdAt);
      expect(data['level'], 1);
      expect(data['levelScore'], 0.0);
      expect(data['weaknesses'], isEmpty);
      expect(data['streak'], 0);
      expect(data['lastPracticeDate'], '');
      expect(data['placementDone'], isFalse);
      expect(data['minutesPerDay'], 15);
      expect(data['dailyAi'], {'date': '', 'count': 0});
    });

    test('UserProfile.fromJson parses valid payload and falls back safely', () {
      final parsed = UserProfile.fromJson('uid-2', {
        'displayName': 'Mehmet Demir',
        'photoUrl': null,
        'createdAt': '2026-12-10T10:00:00.000Z',
        'level': 3,
        'levelScore': 68.5,
        'weaknesses': ['vurgu', 'durak'],
        'streak': 5,
        'lastPracticeDate': '2026-12-10',
        'placementDone': true,
        'minutesPerDay': 20,
        'dailyAi': {'date': '2026-12-10', 'count': 4},
      });

      expect(parsed.uid, 'uid-2');
      expect(parsed.displayName, 'Mehmet Demir');
      expect(parsed.level, 3);
      expect(parsed.levelScore, 68.5);
      expect(parsed.weaknesses, ['vurgu', 'durak']);
      expect(parsed.streak, 5);
      expect(parsed.lastPracticeDate, '2026-12-10');
      expect(parsed.placementDone, isTrue);
      expect(parsed.minutesPerDay, 20);
      expect(parsed.dailyAi.date, '2026-12-10');
      expect(parsed.dailyAi.count, 4);

      final fallback = UserProfile.fromJson('uid-3', const {});
      expect(fallback.level, 1);
      expect(fallback.levelScore, 0.0);
      expect(fallback.weaknesses, isEmpty);
      expect(fallback.streak, 0);
      expect(fallback.placementDone, isFalse);
      expect(fallback.minutesPerDay, 15);
      expect(fallback.dailyAi.date, '');
      expect(fallback.dailyAi.count, 0);
    });
  });
}
