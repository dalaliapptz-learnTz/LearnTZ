import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/study_lock/learner_study_lock_screen.dart';
import 'package:learntz/features/study_lock/parent_study_lock_screen.dart';
import 'package:learntz/features/study_lock/study_lock_models.dart';
import 'package:learntz/features/study_lock/study_lock_providers.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const testCapUnsupported = StudyLockDeviceCapabilities(
    platform: 'android',
    androidSdkInt: 34,
    isDeviceOwner: false,
    hasUsageAccess: false,
    capabilityState: DeviceCapabilityState.permissionRequired,
    backendCapability: 'unsupported',
    canGuaranteeBlocking: false,
    limitationNote:
        'Personal device detected without Usage Access permission. Hard app blocking requires a fully managed Device Owner device.',
  );

  const testOverviewPending = StudyLockOverview(
    configured: true,
    configId: 'cfg-1',
    isEnabled: true,
    restrictionStatus: 'ACTIVE',
    taskStatus: 'COMPLETED_PENDING_PARENT_RELEASE',
    emergencyAccessEnabled: true,
    restrictedApps: [
      StudyLockAppEntry(
        packageName: 'com.example.game',
        displayLabel: 'Fun Game',
        isRestricted: true,
        enforcementCapability: 'unsupported',
      ),
    ],
    assignments: [
      StudyLockAssignmentItem(
        id: 'assign-12345678',
        targetType: 'lesson',
        targetId: 'lesson-12345678',
        assignmentStatus: 'COMPLETED',
        completionStatus: 'COMPLETED_PENDING_PARENT_RELEASE',
        releaseStatus: 'LOCKED',
      ),
    ],
  );

  group('StudyLock models', () {
    test('separates selected apps from verified OS-enforced apps', () {
      expect(testOverviewPending.selectedAppsCount, 1);
      expect(testOverviewPending.verifiedEnforcedAppsCount, 0);
      expect(testOverviewPending.restrictionStatus, 'ACTIVE');
      expect(
        testOverviewPending.taskStatus,
        'COMPLETED_PENDING_PARENT_RELEASE',
      );
    });
  });

  group('ParentStudyLockScreen widget', () {
    testWidgets(
      'displays truthful Android capability limitation, pending release, and app count mismatch',
      (tester) async {
        const key = (learnerId: 'l-1', deviceId: 'd-1', sessionToken: null);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              studyLockCapabilitiesProvider
                  .overrideWith((ref) async => testCapUnsupported),
              studyLockOverviewProvider(key)
                  .overrideWith((ref) async => testOverviewPending),
            ],
            child: const MaterialApp(
              home: ParentStudyLockScreen(
                learnerId: 'l-1',
                deviceId: 'd-1',
                deviceName: 'Asha Phone',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Device Enforcement: Permission required'),
          findsOneWidget,
        );
        expect(find.text('Open Usage Access Settings'), findsOneWidget);
        expect(find.text('Restriction status: ACTIVE'), findsOneWidget);
        expect(
          find.text('Learning task status: COMPLETED_PENDING_PARENT_RELEASE'),
          findsOneWidget,
        );
        expect(
          find.text('Selected apps: 1 • Verified OS-enforced: 0'),
          findsOneWidget,
        );
        expect(find.text('Authorize Release'), findsOneWidget);
      },
    );
  });

  group('LearnerStudyLockScreen widget', () {
    testWidgets(
      'explains completion does not auto-release and exposes audited emergency access',
      (tester) async {
        const key = (learnerId: 'l-1', deviceId: 'd-1', sessionToken: null);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              studyLockCapabilitiesProvider
                  .overrideWith((ref) async => testCapUnsupported),
              studyLockOverviewProvider(key)
                  .overrideWith((ref) async => testOverviewPending),
            ],
            child: const MaterialApp(
              home: LearnerStudyLockScreen(
                learnerId: 'l-1',
                deviceId: 'd-1',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Restriction: ACTIVE'), findsOneWidget);
        expect(
          find.text('Task status: COMPLETED_PENDING_PARENT_RELEASE'),
          findsOneWidget,
        );
        expect(
          find.textContaining('does not automatically release restrictions'),
          findsOneWidget,
        );
        expect(find.text('Apply Parent Release'), findsOneWidget);
        expect(
          find.text('Emergency Access (notifies parent)'),
          findsOneWidget,
        );
      },
    );
  });
}
