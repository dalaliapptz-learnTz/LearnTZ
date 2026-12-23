import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/widgets/social_post_widgets.dart';
import 'package:material_ui/material_ui.dart';

SocialPost _samplePost({
  String authorKind = 'teacher',
  String authorLearnerId = '',
  String? authorTeacherUserId = 't-1',
  String? authorParentUserId,
  String? schoolPageId,
}) {
  return SocialPost(
    id: 'post-1',
    authorLearnerId: authorLearnerId,
    authorDisplayName: 'Jane Doe',
    authorAvatarPreset: 'scholar',
    authorKind: authorKind,
    authorTeacherUserId: authorTeacherUserId,
    authorParentUserId: authorParentUserId,
    schoolPageId: schoolPageId,
    postType: 'lesson',
    title: 'Sample Lesson',
    content: 'Body text',
    createdAt: DateTime.utc(2026, 12, 21, 12, 0),
    likesCount: 0,
    commentsCount: 0,
  );
}

void main() {
  group('two-line post header helpers', () {
    test('formatSocialFollowerCount handles 0, 1, and comma grouping', () {
      expect(formatSocialFollowerCount(0), '0 followers');
      expect(formatSocialFollowerCount(1), '1 follower');
      expect(formatSocialFollowerCount(1250), '1,250 followers');
      expect(formatSocialFollowerCount(1000000), '1,000,000 followers');
      expect(formatSocialFollowerCount(-3), '0 followers');
    });

    test('socialAccountTypeLabel maps all supported account types', () {
      expect(socialAccountTypeLabel('teacher'), 'Teacher');
      expect(socialAccountTypeLabel('parent'), 'Parent');
      expect(socialAccountTypeLabel('school'), 'School');
      expect(socialAccountTypeLabel('learnea'), 'LearnEA · Official');
      expect(socialAccountTypeLabel('learner'), 'Learner');
    });

    test('socialFollowErrorMessage explains private non-followable users', () {
      expect(
        socialFollowErrorMessage(
          'PostgrestException(message: Target learner does not accept follower requests, code: 42501)',
          authorName: 'Amina',
        ),
        'Amina is private and cannot be followed.',
      );
      expect(
        socialFollowErrorMessage(
          'Target teacher does not accept follower requests',
        ),
        'This user is private and cannot be followed.',
      );
      expect(
        socialFollowErrorMessage('Cannot follow self'),
        'You cannot follow yourself.',
      );
      expect(
        socialFollowErrorMessage('Network timeout'),
        'Could not update follow: Network timeout',
      );
    });

    test('socialAuthorProfileRoute resolves canonical routes by identity', () {
      expect(
        socialAuthorProfileRoute(_samplePost(schoolPageId: 'school-9')),
        '/schools/school-9',
      );
      expect(
        socialAuthorProfileRoute(
          _samplePost(
            authorKind: 'parent',
            authorTeacherUserId: null,
            authorParentUserId: 'parent-4',
          ),
        ),
        '/social/parent-profile?userId=parent-4&kind=parent',
      );
      expect(
        socialAuthorProfileRoute(
          _samplePost(authorKind: 'teacher', authorTeacherUserId: 'teacher-7'),
        ),
        '/social/parent-profile?userId=teacher-7&kind=teacher',
      );
      expect(
        socialAuthorProfileRoute(
          _samplePost(
            authorKind: 'learner',
            authorTeacherUserId: null,
            authorLearnerId: 'learner-2',
          ),
        ),
        '/social/profile?learnerId=learner-2',
      );
    });
    test('socialAuthorFollowersRoute routes all five account types', () {
      expect(
        socialAuthorFollowersRoute(
          _samplePost(
            authorKind: 'learner',
            authorTeacherUserId: null,
            authorLearnerId: 'learner-2',
          ),
        ),
        '/social/followers?learnerId=learner-2',
      );
      expect(
        socialAuthorFollowersRoute(
          _samplePost(authorKind: 'teacher', authorTeacherUserId: 'teacher-7'),
        ),
        '/social/followers?targetKind=teacher&targetId=teacher-7',
      );
      expect(
        socialAuthorFollowersRoute(
          _samplePost(
            authorKind: 'parent',
            authorTeacherUserId: null,
            authorParentUserId: 'parent-4',
          ),
        ),
        '/social/followers?targetKind=parent&targetId=parent-4',
      );
      expect(
        socialAuthorFollowersRoute(
          _samplePost(
            authorKind: 'school',
            authorTeacherUserId: null,
            schoolPageId: 'school-9',
          ),
        ),
        '/social/followers?targetKind=school&targetId=school-9',
      );
      expect(
        socialAuthorFollowersRoute(
          _samplePost(
            authorKind: 'learnea',
            authorTeacherUserId: null,
            schoolPageId: 'learnea-1',
          ),
        ),
        '/social/followers?targetKind=learnea&targetId=learnea-1',
      );
    });

    test('SocialFollowProfile.fromJson parses unified follower_id payload', () {
      final profile = SocialFollowProfile.fromJson({
        'follower_id': 'u-123',
        'account_kind': 'teacher',
        'display_name': 'Mwalimu Asha',
        'avatar_preset': 'owl_scholar',
      });
      expect(profile.id, 'u-123');
      expect(profile.accountKind, 'teacher');
      expect(profile.displayName, 'Mwalimu Asha');
    });
  });

  group('SocialPostFollowButton inline behavior', () {
    testWidgets('shows transparent inline icon + Follow when not following', (
      tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialPostFollowButton(
              isFollowing: false,
              onPressed: () async => calls++,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.person_add_outlined), findsOneWidget);
      expect(find.text('Follow'), findsOneWidget);
      expect(find.text('Following'), findsNothing);

      // Tapping text invokes follow
      await tester.tap(find.text('Follow'));
      await tester.pump();
      expect(calls, 1);

      // Tapping icon invokes the same follow action
      await tester.tap(find.byIcon(Icons.person_add_outlined));
      await tester.pump();
      expect(calls, 2);
    });

    testWidgets('removes icon and text completely when following', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialPostFollowButton(
              isFollowing: true,
              onPressed: () async {},
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('post-follow-button')), findsNothing);
      expect(find.byIcon(Icons.person_add_outlined), findsNothing);
      expect(find.text('Follow'), findsNothing);
      expect(find.text('Following'), findsNothing);
    });
  });
}
