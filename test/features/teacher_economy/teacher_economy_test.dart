import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/teacher_economy/teacher_economy_models.dart';
import 'package:learntz/features/teacher_economy/teacher_economy_providers.dart';
import 'package:learntz/features/teacher_economy/teacher_economy_repository.dart';
import 'package:learntz/features/teacher_economy/teacher_economy_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('formatMinorCurrency', () {
    test('formats TZS minor units cleanly without silent conversion', () {
      expect(formatMinorCurrency(150000, 'TZS'), 'TZS 1,500');
      expect(formatMinorCurrency(300000, 'TZS'), 'TZS 3,000');
      expect(formatMinorCurrency(15050, 'KES'), 'KES 150.50');
      expect(formatMinorCurrency(-150000, 'TZS'), '-TZS 1,500');
    });
  });

  group('TeacherEconomyDashboard model', () {
    test('parses wallet, lessons, referrals, transactions, withdrawals, statements', () {
      final dashboard = TeacherEconomyDashboard.fromJson({
        'country_code': 'TZ',
        'currency': 'TZS',
        'verification_status': 'verified',
        'referral_code': 'LTZABC1234',
        'wallet': {
          'pending_minor': 50000,
          'available_minor': 330000,
          'withdrawn_minor': 100000,
          'lesson_earnings_lifetime_minor': 180000,
          'referral_earnings_lifetime_minor': 150000,
        },
        'monetized_lessons': [
          {
            'lesson_id': 'l-1',
            'title': 'Fractions Standard 4',
            'is_published': true,
            'role_label': 'primary_author',
            'share_bps': 6000,
            'validated_events': 42,
            'total_weight': 38.5,
            'lifetime_earned_minor': 180000,
          },
        ],
        'referrals': [
          {
            'relationship_id': 'r-1',
            'referred_user_id': '11111111-2222-3333-4444-555555555555',
            'created_at': '2026-12-20T10:00:00Z',
            'conversion_status': 'credited',
            'reward_amount_minor': 150000,
            'currency': 'TZS',
          },
        ],
        'transactions': [
          {
            'id': 't-1',
            'category': 'referral_reward',
            'direction': 'credit',
            'amount_minor': 150000,
            'currency': 'TZS',
            'description': 'Direct referral reward',
            'created_at': '2026-12-20T10:05:00Z',
          },
        ],
        'withdrawals': const [],
        'statements': [
          {
            'period_id': 'p-1',
            'period_month': '2026-12-01',
            'currency': 'TZS',
            'status': 'settled',
            'teacher_allocated_minor': 180000,
          },
        ],
      });

      expect(dashboard.referralCode, 'LTZABC1234');
      expect(dashboard.wallet.totalLifetimeMinor, 330000);
      expect(dashboard.monetizedLessons.single.sharePercent, 60.0);
      expect(dashboard.referrals.single.rewardAmountMinor, 150000);
      expect(dashboard.statements.single.status, 'settled');
    });
  });

  group('TeacherEconomyScreen widget', () {
    testWidgets('renders all 10 navigation tabs and navigates between them', (
      tester,
    ) async {
      final sample = TeacherEconomyDashboard.fromJson({
        'country_code': 'TZ',
        'currency': 'TZS',
        'verification_status': 'verified',
        'referral_code': 'LTZTEST99',
        'wallet': {
          'pending_minor': 0,
          'available_minor': 150000,
          'withdrawn_minor': 0,
          'lesson_earnings_lifetime_minor': 0,
          'referral_earnings_lifetime_minor': 150000,
        },
        'monetized_lessons': const [],
        'referrals': const [],
        'transactions': const [],
        'withdrawals': const [],
        'statements': const [],
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            teacherEconomyDashboardProvider.overrideWith((ref) async => sample),
          ],
          child: const MaterialApp(home: TeacherEconomyScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Teacher Economy & Referrals'), findsOneWidget);
      expect(find.text('TZS 1,500'), findsWidgets);

      for (final section in TeacherEconomySection.values) {
        expect(find.text(section.label), findsOneWidget);
      }

      await tester.ensureVisible(find.text('Referral Centre'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Referral Centre'));
      await tester.pumpAndSettle();
      expect(find.text('Code: LTZTEST99'), findsOneWidget);
    });

    testWidgets(
      'withdrawal dialog validates inputs and formats RPC errors cleanly',
      (tester) async {
        final fakeRepo = _FakeTeacherEconomyRepository();
        final sample = TeacherEconomyDashboard.fromJson({
          'country_code': 'TZ',
          'currency': 'TZS',
          'verification_status': 'verified',
          'referral_code': 'LTZTEST99',
          'wallet': {
            'pending_minor': 0,
            'available_minor': 150000,
            'withdrawn_minor': 0,
            'lesson_earnings_lifetime_minor': 0,
            'referral_earnings_lifetime_minor': 150000,
          },
          'monetized_lessons': const [],
          'referrals': const [],
          'transactions': const [],
          'withdrawals': const [],
          'statements': const [],
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              teacherEconomyDashboardProvider.overrideWith((ref) async => sample),
              teacherEconomyRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: const MaterialApp(home: TeacherEconomyScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Request Withdrawal'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Request Withdrawal'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('New Withdrawal Request'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('New Withdrawal Request'));
        await tester.pumpAndSettle();

        // Invalid amount keeps dialog open with inline validation error.
        await tester.tap(find.text('Submit'));
        await tester.pumpAndSettle();
        expect(
          find.text('Enter a valid amount greater than 0.'),
          findsOneWidget,
        );
        expect(fakeRepo.withdrawalCalls, 0);

        // Enter valid amount but short destination -> stays open.
        await tester.enterText(find.byType(TextField).at(0), '500');
        await tester.enterText(find.byType(TextField).at(1), '12');
        await tester.tap(find.text('Submit'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Enter a valid payout destination (at least 4 characters).',
          ),
          findsOneWidget,
        );
        expect(fakeRepo.withdrawalCalls, 0);

        // Valid input submits once and surfaces friendly error when RPC fails.
        fakeRepo.throwOnWithdrawal = true;
        await tester.enterText(find.byType(TextField).at(1), '0712345678');
        await tester.tap(find.text('Submit'));
        await tester.pumpAndSettle();
        expect(fakeRepo.withdrawalCalls, 1);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.textContaining('PostgrestException'), findsNothing);
        expect(find.textContaining('42501'), findsNothing);
      },
    );
  });
}

class _FakeTeacherEconomyRepository extends Fake
    implements TeacherEconomyRepository {
  int withdrawalCalls = 0;
  bool throwOnWithdrawal = false;

  @override
  Future<Map<String, dynamic>> requestWithdrawal({
    required String currency,
    required int amountMinor,
    required String payoutMethod,
    required String payoutDestination,
  }) async {
    withdrawalCalls += 1;
    if (throwOnWithdrawal) {
      throw Exception('PostgrestException(message: permission denied, code: 42501)');
    }
    return {'status': 'requested'};
  }
}
