import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/storage/profile_picture_providers.dart';
import '../../../core/storage/profile_picture_service.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../gamification/gamification_providers.dart';
import '../../learners/providers/learner_auth_providers.dart';
import '../social_models.dart';
import '../social_providers.dart';
import '../widgets/social_achievement_widgets.dart';
import '../widgets/social_curriculum_widgets.dart';
import '../widgets/social_profile_header.dart';
import '../widgets/social_profile_tabs.dart';
import '../widgets/social_sheet_chrome.dart';
import 'moderation_report_dialog.dart';

/// FB-inspired social profile: cover header, identity, follow/block/report
/// actions, role-aware tabs (Posts / Achievements / About / Communities),
/// and a responsive layout (single column on mobile/tablet, supporting
/// sidebar on desktop). Data still comes from the existing profile RPCs
/// ([learnerSocialProfileProvider] for the owner,
/// [publicLearnerSocialProfileProvider] for others) — visibility and RLS
/// are enforced server-side exactly as before.
class LearnerSocialProfileScreen extends ConsumerStatefulWidget {
  final String? learnerId;

  const LearnerSocialProfileScreen({super.key, this.learnerId});

  @override
  ConsumerState<LearnerSocialProfileScreen> createState() =>
      _LearnerSocialProfileScreenState();
}

class _LearnerSocialProfileScreenState
    extends ConsumerState<LearnerSocialProfileScreen> {
  static const List<String> _availableInterests = [
    'Mathematics',
    'Science',
    'Physics',
    'Chemistry',
    'Biology',
    'English',
    'Kiswahili',
    'History',
    'Geography',
    'Civics',
    'Coding',
    'Art & Design',
  ];

  String _selectedTabId = 'posts';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    final learnerSession = ref.watch(activeLearnerSessionProvider);
    final profileLearnerId = widget.learnerId ?? identity?.learnerId;

    if (profileLearnerId == null) {
      if (learnerSession.isLoading) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return Scaffold(
        appBar: AppBar(title: Text(l10n.socialProfileTitle)),
        body: Center(child: Text(l10n.socialNoActiveLearner)),
      );
    }

    final isOwner = profileLearnerId == identity?.learnerId;
    final sessionToken = identity?.learnerId == profileLearnerId
        ? identity?.sessionToken
        : null;
    final profileAsync = isOwner
        ? ref
              .watch(
                learnerSocialProfileProvider((
                  learnerId: profileLearnerId,
                  sessionToken: sessionToken,
                )),
              )
              .whenData<LearnerSocialProfile?>((profile) => profile)
        : ref.watch(
            publicLearnerSocialProfileProvider((
              targetId: profileLearnerId,
              viewerId: identity?.learnerId,
              sessionToken: identity?.sessionToken,
            )),
          );

    void invalidate() => _invalidateProfile(
      isOwner: isOwner,
      profileLearnerId: profileLearnerId,
      sessionToken: sessionToken,
      viewerId: identity?.learnerId,
      viewerToken: identity?.sessionToken,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.socialProfileTitle),
        actions: [
          IconButton(
            tooltip: l10n.socialProfileRetry,
            icon: const Icon(Icons.refresh),
            onPressed: invalidate,
          ),
        ],
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(
          child: Padding(
            padding: LearnTzSpacing.allLg,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 48,
                  color: LearnTzColors.error,
                ),
                const SizedBox(height: LearnTzSpacing.md),
                Text(l10n.socialProfileLoadError),
                const SizedBox(height: LearnTzSpacing.md),
                ElevatedButton(
                  onPressed: invalidate,
                  child: Text(l10n.socialProfileRetry),
                ),
              ],
            ),
          ),
        ),
        data: (profile) => profile == null
            ? Center(child: Text(l10n.socialProfileUnavailable))
            : _ProfileBody(
                profile: profile,
                isOwner: isOwner,
                sessionToken: sessionToken,
                viewerId: identity?.learnerId,
                viewerToken: identity?.sessionToken,
                selectedTabId: _selectedTabId,
                onTabSelected: (id) => setState(() => _selectedTabId = id),
                onEdit: () =>
                    _showEditProfile(profile, sessionToken: sessionToken),
              ),
      ),
    );
  }

  void _invalidateProfile({
    required bool isOwner,
    required String profileLearnerId,
    required String? sessionToken,
    required String? viewerId,
    required String? viewerToken,
  }) {
    if (isOwner) {
      ref.invalidate(
        learnerSocialProfileProvider((
          learnerId: profileLearnerId,
          sessionToken: sessionToken,
        )),
      );
    } else {
      ref.invalidate(
        publicLearnerSocialProfileProvider((
          targetId: profileLearnerId,
          viewerId: viewerId,
          sessionToken: viewerToken,
        )),
      );
    }
  }

  void _showEditProfile(
    LearnerSocialProfile profile, {
    required String? sessionToken,
  }) {
    showSocialSheet<void>(
      context: context,
      title: 'Edit Academic Profile',
      padding: EdgeInsets.zero,
      builder: (_) => _EditProfileSheet(
        profile: profile,
        availableInterests: _availableInterests,
        sessionToken: sessionToken,
        onSaved: () {
          ref.invalidate(
            learnerSocialProfileProvider((
              learnerId: profile.learnerId,
              sessionToken: sessionToken,
            )),
          );
        },
      ),
    );
  }
}

