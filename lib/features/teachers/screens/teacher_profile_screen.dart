import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/geography/models/geography_selection.dart';
import '../../../core/geography/providers/geography_providers.dart';
import '../../../core/geography/widgets/geography_selector.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/user_friendly_error.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/storage/profile_picture_avatar.dart';
import '../../../core/storage/profile_picture_providers.dart';
import '../../../core/storage/profile_picture_service.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../learners/learner_models.dart';
import '../../learners/learner_providers.dart';
import '../teacher_models.dart';
import '../teacher_providers.dart';
import '../../social/social_providers.dart';
import '../widgets/teacher_specialisation_tile.dart';
import '../widgets/teacher_verification_status_card.dart';
import '../widgets/teacher_workspace_state_widgets.dart';

/// Teacher profile (view + edit). Country comes from the provisioned
/// `teacher_profiles` row — never from client-selected country state.
/// Editable fields are exactly the trigger-allowed columns; identity,
/// country, timestamps and verification status are never sent.
class TeacherProfileScreen extends ConsumerStatefulWidget {
  const TeacherProfileScreen({super.key});

  @override
  ConsumerState<TeacherProfileScreen> createState() =>
      _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends ConsumerState<TeacherProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _bioController = TextEditingController();
  final _qualController = TextEditingController();
  bool _isEditing = false;
  bool _isSaving = false;
  String? _lastUserId;
  String? _busySpecialisationId;
  GeographySelection? _geoSelection;
  bool _geoTouched = false;
  String? _resolvedAreaDisplay;

