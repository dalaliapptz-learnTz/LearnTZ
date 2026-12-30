import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/components/components.dart';
import '../../core/design_system/tokens/design_tokens.dart';
import 'study_lock_models.dart';
import 'study_lock_providers.dart';

/// Distraction-free learner view showing assigned targets, restriction status,
/// device capability limitations, and audited emergency access.
class LearnerStudyLockScreen extends ConsumerStatefulWidget {
  const LearnerStudyLockScreen({
    required this.learnerId,
    required this.deviceId,
    this.sessionToken,
    super.key,
  });

  final String learnerId;
  final String deviceId;
  final String? sessionToken;

  @override
  ConsumerState<LearnerStudyLockScreen> createState() =>
      _LearnerStudyLockScreenState();
}

class _LearnerStudyLockScreenState
    extends ConsumerState<LearnerStudyLockScreen> {
  final _tokenController = TextEditingController();
  bool _isBusy = false;
  String? _statusMessage;

  StudyLockOverviewKey get _key => (
        learnerId: widget.learnerId,
        deviceId: widget.deviceId,
        sessionToken: widget.sessionToken,
      );

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final capAsync = ref.watch(studyLockCapabilitiesProvider);
    final overviewAsync = ref.watch(studyLockOverviewProvider(_key));

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Study Lock'),
        backgroundColor: const Color(0xFF0F4C81),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          capAsync.maybeWhen(
            data: (cap) => AppCard(
              child: Text(
                'Device status: ${cap.capabilityState.label}. ${cap.limitationNote}',
                style: LearnTzTypography.bodySmall.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
          const SizedBox(height: 12),
          if (_statusMessage != null) ...[
            AppCard(child: Text(_statusMessage!)),
            const SizedBox(height: 12),
          ],
          overviewAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const AppCard(
              child: Text('Could not load your Study Lock status right now.'),
            ),
            data: (overview) {
              if (overview == null || !overview.configured) {
                return const AppCard(
                  child: Text('Study Lock is not active on this device.'),
                );
              }
              return _buildBody(overview);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBody(StudyLockOverview overview) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Restriction: ${overview.restrictionStatus}', style: LearnTzTypography.h3),
              const SizedBox(height: 4),
              Text('Task status: ${overview.taskStatus}'),
              const SizedBox(height: 8),
              const Text(
                'Completing learning tasks shows your parent you are done, but does not automatically release restrictions. Only your parent can approve release.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (overview.assignments.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Assigned Targets', style: LearnTzTypography.h4),
                const SizedBox(height: 8),
                for (final a in overview.assignments)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '• ${a.targetType} — ${a.completionStatus}',
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Enter Parent Release Token', style: LearnTzTypography.h4),
              const SizedBox(height: 8),
              TextField(
                controller: _tokenController,
                decoration: const InputDecoration(
                  hintText: 'slr_...',
                ),
              ),
              const SizedBox(height: 10),
              AppButton(
                label: 'Apply Parent Release',
                onPressed: _isBusy ? null : _consumeRelease,
              ),
            ],
          ),
        ),
        if (overview.emergencyAccessEnabled) ...[
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _isBusy ? null : _triggerEmergency,
            icon: const Icon(Icons.warning_amber_outlined),
            label: const Text('Emergency Access (notifies parent)'),
          ),
        ],
      ],
    );
  }

  Future<void> _consumeRelease() async {
    final token = _tokenController.text.trim();
    if (token.isEmpty) return;
    final repo = ref.read(studyLockRepositoryProvider);
    if (repo == null) return;
    setState(() => _isBusy = true);
    try {
      await repo.consumeRelease(
        learnerId: widget.learnerId,
        deviceId: widget.deviceId,
        releaseToken: token,
        sessionToken: widget.sessionToken,
      );
      // Only remove local Android policy AFTER backend confirms release!
      await ref.read(studyLockBridgeProvider).syncPolicyState(
            restrictionStatus: 'RELEASED',
            restrictedPackages: const [],
            lastSync: DateTime.now(),
          );
      ref.invalidate(studyLockOverviewProvider(_key));
      setState(() => _statusMessage = 'Parent release applied.');
    } catch (_) {
      setState(() => _statusMessage = 'Release token was invalid, expired, or already used.');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _triggerEmergency() async {
    final repo = ref.read(studyLockRepositoryProvider);
    if (repo == null) return;
    setState(() => _isBusy = true);
    try {
      await repo.triggerEmergencyAccess(
        learnerId: widget.learnerId,
        deviceId: widget.deviceId,
        reason: 'Learner emergency access',
        sessionToken: widget.sessionToken,
      );
      ref.invalidate(studyLockOverviewProvider(_key));
      setState(() {
        _statusMessage =
            'Emergency access recorded and your parent has been notified. This does not permanently disable Study Lock.';
      });
    } catch (_) {
      setState(() => _statusMessage = 'Emergency access could not be activated.');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }
}
