import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/components/components.dart';
import '../../core/design_system/tokens/design_tokens.dart';
import 'study_lock_models.dart';
import 'study_lock_providers.dart';

class ParentStudyLockScreen extends ConsumerStatefulWidget {
  const ParentStudyLockScreen({
    required this.learnerId,
    required this.deviceId,
    this.deviceName = 'Learner Device',
    super.key,
  });

  final String learnerId;
  final String deviceId;
  final String deviceName;

  @override
  ConsumerState<ParentStudyLockScreen> createState() =>
      _ParentStudyLockScreenState();
}

class _ParentStudyLockScreenState extends ConsumerState<ParentStudyLockScreen> {
  bool _isBusy = false;
  String? _issuedReleaseToken;
  String? _message;

  StudyLockOverviewKey get _key => (
        learnerId: widget.learnerId,
        deviceId: widget.deviceId,
        sessionToken: null,
      );

  @override
  Widget build(BuildContext context) {
    final capAsync = ref.watch(studyLockCapabilitiesProvider);
    final overviewAsync = ref.watch(studyLockOverviewProvider(_key));

    return Scaffold(
      appBar: AppBar(
        title: Text('Study Lock • ${widget.deviceName}'),
        backgroundColor: const Color(0xFF0F4C81),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(studyLockCapabilitiesProvider);
              ref.invalidate(studyLockOverviewProvider(_key));
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                capAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => const AppCard(
                    child: Text('Could not read Android enforcement capabilities.'),
                  ),
                  data: (cap) => _buildCapabilityCard(cap),
                ),
                const SizedBox(height: 12),
                if (_message != null) ...[
                  AppCard(child: Text(_message!)),
                  const SizedBox(height: 12),
                ],
                if (_issuedReleaseToken != null) ...[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Single-Use Release Token (expires in 15 min)',
                          style: LearnTzTypography.h4,
                        ),
                        const SizedBox(height: 6),
                        SelectableText(_issuedReleaseToken!),
                        const SizedBox(height: 8),
                        AppButton(
                          label: 'Copy Token',
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: _issuedReleaseToken!),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Release token copied.'),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                overviewAsync.when(
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                  error: (err, _) => AppCard(
                    child: Text('Unable to load Study Lock overview: $err'),
                  ),
                  data: (overview) {
                    if (overview == null) {
                      return const AppCard(
                        child: Text('Sign in as an authorized parent to manage Study Lock.'),
                      );
                    }
                    return _buildOverviewBody(overview);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCapabilityCard(StudyLockDeviceCapabilities cap) {
    final isEnforceable = cap.canGuaranteeBlocking;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isEnforceable ? Icons.verified_user : Icons.info_outline,
                color: isEnforceable
                    ? const Color(0xFF059669)
                    : const Color(0xFFD97706),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Device Enforcement: ${cap.capabilityState.label}',
                  style: LearnTzTypography.h4,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            cap.limitationNote,
            style: LearnTzTypography.bodySmall.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          if (cap.capabilityState == DeviceCapabilityState.permissionRequired) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => ref
                  .read(studyLockBridgeProvider)
                  .openUsageAccessSettings(),
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: const Text('Open Usage Access Settings'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOverviewBody(StudyLockOverview overview) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Status Overview', style: LearnTzTypography.h3),
              const SizedBox(height: 8),
              Text('Restriction status: ${overview.restrictionStatus}'),
              Text('Learning task status: ${overview.taskStatus}'),
              Text(
                'Selected apps: ${overview.selectedAppsCount} • Verified OS-enforced: ${overview.verifiedEnforcedAppsCount}',
                style: LearnTzTypography.bodySmall.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton(
                    label: overview.isEnabled
                        ? 'Turn Off Study Lock'
                        : 'Activate Study Lock',
                    onPressed: _isBusy
                        ? null
                        : () => _toggleEnabled(!overview.isEnabled),
                  ),
                  AppButton(
                    label: 'Assign Learning Target',
                    onPressed: _isBusy ? null : _showAssignTargetDialog,
                  ),
                  AppButton(
                    label: 'Authorize Release',
                    onPressed: (_isBusy || !overview.configured)
                        ? null
                        : _authorizeRelease,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Assigned Learning Targets', style: LearnTzTypography.h3),
              const SizedBox(height: 8),
              if (overview.assignments.isEmpty)
                const Text('No targets assigned yet.')
              else
                ...overview.assignments.map(
                  (a) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${a.targetType.toUpperCase()} • ${a.targetId.substring(0, 8)}…'),
                    subtitle: Text(
                      'Task: ${a.completionStatus} • Release: ${a.releaseStatus}',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _toggleEnabled(bool enabled) async {
    final repo = ref.read(studyLockRepositoryProvider);
    if (repo == null) return;
    setState(() {
      _isBusy = true;
      _message = null;
    });
    try {
      await repo.configure(
        learnerId: widget.learnerId,
        deviceId: widget.deviceId,
        isEnabled: enabled,
      );
      ref.invalidate(studyLockOverviewProvider(_key));
      setState(() {
        _message = enabled
            ? 'Study Lock activated in backend policy.'
            : 'Study Lock disabled.';
      });
    } catch (e) {
      setState(() => _message = 'Unable to update Study Lock: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _authorizeRelease() async {
    final repo = ref.read(studyLockRepositoryProvider);
    if (repo == null) return;
    setState(() {
      _isBusy = true;
      _message = null;
    });
    try {
      final token = await repo.authorizeRelease(
        learnerId: widget.learnerId,
        deviceId: widget.deviceId,
      );
      ref.invalidate(studyLockOverviewProvider(_key));
      setState(() {
        _issuedReleaseToken = token;
        _message =
            'Release authorized. Share this single-use token with the learner device.';
      });
    } catch (e) {
      setState(() => _message = 'Release authorization failed: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _showAssignTargetDialog() async {
    final targetIdCtrl = TextEditingController();
    String targetType = 'lesson';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign Learning Target'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: targetType,
              items: const [
                DropdownMenuItem(value: 'lesson', child: Text('Lesson')),
                DropdownMenuItem(
                  value: 'specific_competence',
                  child: Text('Specific Competence'),
                ),
                DropdownMenuItem(
                  value: 'main_competence',
                  child: Text('Main Competence'),
                ),
                DropdownMenuItem(value: 'subject', child: Text('Subject')),
              ],
              onChanged: (v) {
                if (v != null) targetType = v;
              },
              decoration: const InputDecoration(labelText: 'Target Type'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: targetIdCtrl,
              decoration: const InputDecoration(labelText: 'Target UUID'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Assign'),
          ),
        ],
      ),
    );
    if (ok == true && targetIdCtrl.text.trim().isNotEmpty) {
      final repo = ref.read(studyLockRepositoryProvider);
      await repo?.assignTarget(
        learnerId: widget.learnerId,
        deviceId: widget.deviceId,
        targetType: targetType,
        targetId: targetIdCtrl.text.trim(),
      );
      ref.invalidate(studyLockOverviewProvider(_key));
    }
    targetIdCtrl.dispose();
  }
}
