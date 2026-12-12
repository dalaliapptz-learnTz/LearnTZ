import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../learners/learner_models.dart';
import '../social_models.dart';

/// DS3 curriculum / learning-context presentation (Increment 6).
///
/// Architecture rule preserved: social identity is global; learning is
/// country- and curriculum-specific. Nothing here gates feed participation
/// by country — these widgets only present already-authorized context.
///
/// Privacy fence (audited payloads):
/// - [SocialCurriculumSection] (owner context) is fed from the `Learner`
///   entity + `EducationCatalog` on the parent/owner surface only.
/// - [SocialProfileCurriculumRows] is fed from a `LearnerSocialProfile`. The
///   public profile RPC omits grade/school/country entirely, so for public
///   viewers only fields the server actually sent render — absent fields are
///   omitted, never fabricated. Owner payloads include grade/school/country.
/// - No learning progress, assessment results or private activity is ever
///   read from social payloads (none exists there).

String _orDash(String? value) => (value == null || value.isEmpty) ? '—' : value;

/// One label/value curriculum row (icon chip + wrapped value).
class SocialCurriculumRow extends StatelessWidget {
  const SocialCurriculumRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    // The row's own key lives on this widget (constructor `super.key`); the
    // inner Padding must not reuse it or keyed finders match twice.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LearnTzSpacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(LearnTzSpacing.xxs),
            decoration: BoxDecoration(
              color: LearnTzColors.primary50,
              borderRadius: LearnTzRadii.borderSm,
            ),
            child: Icon(icon, size: 18, color: LearnTzColors.primary),
          ),
          const SizedBox(width: LearnTzSpacing.sm),
          Text(
            label,
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          const SizedBox(width: LearnTzSpacing.sm),
          Expanded(
            child: Text(
              _orDash(value),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: LearnTzTypography.bodyRegular.copyWith(
                color: LearnTzColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Owner learning context: country, education system, curriculum, level,
/// grade and school — resolved from the learner entity + catalog on the
/// owner surface (parent learner detail / own profile). Missing values
/// render as `—`, never invented.
class SocialCurriculumSection extends StatelessWidget {
  const SocialCurriculumSection({
    super.key,
    required this.learner,
    required this.catalog,
  });

  final Learner learner;
  final EducationCatalog catalog;

  @override
  Widget build(BuildContext context) {
    final countryName =
        catalog.country(learner.countryCode)?.name ?? learner.countryCode;
    final systemName = catalog.system(learner.educationSystemId)?.name;
    final curriculumName = catalog.curriculum(learner.curriculumId)?.name;
    final levelName = catalog.level(learner.educationLevelId)?.name;
    final gradeName = catalog.grade(learner.gradeId)?.name;
    final schoolName = catalog.school(learner.schoolId)?.name;

    return AppCard(
      key: const Key('curriculum-section'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.school_outlined,
                size: 20,
                color: LearnTzColors.primary,
              ),
              const SizedBox(width: LearnTzSpacing.xs),
              Expanded(
                child: Text(
                  'Learning context',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LearnTzTypography.h4.copyWith(
                    fontWeight: FontWeight.w700,
                    color: LearnTzColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.md),
          SocialCurriculumRow(
            key: const Key('curriculum-row-country'),
            icon: Icons.public,
            label: 'Country',
            value: countryName,
          ),
          SocialCurriculumRow(
            key: const Key('curriculum-row-system'),
            icon: Icons.account_balance_outlined,
            label: 'Education system',
            value: systemName,
          ),
          SocialCurriculumRow(
            key: const Key('curriculum-row-curriculum'),
            icon: Icons.menu_book_outlined,
            label: 'Curriculum',
            value: curriculumName,
          ),
          SocialCurriculumRow(
            key: const Key('curriculum-row-level'),
            icon: Icons.layers_outlined,
            label: 'Level',
            value: levelName,
          ),
          SocialCurriculumRow(
            key: const Key('curriculum-row-grade'),
            icon: Icons.class_outlined,
            label: 'Grade',
            value: gradeName,
          ),
          SocialCurriculumRow(
            key: const Key('curriculum-row-school'),
            icon: Icons.domain_outlined,
            label: 'School',
            value: schoolName,
          ),
        ],
      ),
    );
  }
}

/// Curriculum rows derived from a social profile payload. Only fields the
/// server already authorized render: the owner payload carries
/// grade/school/country; the public payload omits them (null), and those
/// rows are skipped entirely rather than shown as `—`. Academic interests
/// are the only public curriculum-adjacent field and always render when
/// present. No progress/assessment data exists on this payload.
class SocialProfileCurriculumRows extends StatelessWidget {
  const SocialProfileCurriculumRows({super.key, required this.profile});

  final LearnerSocialProfile profile;

  bool get _hasContext =>
      (profile.gradeName?.isNotEmpty ?? false) ||
      (profile.schoolName?.isNotEmpty ?? false) ||
      (profile.countryCode?.isNotEmpty ?? false) ||
      profile.academicInterests.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    if (!_hasContext) return const SizedBox.shrink();

    return Column(
      key: const Key('profile-curriculum-rows'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (profile.gradeName?.isNotEmpty ?? false)
          SocialCurriculumRow(
            key: const Key('profile-curriculum-grade'),
            icon: Icons.class_outlined,
            label: 'Grade',
            value: profile.gradeName,
          ),
        if (profile.schoolName?.isNotEmpty ?? false)
          SocialCurriculumRow(
            key: const Key('profile-curriculum-school'),
            icon: Icons.domain_outlined,
            label: 'School',
            value: profile.schoolName,
          ),
        if (profile.countryCode?.isNotEmpty ?? false)
          SocialCurriculumRow(
            key: const Key('profile-curriculum-country'),
            icon: Icons.public,
            label: 'Country',
            value: profile.countryCode,
          ),
        if (profile.academicInterests.isNotEmpty) ...[
          const SizedBox(height: LearnTzSpacing.sm),
          Text(
            'Academic interests',
            style: LearnTzTypography.caption.copyWith(
              color: LearnTzColors.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          Wrap(
            spacing: LearnTzSpacing.xs,
            runSpacing: LearnTzSpacing.xs,
            children: [
              for (final interest in profile.academicInterests)
                Chip(
                  label: Text(interest),
                  backgroundColor: LearnTzColors.primary50,
                  labelStyle: LearnTzTypography.bodySmall.copyWith(
                    color: LearnTzColors.primary700,
                    fontWeight: FontWeight.w600,
                  ),
                  side: const BorderSide(color: LearnTzColors.primary200),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Owner-only privacy note shown with the curriculum section on the owner
/// profile: academic context is guardian/owner-visible and never published.
class SocialCurriculumPrivacyNote extends StatelessWidget {
  const SocialCurriculumPrivacyNote({super.key});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('curriculum-privacy-note'),
      backgroundColor: LearnTzColors.primary50,
      borderColor: LearnTzColors.primary200,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lock_outline,
            size: 18,
            color: LearnTzColors.primary700,
          ),
          const SizedBox(width: LearnTzSpacing.sm),
          Expanded(
            child: Text(
              'Learning context is visible to guardians and support staff '
              'only. It is never shown on public profiles, and it does not '
              'limit participation in the global community.',
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.primary800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