  Future<void> _pickProfilePicture() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 85,
    );
    if (image == null || !mounted) return;
    final bytes = await image.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 5 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)!.profilePictureTooLarge),
      ));
      return;
    }
    final mimeType = detectProfilePictureMimeType(bytes);
    if (mimeType == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)!.profilePictureUnavailable),
      ));
      return;
    }
    final profile = ref.read(myTeacherSocialProfileProvider).asData?.value;
    final service = ref.read(profilePictureServiceProvider);
    if (profile == null || service == null) return;
    try {
      await service.upload(
        ownerKind: 'teacher',
        ownerId: profile.userId,
        bytes: bytes,
        mimeType: mimeType,
      );
      ref.invalidate(myTeacherSocialProfileProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context)!.profilePictureChange),
        ));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context)!.profilePictureSaveFailed(formatUserFriendlyError(error))),
        ));
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bioController.dispose();
    _qualController.dispose();
    super.dispose();
  }

  void _seedControllers(TeacherProfile profile, {bool force = false}) {
    if (!force && _lastUserId == profile.userId && _isEditing) return;
    _lastUserId = profile.userId;
    _titleController.text = profile.professionalTitle ?? '';
    _bioController.text = profile.biography ?? '';
    _qualController.text = profile.qualificationSummary ?? '';
    _geoSelection ??= GeographySelection(countryCode: profile.countryCode);
    final areaId = profile.administrativeAreaId;
    if (areaId != null && areaId.isNotEmpty && _resolvedAreaDisplay == null) {
      Future.microtask(() async {
        try {
          final service = ref.read(geographyServiceProvider);
          if (service == null) return;
          final hydrated = await service.hydrateFromAreaId(
            countryCode: profile.countryCode,
            areaId: areaId,
          );
          if (!mounted) return;
          final lang = Localizations.localeOf(context).languageCode;
          final parts = [
            if (hydrated.region != null) hydrated.region!.localizedName(lang),
            if (hydrated.district != null)
              hydrated.district!.localizedName(lang),
            if (hydrated.ward != null) hydrated.ward!.localizedName(lang),
          ];
          setState(() {
            if (!_geoTouched) _geoSelection = hydrated;
            if (parts.isNotEmpty) {
              _resolvedAreaDisplay = parts.join(' · ');
            }
          });
        } catch (_) {}
      });
    }
  }

  Future<void> _save(TeacherProfile profile) async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    if (profile.verificationStatus == TeacherVerificationStatus.suspended) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    setState(() => _isSaving = true);
    try {
      final repository = ref.read(teacherRepositoryProvider);
      if (repository == null) throw StateError('not-configured');
      String? areaIdToSave = profile.administrativeAreaId;
      if (_geoTouched && _geoSelection != null) {
        final geoService = ref.read(geographyServiceProvider);
        if (geoService != null) {
          final levels = await geoService.resolveLevelsForCountry(
            profile.countryCode,
          );
          areaIdToSave = _geoSelection!.leafAreaId(levels);
        }
      }
      await repository.updateMyProfile(
        professionalTitle: _titleController.text,
        biography: _bioController.text,
        qualificationSummary: _qualController.text,
        administrativeAreaId: areaIdToSave,
      );
      _resolvedAreaDisplay = null;
      ref.invalidate(myTeacherProfileProvider);
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _isEditing = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.teacherProfileSavedMessage)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.teacherSaveFailedMessage)));
    }
  }

  String? _validateLen(String? value, int max) {
    final l10n = AppLocalizations.of(context)!;
    if (value != null && value.trim().length > max) {
      return l10n.teacherFieldTooLongMessage;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profileAsync = ref.watch(myTeacherProfileProvider);

    return Container(
      color: LearnTzColors.background,
      child: profileAsync.when(
        loading: () => const TeacherLoadingState(),
        error: (_, _) => TeacherErrorState(
          onRetry: () => ref.invalidate(myTeacherProfileProvider),
        ),
        data: (profile) {
          if (profile == null) return const TeacherNotProvisionedState();
          _seedControllers(profile);
          final latestAppAsync = ref.watch(
            myLatestVerificationApplicationProvider,
          );
          final catalogueAsync = ref.watch(educationCatalogProvider);
          return _buildBody(
            l10n,
            profile,
            latestAppAsync: latestAppAsync,
            catalogueAsync: catalogueAsync,
          );
        },
      ),
    );
  }

  Widget _buildBody(
    AppLocalizations l10n,
    TeacherProfile profile, {
    required AsyncValue<TeacherVerificationApplication?> latestAppAsync,
    required AsyncValue<EducationCatalog> catalogueAsync,
  }) {
    final isSuspended =
        profile.verificationStatus == TeacherVerificationStatus.suspended;
    final catalogue = catalogueAsync.asData?.value;
    // Catalogue failure degrades names to "Unknown"/raw codes with a notice
    // — never presented as "Not set".
    final countryName =
        catalogue?.country(profile.countryCode)?.name ??
        (catalogueAsync.hasError
            ? l10n.teacherUnknownValue
            : profile.countryCode);
    final systemName =
        catalogue?.system(profile.educationSystemId)?.name ??
        (profile.educationSystemId == null
            ? l10n.teacherNotSet
            : l10n.teacherUnknownValue);
    final schoolName =
        catalogue?.school(profile.schoolId)?.name ??
        (profile.schoolId == null
            ? l10n.teacherNotSet
            : l10n.teacherUnknownValue);
    final initials = _initials(profile.fullName);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppCard(
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: _pickProfilePicture,
                      child: Consumer(builder: (context, ref, _) {
                        final social = ref.watch(myTeacherSocialProfileProvider).asData?.value;
                        return ProfilePictureAvatar(
                          storagePath: social?.avatarStoragePath,
                          viewerKind: 'teacher',
                          initials: initials,
                          size: AppAvatarSize.xl,
                          semanticLabel: profile.fullName.isEmpty ? null : profile.fullName,
                        );
                      }),
                    ),
                    const SizedBox(width: LearnTzSpacing.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.fullName.isEmpty
                                ? l10n.teacherWelcomeTitle
                                : profile.fullName,
                            style: LearnTzTypography.h3.copyWith(
                              color: LearnTzColors.textPrimary,
                            ),
                          ),
                          if ((profile.professionalTitle ?? '')
                              .trim()
                              .isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              profile.professionalTitle!.trim(),
                              style: LearnTzTypography.bodyRegular.copyWith(
                                color: LearnTzColors.textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: LearnTzSpacing.xs + 2),
                          AppBadge(
                            label: profile.countryCode.toUpperCase(),
                            variant: AppBadgeVariant.info,
                            size: AppBadgeSize.sm,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (isSuspended) ...[
                const TeacherSuspendedBanner(),
                const SizedBox(height: 14),
              ],
              latestAppAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => TeacherSectionError(
                  body: l10n.teacherLatestApplicationLoadFailedBody,
                  onRetry: () =>
                      ref.invalidate(myLatestVerificationApplicationProvider),
                ),
                data: (latestApp) => TeacherVerificationStatusCard(
                  status: profile.verificationStatus,
                  latestApplication: latestApp,
                  onSubmitVerification: () =>
                      context.push(AppRoutes.teacherOnboardingVerification),
                ),
              ),
              const SizedBox(height: 14),
              _buildFormSection(
                l10n,
                profile,
                countryName,
                systemName,
                schoolName,
                isSuspended: isSuspended,
                showCatalogueNotice: catalogueAsync.hasError,
              ),
              const SizedBox(height: 14),
              if (profile.verificationStatus ==
                  TeacherVerificationStatus.verified) ...[
                _TeacherSchoolAssociationCard(
                  countryCode: profile.countryCode,
                  currentSchoolName: schoolName,
                  isSuspended: isSuspended,
                ),
                const SizedBox(height: 14),
              ],
              _buildSpecialisations(l10n, catalogue, isSuspended: isSuspended),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFormSection(
    AppLocalizations l10n,
    TeacherProfile profile,
    String countryName,
    String systemName,
    String schoolName, {
    bool isSuspended = false,
    bool showCatalogueNotice = false,
  }) {
    final readField = _ReadOnlyField.new;
    return AppCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Stacked on narrow screens: long localized titles (e.g.
            // Kiswahili) plus the edit button exceed a 320px card.
            LayoutBuilder(
              builder: (context, constraints) {
                final title = Text(
                  l10n.teacherProfileTitle,
                  style: LearnTzTypography.h4.copyWith(
                    color: LearnTzColors.textPrimary,
                  ),
                );
                final trailing = isSuspended
                    ? AppBadge(
                        label: l10n.teacherReadOnlyLabel,
                        variant: AppBadgeVariant.error,
                        size: AppBadgeSize.sm,
                        icon: Icons.lock_outline,
                      )
                    : _isEditing
                    ? const SizedBox.shrink()
                    : AppButton(
                        label: l10n.teacherEditProfileTitle,
                        size: AppButtonSize.md,
                        variant: AppButtonVariant.outlined,
                        icon: Icons.edit_outlined,
                        onPressed: () => setState(() => _isEditing = true),
                      );
                if (constraints.maxWidth < 480) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      if (isSuspended || !_isEditing) ...[
                        const SizedBox(height: LearnTzSpacing.sm),
                        trailing,
                      ],
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: title),
                    trailing,
                  ],
                );
              },
            ),
            const SizedBox(height: LearnTzSpacing.md),
            if (showCatalogueNotice) ...[
              Text(
                l10n.teacherCatalogueUnavailableBody,
                style: LearnTzTypography.bodySmall.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
              const SizedBox(height: LearnTzSpacing.sm),
            ],
            readField(label: l10n.teacherCountryLabel, value: countryName),
            readField(
              label: l10n.teacherEducationSystemLabel,
              value: systemName,
            ),
            readField(label: l10n.teacherSchoolLabel, value: schoolName),
            readField(
              label: l10n.teacherAdministrativeAreaLabel,
              value: _resolvedAreaDisplay ??
                  (profile.administrativeAreaId != null
                      ? profile.administrativeAreaId!
                      : l10n.teacherNotSet),
            ),
            const SizedBox(height: LearnTzSpacing.lg),
            if (isSuspended) ...[
              Semantics(
                container: true,
                label: l10n.teacherSuspendedReadOnlyBody,
                child: Text(
                  l10n.teacherSuspendedReadOnlyBody,
                  style: LearnTzTypography.bodyRegular.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: LearnTzSpacing.md),
            ] else if (_isEditing) ...[
              AppTextField(
                label: l10n.teacherProfessionalTitleLabel,
                hint: l10n.teacherProfessionalTitleHint,
                controller: _titleController,
                validator: (v) => _validateLen(v, 80),
                helperText: l10n.teacherFieldLengthCounter(
                  _titleController.text.trim().length,
                  80,
                ),
                maxLines: 1,
              ),
              const SizedBox(height: LearnTzSpacing.md),
              Text(
                l10n.teacherAdministrativeAreaLabel,
                style: LearnTzTypography.bodySmall.copyWith(
                  fontWeight: FontWeight.w700,
                  color: LearnTzColors.textPrimary,
                ),
              ),
              const SizedBox(height: LearnTzSpacing.xs),
              GeographySelector(
                initialSelection:
                    _geoSelection ??
                    GeographySelection(countryCode: profile.countryCode),
                showLocalityInput: false,
                allowReportMissingLocality: false,
                onChanged: (selection) {
                  _geoTouched = true;
                  _geoSelection = selection;
                },
              ),
              const SizedBox(height: LearnTzSpacing.md),
              AppTextField(
                label: l10n.teacherBiographyLabel,
                hint: l10n.teacherBiographyHint,
                controller: _bioController,
                validator: (v) => _validateLen(v, 1000),
                helperText: l10n.teacherFieldLengthCounter(
                  _bioController.text.trim().length,
                  1000,
                ),
                maxLines: 4,
              ),
              const SizedBox(height: LearnTzSpacing.md),
              AppTextField(
                label: l10n.teacherQualificationsLabel,
                hint: l10n.teacherQualificationsHint,
                controller: _qualController,
                validator: (v) => _validateLen(v, 2000),
                helperText: l10n.teacherFieldLengthCounter(
                  _qualController.text.trim().length,
                  2000,
                ),
                maxLines: 5,
              ),
              const SizedBox(height: LearnTzSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: l10n.teacherCancelAction,
                      variant: AppButtonVariant.outlined,
                      isFullWidth: true,
                      onPressed: _isSaving
                          ? null
                          : () {
                              _seedControllers(profile, force: true);
                              setState(() => _isEditing = false);
                            },
                    ),
                  ),
                  const SizedBox(width: LearnTzSpacing.md),
                  Expanded(
                    child: AppButton(
                      label: l10n.teacherSaveChangesAction,
                      isFullWidth: true,
                      isLoading: _isSaving,
                      onPressed: () => _save(profile),
                    ),
                  ),
                ],
              ),
            ] else ...[
              _valueOrNotSet(l10n, profile.professionalTitle),
              _valueOrNotSet(l10n, profile.biography),
              _valueOrNotSet(l10n, profile.qualificationSummary),
            ],
          ],
        ),
      ),
    );
  }

  Widget _valueOrNotSet(AppLocalizations l10n, String? value) {
    final text = (value ?? '').trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: LearnTzSpacing.sm),
      child: Text(
        text.isEmpty ? l10n.teacherNotSet : text,
        style: LearnTzTypography.bodyRegular.copyWith(
          color: text.isEmpty
              ? LearnTzColors.textSecondary
              : LearnTzColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildSpecialisations(
    AppLocalizations l10n,
    EducationCatalog? catalogue, {
    bool isSuspended = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.teacherSpecialisationsTitle,
          style: LearnTzTypography.h4.copyWith(
            color: LearnTzColors.textPrimary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        ref
            .watch(myTeacherSpecialisationsProvider)
            .when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => TeacherSectionError(
                body: l10n.teacherSpecialisationsLoadFailedBody,
                onRetry: () => ref.invalidate(myTeacherSpecialisationsProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Text(
                    l10n.teacherSpecialisationsEmpty,
                    style: LearnTzTypography.bodyRegular.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final spec in items) ...[
                      TeacherSpecialisationTile(
                        specialisation: spec,
                        levelName: catalogue
                            ?.level(spec.educationLevelId)
                            ?.name,
                        gradeName: spec.gradeId == null
                            ? null
                            : catalogue?.grade(spec.gradeId)?.name,
                        isBusy: _busySpecialisationId == spec.id,
                        onDeactivate: !isSuspended && spec.isActive
                            ? () => _confirmDeactivate(l10n, spec)
                            : null,
                      ),
                      const SizedBox(height: LearnTzSpacing.sm),
                    ],
                  ],
                );
              },
            ),
      ],
    );
  }

  Future<void> _confirmDeactivate(
    AppLocalizations l10n,
    TeacherSpecialisation specialisation,
  ) async {
    final confirmed = await AppDialog.show<bool>(
      context: context,
      title: l10n.teacherDeactivateConfirmTitle,
      description: l10n.teacherDeactivateConfirmMessage,
      confirmLabel: l10n.teacherDeactivateSpecialisation,
      cancelLabel: l10n.teacherCancelAction,
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    await _deactivateSpecialisation(specialisation.id);
  }

  Future<void> _deactivateSpecialisation(String id) async {
    if (_busySpecialisationId != null) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busySpecialisationId = id);
    try {
      final repository = ref.read(teacherRepositoryProvider);
      if (repository == null) throw StateError('not-configured');
      await repository.deactivateMySpecialisation(id);
      ref.invalidate(myTeacherSpecialisationsProvider);
      if (!mounted) return;
      setState(() => _busySpecialisationId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.teacherSpecialisationDeactivatedMessage)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busySpecialisationId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.teacherSpecialisationDeactivateFailedMessage),
        ),
      );
    }
  }

  String _initials(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return 'LT';
    final parts = clean.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return clean.substring(0, clean.length >= 2 ? 2 : 1).toUpperCase();
  }
}

