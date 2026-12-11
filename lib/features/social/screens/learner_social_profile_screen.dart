import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../learners/providers/learner_auth_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_models.dart';
import '../social_providers.dart';
import '../widgets/social_post_widgets.dart';
import 'moderation_report_dialog.dart';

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

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.socialProfileTitle),
        actions: [
          IconButton(
            tooltip: l10n.socialProfileRetry,
            icon: const Icon(Icons.refresh),
            onPressed: () {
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
                    viewerId: identity?.learnerId,
                    sessionToken: identity?.sessionToken,
                  )),
                );
              }
            },
          ),
        ],
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text(l10n.socialProfileLoadError),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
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
                          viewerId: identity?.learnerId,
                          sessionToken: identity?.sessionToken,
                        )),
                      );
                    }
                  },
                  child: Text(l10n.socialProfileRetry),
                ),
              ],
            ),
          ),
        ),
        data: (profile) => profile == null
            ? Center(child: Text(l10n.socialProfileUnavailable))
            : _buildProfileContent(
                context,
                profile,
                canEdit: isOwner,
                sessionToken: sessionToken,
                viewerId: identity?.learnerId,
                viewerToken: identity?.sessionToken,
              ),
      ),
    );
  }

  Widget _buildProfileContent(
    BuildContext context,
    LearnerSocialProfile profile, {
    required bool canEdit,
    String? sessionToken,
    String? viewerId,
    String? viewerToken,
  }) {
    final theme = Theme.of(context);
    final avatar = getAvatarPreset(profile.avatarPreset);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Child Safety Notice Card
          Card(
            color: LearnTzColors.primary50,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: LearnTzRadii.borderMd,
              side: const BorderSide(color: LearnTzColors.primary200),
            ),
            child: Padding(
              padding: LearnTzSpacing.allMd,
              child: Row(
                children: [
                  const Icon(
                    Icons.security,
                    color: LearnTzColors.primary600,
                    size: 28,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Child-Safe Academic Identity',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: LearnTzColors.primary700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Personal details (real full names, phone numbers, exact birth dates, and locations) are strictly protected and never shown publicly.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: LearnTzColors.primary800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Main Academic Identity Card
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 46,
                    backgroundColor: avatar.primaryColor,
                    child: Icon(avatar.icon, size: 48, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    profile.displayName,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  AuthorKindChip(
                    kind: profile.accountKind,
                    isDemo: profile.isDemo,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    avatar.name,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: avatar.primaryColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (profile.bio != null && profile.bio!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      profile.bio!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 16),

                  // Stats Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildStatItem(
                        context,
                        icon: Icons.star_rounded,
                        color: Colors.amber.shade700,
                        value: '${profile.points}',
                        label: 'Points',
                      ),
                      _buildStatItem(
                        context,
                        icon: Icons.military_tech_rounded,
                        color: Colors.indigo,
                        value: '${profile.badgesCount}',
                        label: 'Badges',
                      ),
                      _buildStatItem(
                        context,
                        icon: _getVisibilityIcon(profile.profileVisibility),
                        color: Colors.teal,
                        value: _formatVisibility(profile.profileVisibility),
                        label: 'Privacy',
                      ),
                      _buildStatItem(
                        context,
                        icon: Icons.people_alt_outlined,
                        color: Colors.pink,
                        value: '${profile.followersCount}',
                        label: 'Followers',
                      ),
                      _buildStatItem(
                        context,
                        icon: Icons.person_add_outlined,
                        color: Colors.indigo,
                        value: '${profile.followingCount}',
                        label: 'Following',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Academic Interests
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.psychology, color: Colors.blueGrey),
                      const SizedBox(width: 8),
                      Text(
                        'Academic Interests',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (profile.academicInterests.isEmpty)
                    Text(
                      'No interests added yet. Customize below!',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.grey.shade600,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: profile.academicInterests.map((interest) {
                        return Chip(
                          label: Text(interest),
                          backgroundColor: theme.colorScheme.primary.withValues(
                            alpha: 0.1,
                          ),
                          labelStyle: TextStyle(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Edit Profile Button
          if (canEdit)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.edit),
              label: const Text(
                'Edit Profile & Privacy Settings',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              onPressed: () =>
                  _showEditDialog(context, profile, sessionToken: sessionToken),
            ),
          if (!canEdit && viewerId != null)
            _OtherLearnerActions(
              viewerId: viewerId,
              viewerToken: viewerToken,
              targetId: profile.learnerId,
              targetName: profile.displayName,
              initiallyFollowing: profile.viewerIsFollowing,
            ),
        ],
      ),
    );
  }

  Widget _buildStatItem(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String value,
    required String label,
  }) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(height: 6),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }

  IconData _getVisibilityIcon(String visibility) {
    switch (visibility) {
      case 'public':
        return Icons.public;
      case 'school_only':
        return Icons.school;
      case 'private':
        return Icons.lock;
      default:
        return Icons.visibility;
    }
  }

  String _formatVisibility(String visibility) {
    switch (visibility) {
      case 'public':
        return 'Public';
      case 'school_only':
        return 'School Only';
      case 'private':
        return 'Private';
      default:
        return visibility;
    }
  }

  void _showEditDialog(
    BuildContext context,
    LearnerSocialProfile profile, {
    String? sessionToken,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _EditProfileSheet(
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
    // Check for phone number patterns, @ emails, or http links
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Edit Academic Profile',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),

              // Avatar preset selector
              Text(
                'Choose Safe Educational Avatar',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 90,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: kAvatarPresets.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final preset = kAvatarPresets[index];
                    final isSelected = _selectedAvatar == preset.key;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedAvatar = preset.key),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? preset.primaryColor
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: CircleAvatar(
                              radius: 26,
                              backgroundColor: preset.primaryColor,
                              child: Icon(
                                preset.icon,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            preset.name.split(' ').first,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 10,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              // Display Name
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
              const SizedBox(height: 16),

              // Bio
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
              const SizedBox(height: 16),

              // Academic Interests
              Text(
                'Academic Interests',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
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
              const SizedBox(height: 16),

              // Privacy Controls
              Text(
                'Privacy & Community Visibility',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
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
              const SizedBox(height: 12),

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
              const SizedBox(height: 20),

              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onPressed: _isSaving ? null : _handleSave,
                child: _isSaving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        'Save Academic Profile',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OtherLearnerActions extends ConsumerStatefulWidget {
  final String viewerId, targetId, targetName;
  final String? viewerToken;
  final bool initiallyFollowing;
  const _OtherLearnerActions({
    required this.viewerId,
    required this.targetId,
    required this.targetName,
    this.viewerToken,
    this.initiallyFollowing = false,
  });
  @override
  ConsumerState<_OtherLearnerActions> createState() =>
      _OtherLearnerActionsState();
}

class _OtherLearnerActionsState extends ConsumerState<_OtherLearnerActions> {
  bool _busy = false;
  bool _following = false;
  @override
  void initState() {
    super.initState();
    _following = widget.initiallyFollowing;
  }

  Future<void> _run(Future<void> Function() fn, String ok) async {
    setState(() => _busy = true);
    try {
      await fn();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok)));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Action failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(socialRepositoryProvider);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            icon: Icon(
              _following
                  ? Icons.person_remove_outlined
                  : Icons.person_add_outlined,
            ),
            label: Text(_following ? 'Following' : 'Follow'),
            onPressed: _busy
                ? null
                : () => _run(() async {
                    final res = await repo.toggleFollow(
                      followerLearnerId: widget.viewerId,
                      targetLearnerId: widget.targetId,
                      sessionToken: widget.viewerToken,
                    );
                    if (mounted)
                      setState(
                        () => _following =
                            res['is_following'] as bool? ?? !_following,
                      );
                  }, 'Follow updated.'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.volume_off_outlined),
            label: const Text('Mute'),
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await repo.muteLearner(
                      muterLearnerId: widget.viewerId,
                      mutedLearnerId: widget.targetId,
                      sessionToken: widget.viewerToken,
                    );
                  }, 'Muted.'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.block_outlined),
            label: const Text('Block'),
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await repo.blockLearner(
                      blockerLearnerId: widget.viewerId,
                      blockedLearnerId: widget.targetId,
                      sessionToken: widget.viewerToken,
                    );
                  }, 'Blocked.'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Report'),
            onPressed: _busy
                ? null
                : () async {
                    await showDialog<bool>(
                      context: context,
                      builder: (_) => ModerationReportDialog(
                        reporterLearnerId: widget.viewerId,
                        targetType: 'learner_profile',
                        targetId: widget.targetId,
                        targetTitle: widget.targetName,
                        sessionToken: widget.viewerToken,
                      ),
                    );
                  },
          ),
        ],
      ),
    );
  }
}