/// Profile content: header + stats + tab strip + tab body. On desktop the
/// Achievements/About/Communities sections form a supporting sidebar next
/// to the Posts column; on mobile/tablet everything stacks (Phase D).
class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({
    required this.profile,
    required this.isOwner,
    required this.sessionToken,
    required this.viewerId,
    required this.viewerToken,
    required this.selectedTabId,
    required this.onTabSelected,
    required this.onEdit,
  });

  final LearnerSocialProfile profile;
  final bool isOwner;
  final String? sessionToken;
  final String? viewerId;
  final String? viewerToken;
  final String selectedTabId;
  final ValueChanged<String> onTabSelected;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = socialProfileTabsFor(profile);
    final effectiveTab = tabs.any((t) => t.id == selectedTabId)
        ? selectedTabId
        : tabs.first.id;

    final contentColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SocialProfileHeader(
          profile: profile,
          viewerLearnerId: viewerId,
          sessionToken: viewerToken,
          child: _headerActions(context, ref),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        SocialProfileStats(
          learnerId: profile.learnerId,
          followersCount: profile.followersCount,
          followingCount: profile.followingCount,
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        const _ChildSafetyNotice(),
        const SizedBox(height: LearnTzSpacing.md),
        SocialProfileTabs(
          tabs: tabs,
          selectedId: effectiveTab,
          onSelected: onTabSelected,
        ),
        const SizedBox(height: LearnTzSpacing.md),
        _tabBody(context, ref, effectiveTab),
      ],
    );

    final isWide =
        LearnTzBreakpoints.isDesktop(context) ||
        LearnTzBreakpoints.isWideDesktop(context);
    if (!isWide) {
      return _scroll(contentColumn);
    }

    // Desktop: posts column + optional supporting sidebar.
    return _scroll(
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: contentColumn),
          const SizedBox(width: LearnTzSpacing.lg),
          SizedBox(
            width: 320,
            child: Column(
              children: [
                if (profile.showAchievements) ...[
                  _profileAchievements(context, ref, compact: true),
                  const SizedBox(height: LearnTzSpacing.md),
                ],
                SocialProfileAboutSection(profile: profile),
                if (profile.showCommunities) ...[
                  const SizedBox(height: LearnTzSpacing.md),
                  SocialProfileCommunitiesSection(
                    profile: profile,
                    viewerLearnerId: viewerId ?? profile.learnerId,
                    viewerToken: viewerToken,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _scroll(Widget child) {
    return SingleChildScrollView(
      padding: LearnTzSpacing.allMd,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LearnTzSpacing.maxContentWidth,
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _headerActions(BuildContext context, WidgetRef ref) {
    if (isOwner) {
      // Full-width so the long label wraps instead of overflowing the
      // centered header on narrow screens (preserves the previous
      // ElevatedButton behaviour, tokenized).
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: LearnTzColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: LearnTzSpacing.md),
            shape: RoundedRectangleBorder(borderRadius: LearnTzRadii.borderMd),
          ),
          icon: const Icon(Icons.edit_outlined),
          label: const Text(
            'Edit Profile & Privacy Settings',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          onPressed: onEdit,
        ),
      );
    }
    if (viewerId == null) return const SizedBox.shrink();
    final repo = ref.read(socialRepositoryProvider);
    final followState = ref.watch(globalFollowStateProvider);
    final isFollowing = followState.isFollowing(
      'learner',
      profile.learnerId,
      fallback: profile.viewerIsFollowing,
    );
    return SocialProfileActions(
      isFollowing: isFollowing,
      onFollow: () => ref
          .read(globalFollowStateProvider.notifier)
          .toggleFollow(
            viewerRole: 'learner',
            targetKind: 'learner',
            targetId: profile.learnerId,
            currentFollowing: isFollowing,
            viewerLearnerId: viewerId,
            sessionToken: viewerToken,
          ),
      onMute: () => repo.muteLearner(
        muterLearnerId: viewerId!,
        mutedLearnerId: profile.learnerId,
        sessionToken: viewerToken,
      ),
      onBlock: () => repo.blockLearner(
        blockerLearnerId: viewerId!,
        blockedLearnerId: profile.learnerId,
        sessionToken: viewerToken,
      ),
      onReport: () => showDialog<bool>(
        context: context,
        builder: (_) => ModerationReportDialog(
          reporterLearnerId: viewerId!,
          targetType: 'learner_profile',
          targetId: profile.learnerId,
          targetTitle: profile.displayName,
          sessionToken: viewerToken,
        ),
      ),
    );
  }

  /// True only for the parent-managed owner view, which is the single
  /// audience the catalogue RPC (`get_learner_gamification_overview`)
  /// authorizes. Session-based owners and all other viewers degrade to the
  /// counts-only summary — the RPC is never attempted for them.
  bool get _canReadCatalogue => isOwner && sessionToken == null;

  Widget _profileAchievements(
    BuildContext context,
    WidgetRef ref, {
    bool compact = false,
  }) {
    if (!_canReadCatalogue) {
      return SocialProfileAchievementsSummary(profile: profile);
    }
    final overviewAsync = ref.watch(
      learnerGamificationOverviewProvider(profile.learnerId),
    );
    return overviewAsync.when(
      loading: () => const SocialAchievementsSkeleton(),
      error: (error, _) => SocialAchievementsErrorState(
        onRetry: () => ref.invalidate(
          learnerGamificationOverviewProvider(profile.learnerId),
        ),
      ),
      data: (overview) {
        if (overview == null) {
          return SocialProfileAchievementsSummary(profile: profile);
        }
        if (compact) {
          // Sidebar mirrors the tab but stays scannable: showcase items
          // only, every badge gets a top gap, and the catalogue's filter
          // chips are left to the tab body.
          return Column(
            key: const Key('achievements-compact'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SocialAchievementsOverviewHeader(
                points: overview.totalXp,
                earnedCount: overview.earnedBadgesCount,
                inProgressCount: overview.badges
                    .where((b) => b.isInProgress)
                    .length,
                totalCount: overview.badges.length,
              ),
              const SizedBox(height: LearnTzSpacing.md),
              SocialAchievementsShowcase(overview: overview),
            ],
          );
        }
        return SocialAchievementsCatalog(
          overview: overview,
          onRetry: () => ref.invalidate(
            learnerGamificationOverviewProvider(profile.learnerId),
          ),
        );
      },
    );
  }

  Widget _tabBody(BuildContext context, WidgetRef ref, String tabId) {
    switch (tabId) {
      case 'achievements':
        return _profileAchievements(context, ref);
      case 'about':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SocialProfileAboutSection(profile: profile),
            const SizedBox(height: LearnTzSpacing.md),
            SocialProfileCurriculumRows(profile: profile),
            if (isOwner) ...[
              const SizedBox(height: LearnTzSpacing.md),
              const SocialCurriculumPrivacyNote(),
            ],
          ],
        );
      case 'communities':
        return SocialProfileCommunitiesSection(
          profile: profile,
          viewerLearnerId: viewerId ?? profile.learnerId,
          viewerToken: viewerToken,
        );
      case 'posts':
      default:
        if (viewerId == null) {
          return const AppEmptyState(
            icon: Icons.article_outlined,
            title: 'No posts yet',
            message: 'Sign in to see posts shared with the community.',
          );
        }
        return SocialProfilePostList(
          profile: profile,
          viewerLearnerId: viewerId!,
          viewerToken: viewerToken,
          isReadOnly: false,
        );
    }
  }
}

/// Child-safety explainer preserved from the previous profile (Phase E).
class _ChildSafetyNotice extends StatelessWidget {
  const _ChildSafetyNotice();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      backgroundColor: LearnTzColors.primary50,
      borderColor: LearnTzColors.primary200,
      padding: LearnTzSpacing.allMd,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.security, color: LearnTzColors.primary600, size: 28),
          const SizedBox(width: LearnTzSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Child-Safe Academic Identity',
                  style: LearnTzTypography.bodyRegular.copyWith(
                    fontWeight: FontWeight.w700,
                    color: LearnTzColors.primary700,
                  ),
                ),
                const SizedBox(height: LearnTzSpacing.xxs),
                Text(
                  'Personal details (real full names, phone numbers, exact birth dates, and locations) are strictly protected and never shown publicly.',
                  style: LearnTzTypography.bodySmall.copyWith(
                    color: LearnTzColors.primary800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Profile editor. Behaviour, validators and repository calls are preserved
/// verbatim from the previous implementation; only the presentation now uses
/// [showSocialSheet] chrome and DS tokens.
class _EditProfileSheet extends ConsumerStatefulWidget {
  final LearnerSocialProfile profile;
  final List<String> availableInterests;
  final String? sessionToken;
  final VoidCallback onSaved;

  const _EditProfileSheet({
    required this.profile,
    required this.availableInterests,
    required this.sessionToken,
    required this.onSaved,
  });

  @override
  ConsumerState<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _bioController;
  late String _selectedAvatar;
  late String _visibility;
  late List<String> _selectedInterests;
  late bool _allowFollowers;
  late bool _showAchievements;
  late bool _showCommunities;
  Uint8List? _pictureBytes;
  String _pictureMime = 'image/jpeg';
  bool _removePicture = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.displayName);
    _bioController = TextEditingController(text: widget.profile.bio ?? '');
    _selectedAvatar = widget.profile.avatarPreset;
    _visibility = widget.profile.profileVisibility;
    _selectedInterests = List.from(widget.profile.academicInterests);
    _allowFollowers = widget.profile.allowFollowerRequests;
    _showAchievements = widget.profile.showAchievements;
    _showCommunities = widget.profile.showCommunities;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  bool _containsProhibitedInfo(String text) {
    final phoneRegex = RegExp(r'([0-9]{3,}.*[0-9]{4,})');
    final emailRegex = RegExp(r'@');
    final linkRegex = RegExp(r'https?://');
    return phoneRegex.hasMatch(text) ||
        emailRegex.hasMatch(text) ||
        linkRegex.hasMatch(text);
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(socialRepositoryProvider);
      await repo.updateProfile(
        learnerId: widget.profile.learnerId,
        displayName: _nameController.text.trim(),
        avatarPreset: _selectedAvatar,
        bio: _bioController.text.trim().isEmpty
            ? null
            : _bioController.text.trim(),
        academicInterests: _selectedInterests,
        profileVisibility: _visibility,
        allowFollowerRequests: _allowFollowers,
        showAchievements: _showAchievements,
        showCommunities: _showCommunities,
        sessionToken: widget.sessionToken,
      );
      final pictures = ref.read(profilePictureServiceProvider);
      if (_pictureBytes case final bytes?) {
        if (pictures == null) throw StateError('Profile pictures are unavailable');
        await pictures.upload(
          ownerKind: 'learner',
          ownerId: widget.profile.learnerId,
          bytes: bytes,
          mimeType: _pictureMime,
          sessionToken: widget.sessionToken,
        );
      } else if (_removePicture) {
        if (pictures == null) throw StateError('Profile pictures are unavailable');
        await pictures.clear(
          ownerKind: 'learner',
          ownerId: widget.profile.learnerId,
          sessionToken: widget.sessionToken,
        );
      }

      if (mounted) {
        widget.onSaved();
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Academic profile updated successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update profile: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _pickProfilePicture() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 85,
    );
    if (image == null) return;
    final bytes = await image.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 5 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.profilePictureTooLarge)),
      );
      return;
    }
    final mimeType = detectProfilePictureMimeType(bytes);
    if (mimeType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.profilePictureUnavailable)),
      );
      return;
    }
    setState(() {
      _pictureBytes = bytes;
      _pictureMime = mimeType;
      _removePicture = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        LearnTzSpacing.md,
        0,
        LearnTzSpacing.md,
        MediaQuery.of(context).viewInsets.bottom + LearnTzSpacing.md,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundImage: _pictureBytes == null ? null : MemoryImage(_pictureBytes!),
                    child: _pictureBytes == null
                        ? Icon(getAvatarPreset(_selectedAvatar).icon)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _isSaving ? null : _pickProfilePicture,
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: Text(AppLocalizations.of(context)!.profilePictureAdd),
                  )),
                  if (widget.profile.avatarStoragePath != null || _pictureBytes != null)
                    IconButton(
                      tooltip: AppLocalizations.of(context)!.profilePictureRemove,
                      onPressed: _isSaving ? null : () => setState(() {
                        _pictureBytes = null;
                        _removePicture = true;
                      }),
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              ),
              const SizedBox(height: LearnTzSpacing.md),
              Text(
                'Choose Safe Educational Avatar',
                style: LearnTzTypography.h4.copyWith(
                  fontWeight: FontWeight.w700,
                  color: LearnTzColors.textPrimary,
                ),
              ),
              const SizedBox(height: LearnTzSpacing.sm),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: kAvatarPresets.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: LearnTzSpacing.sm),
                  itemBuilder: (context, index) {
                    final preset = kAvatarPresets[index];
                    final isSelected = _selectedAvatar == preset.key;
                    return Semantics(
                      button: true,
                      selected: isSelected,
                      label: preset.name,
                      child: InkWell(
                        borderRadius: LearnTzRadii.borderFull,
                        onTap: () =>
                            setState(() => _selectedAvatar = preset.key),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(LearnTzSpacing.xxs),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? preset.primaryColor
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: AppAvatar(
                                presetIcon: preset.icon,
                                size: AppAvatarSize.lg,
                                backgroundColor: preset.primaryColor,
                                foregroundColor: Colors.white,
                              ),
                            ),
                            const SizedBox(height: LearnTzSpacing.xxs),
                            Text(
                              preset.name.split(' ').first,
                              style: LearnTzTypography.caption.copyWith(
                                color: isSelected
                                    ? LearnTzColors.textPrimary
                                    : LearnTzColors.textSecondary,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: LearnTzSpacing.md),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Learner Display Name',
                  hintText: 'e.g. StarReader or initials',
                  helperText:
                      'Child safety rule: Never use full names, phone numbers, or emails.',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().length < 2) {
                    return 'Name must be at least 2 characters';
                  }
                  if (val.trim().length > 50) {
                    return 'Name cannot exceed 50 characters';
                  }
                  if (_containsProhibitedInfo(val)) {
                    return 'Phone numbers, emails, or links are strictly prohibited.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: LearnTzSpacing.md),
              TextFormField(
                controller: _bioController,
                maxLength: 160,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Bio / Motto',
                  hintText: 'Share a favourite subject or study motto',
                  helperText: 'External links and contact info are blocked.',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val != null && _containsProhibitedInfo(val)) {
                    return 'External links, emails, and phone numbers are prohibited.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: LearnTzSpacing.md),
              Text(
                'Academic Interests',
                style: LearnTzTypography.h4.copyWith(
                  fontWeight: FontWeight.w700,
                  color: LearnTzColors.textPrimary,
                ),
              ),
              const SizedBox(height: LearnTzSpacing.xs),
              Wrap(
                spacing: LearnTzSpacing.xs,
                runSpacing: LearnTzSpacing.xxs,
                children: widget.availableInterests.map((interest) {
                  final isSelected = _selectedInterests.contains(interest);
                  return FilterChip(
                    label: Text(interest),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedInterests.add(interest);
                        } else {
                          _selectedInterests.remove(interest);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: LearnTzSpacing.md),
              Text(
                'Privacy & Community Visibility',
                style: LearnTzTypography.h4.copyWith(
                  fontWeight: FontWeight.w700,
                  color: LearnTzColors.textPrimary,
                ),
              ),
              const SizedBox(height: LearnTzSpacing.xs),
              DropdownButtonFormField<String>(
                initialValue: _visibility,
                decoration: const InputDecoration(
                  labelText: 'Profile Visibility',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'school_only',
                    child: Text('School Only (Recommended)'),
                  ),
                  DropdownMenuItem(
                    value: 'public',
                    child: Text('All LearnTZ Learners (Public)'),
                  ),
                  DropdownMenuItem(
                    value: 'private',
                    child: Text('Private (Guardians & Staff only)'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _visibility = val);
                },
              ),
              const SizedBox(height: LearnTzSpacing.sm),
              SwitchListTile(
                title: const Text('Allow Follower Requests'),
                subtitle: const Text(
                  'Peers can request to follow your academic updates',
                ),
                value: _allowFollowers,
                onChanged: (val) => setState(() => _allowFollowers = val),
              ),
              SwitchListTile(
                title: const Text('Show Achievements'),
                subtitle: const Text(
                  'Display study points and badges on profile',
                ),
                value: _showAchievements,
                onChanged: (val) => setState(() => _showAchievements = val),
              ),
              SwitchListTile(
                title: const Text('Show Communities'),
                subtitle: const Text(
                  'Display school and subject community groups',
                ),
                value: _showCommunities,
                onChanged: (val) => setState(() => _showCommunities = val),
              ),
              const SizedBox(height: LearnTzSpacing.lg),
              AppButton(
                label: 'Save Academic Profile',
                variant: AppButtonVariant.primary,
                size: AppButtonSize.lg,
                isFullWidth: true,
                isLoading: _isSaving,
                onPressed: _isSaving ? null : _handleSave,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