class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final labelStyle = LearnTzTypography.caption.copyWith(
      color: LearnTzColors.textSecondary,
      fontWeight: FontWeight.w600,
    );
    final valueStyle = LearnTzTypography.bodyRegular.copyWith(
      color: LearnTzColors.textPrimary,
    );
    // Stacked on narrow screens / long labels; side-by-side otherwise.
    return Semantics(
      container: true,
      label: '$label: $value',
      child: Padding(
        padding: const EdgeInsets.only(bottom: LearnTzSpacing.sm),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 520 || label.length > 24;
            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: labelStyle),
                  const SizedBox(height: 2),
                  Text(value, style: valueStyle),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 170, child: Text(label, style: labelStyle)),
                Expanded(child: Text(value, style: valueStyle)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TeacherSchoolAssociationCard extends ConsumerStatefulWidget {
  const _TeacherSchoolAssociationCard({
    required this.countryCode,
    required this.currentSchoolName,
    required this.isSuspended,
  });

  final String countryCode;
  final String currentSchoolName;
  final bool isSuspended;

  @override
  ConsumerState<_TeacherSchoolAssociationCard> createState() =>
      _TeacherSchoolAssociationCardState();
}

class _TeacherSchoolAssociationCardState
    extends ConsumerState<_TeacherSchoolAssociationCard> {
  bool _busy = false;
  late Future<List<Map<String, dynamic>>> _associationsFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _associationsFuture = ref
        .read(socialRepositoryProvider)
        .getMyTeacherSchoolAssociations()
        .catchError((_) => <Map<String, dynamic>>[]);
  }

  Future<void> _requestAssociation() async {
    final repo = ref.read(socialRepositoryProvider);
    final pages = await repo.searchSchoolPages(
      countryCode: widget.countryCode,
      pageSize: 30,
    );
    if (!mounted) return;
    final candidates = pages
        .where((p) => p['school_id'] != null)
        .toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active school pages found in your country.'),
        ),
      );
      return;
    }
    String selectedSchoolId = candidates.first['school_id'].toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Request School Association'),
          content: DropdownButtonFormField<String>(
            initialValue: selectedSchoolId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'School',
              border: OutlineInputBorder(),
            ),
            items: candidates
                .map(
                  (p) => DropdownMenuItem(
                    value: p['school_id'].toString(),
                    child: Text(
                      p['display_name']?.toString() ?? 'School',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setDialogState(() => selectedSchoolId = v);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Send Request'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await repo.requestSchoolTeacherAssociation(selectedSchoolId);
      if (!mounted) return;
      setState(() {
        _reload();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('School association request sent.')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatUserFriendlyError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _associationsFuture,
        builder: (context, snapshot) {
          final items = snapshot.data ?? const [];
          final active = items
              .where((a) => a['status'] == 'active')
              .firstOrNull;
          final pending = items
              .where((a) => a['status'] == 'pending')
              .firstOrNull;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'School Association',
                style: LearnTzTypography.h4.copyWith(
                  color: LearnTzColors.textPrimary,
                ),
              ),
              const SizedBox(height: LearnTzSpacing.xs),
              Text(
                active != null
                    ? 'Associated with ${widget.currentSchoolName}'
                    : pending != null
                        ? 'Association request pending school approval'
                        : 'Not associated with a school page yet.',
                style: LearnTzTypography.bodyRegular.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
              if (!widget.isSuspended && active == null && pending == null) ...[
                const SizedBox(height: LearnTzSpacing.sm),
                AppButton(
                  label: 'Request School Association',
                  variant: AppButtonVariant.outlined,
                  icon: Icons.account_balance_outlined,
                  onPressed: _busy ? null : _requestAssociation,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
