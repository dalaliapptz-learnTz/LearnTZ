import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../learners/learner_providers.dart';
import '../social_models.dart';
import '../social_providers.dart';

class ChallengesAndLeaderboardScreen extends ConsumerStatefulWidget {
  const ChallengesAndLeaderboardScreen({super.key});

  @override
  ConsumerState<ChallengesAndLeaderboardScreen> createState() =>
      _ChallengesAndLeaderboardScreenState();
}

class _ChallengesAndLeaderboardScreenState
    extends ConsumerState<ChallengesAndLeaderboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    final activeLearner = ref.watch(activeLearnerProvider);
    final learnerId = identity?.learnerId ?? activeLearner?.id;
    final sessionToken = identity?.sessionToken;

    if (learnerId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Challenges & Leaderboards')),
        body: const Center(
          child: Text('Please select an active learner to view competitions.'),
        ),
      );
    }

    LeaderboardArgs leaderboardArgs(String scope, String? scopeId) => (
      viewerLearnerId: learnerId,
      scope: scope,
      scopeId: scopeId,
      limit: 25,
      sessionToken: sessionToken,
      subjectId: null,
      challengeId: null,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic Challenges & Arena'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.emoji_events_outlined), text: 'Competitions'),
            Tab(icon: Icon(Icons.leaderboard_outlined), text: 'Leaderboard'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(
                activeChallengesProvider((
                  learnerId: learnerId,
                  sessionToken: sessionToken,
                )),
              );
              ref.invalidate(
                communityLeaderboardProvider(
                  leaderboardArgs('country', activeLearner?.countryCode),
                ),
              );
            },
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _ChallengesTab(learnerId: learnerId, sessionToken: sessionToken),
          _LeaderboardTab(
            viewerLearnerId: learnerId,
            sessionToken: sessionToken,
            countryCode: activeLearner?.countryCode,
            schoolId: activeLearner?.schoolId,
            gradeId: activeLearner?.gradeId,
          ),
        ],
      ),
    );
  }
}

class _ChallengesTab extends ConsumerWidget {
  final String learnerId;
  final String? sessionToken;

  const _ChallengesTab({required this.learnerId, this.sessionToken});

  String _formatType(String type) {
    switch (type) {
      case 'speed_math':
        return 'Speed Math ⚡';
      case 'weekly_olympiad':
        return 'Weekly Olympiad 🏅';
      case 'monthly_championship':
        return 'Championship 🏆';
      case 'science_quest':
        return 'Science Quest 🔬';
      default:
        return 'Daily Quiz 🎯';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challengesAsync = ref.watch(
      activeChallengesProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );

    return challengesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => Center(child: Text('Error: $err')),
      data: (challenges) {
        if (challenges.isEmpty) {
          return const Center(
            child: Text(
              'No active competitions at the moment. Check back soon!',
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: challenges.length,
          separatorBuilder: (context, index) => const SizedBox(height: 14),
          itemBuilder: (context, index) {
            final challenge = challenges[index];
            final hasCompleted = challenge.attemptStatus == 'completed';

            return Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade100,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _formatType(challenge.challengeType),
                            style: TextStyle(
                              color: Colors.amber.shade900,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              color: Colors.amber,
                              size: 20,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '+${challenge.rewardPoints} pts',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      challenge.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      challenge.description,
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        if (hasCompleted) ...[
                          Icon(
                            Icons.check_circle,
                            color: Colors.green.shade600,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Completed (Score: ${challenge.learnerScore}%)',
                            style: TextStyle(
                              color: Colors.green.shade700,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ] else ...[
                          Icon(
                            Icons.timer_outlined,
                            color: Colors.grey.shade600,
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${challenge.totalQuestions} questions',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                        const Spacer(),
                        FilledButton(
                          onPressed: () =>
                              _startChallenge(context, ref, challenge),
                          child: Text(
                            !challenge.canAttemptScored
                                ? 'Practice Again'
                                : hasCompleted
                                ? 'Try Again'
                                : 'Enter Challenge',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _startChallenge(
    BuildContext context,
    WidgetRef ref,
    AcademicChallenge challenge,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => _ChallengeRunnerDialog(
        challenge: challenge,
        learnerId: learnerId,
        sessionToken: sessionToken,
        onCompleted: () {
          ref.invalidate(
            activeChallengesProvider((
              learnerId: learnerId,
              sessionToken: sessionToken,
            )),
          );
          ref.invalidate(
            learnerSocialProfileProvider((
              learnerId: learnerId,
              sessionToken: sessionToken,
            )),
          );
        },
      ),
    );
  }
}

/// Phase 4 runner: questions and grading are server-authoritative. The
/// server issues questions without answers plus a single-use attempt token;
/// the client submits chosen option indexes with a stable idempotency key
/// (generated once per attempt, reused on retry) and displays the server
/// score. No client-side scoring or answer keys anywhere.
class _ChallengeRunnerDialog extends ConsumerStatefulWidget {
  final AcademicChallenge challenge;
  final String learnerId;
  final String? sessionToken;
  final VoidCallback onCompleted;

  const _ChallengeRunnerDialog({
    required this.challenge,
    required this.learnerId,
    this.sessionToken,
    required this.onCompleted,
  });

  @override
  ConsumerState<_ChallengeRunnerDialog> createState() =>
      _ChallengeRunnerDialogState();
}

class _ChallengeRunnerDialogState
    extends ConsumerState<_ChallengeRunnerDialog> {
  List<ChallengeQuestion> _questions = const [];
  String? _attemptToken;
  String? _startError;
  bool _isLoading = true;
  int _currentQuestionIndex = 0;
  final List<int> _selectedAnswers = [];
  late DateTime _startTime;
  bool _isSubmitting = false;

  /// Stable per-attempt idempotency key (regenerated only on a fresh entry).
  late final String _idempotencyKey =
      '${widget.challenge.id}:${widget.learnerId}:${DateTime.now().microsecondsSinceEpoch}';

  @override
  void initState() {
    super.initState();
    _startTime = DateTime.now();
    _loadQuestions();
  }

  Future<void> _loadQuestions() async {
    try {
      final result = await ref
          .read(socialRepositoryProvider)
          .participateInChallenge(
            challengeId: widget.challenge.id,
            learnerId: widget.learnerId,
            sessionToken: widget.sessionToken,
          );
      if (!mounted) return;
      setState(() {
        _attemptToken = result.attemptToken;
        _questions = result.questions;
        _isLoading = false;
        if (_questions.isEmpty) {
          _startError = 'No questions are available for this challenge yet.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _startError = 'Could not start this challenge. Please try again.';
      });
    }
  }

  Future<void> _handleAnswer(int optionIndex) async {
    _selectedAnswers.add(optionIndex);

    if (_currentQuestionIndex + 1 < _questions.length) {
      setState(() => _currentQuestionIndex++);
      return;
    }

    setState(() => _isSubmitting = true);
    final timeSpent = DateTime.now().difference(_startTime).inSeconds;
    final repo = ref.read(socialRepositoryProvider);

    try {
      final result = await repo.submitChallengeAttempt(
        challengeId: widget.challenge.id,
        learnerId: widget.learnerId,
        answers: List<int>.from(_selectedAnswers),
        timeSpentSeconds: timeSpent,
        attemptToken: _attemptToken ?? '',
        idempotencyKey: _idempotencyKey,
        sessionToken: widget.sessionToken,
      );

      if (mounted) {
        Navigator.pop(context);
        widget.onCompleted();
        _showResultDialog(result);
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to submit: $e')));
      }
    }
  }

  void _showResultDialog(Map<String, dynamic> result) {
    final serverScore = (result['score'] as num?)?.toInt() ?? 0;
    final earnedPoints = result['earned_points'] ?? 0;
    final awardedBadge = result['awarded_badge'];
    final scoredAttempt = result['scored_attempt'] as bool? ?? true;
    final replayed = result['idempotent_replay'] as bool? ?? false;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🎉 Challenge Completed!'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Your Score: $serverScore%',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (scoredAttempt)
              Text('Points Earned: +$earnedPoints pts')
            else
              const Text(
                'Practice attempt — scored attempts are complete, '
                'so no points were awarded.',
              ),
            if (replayed) const Text('This submission was already recorded.'),
            if (awardedBadge != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.military_tech, color: Colors.amber),
                    const SizedBox(width: 8),
                    Text(
                      'Badge Awarded: $awardedBadge',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Great!'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading challenge questions...'),
          ],
        ),
      );
    }

    if (_startError != null || _questions.isEmpty) {
      return AlertDialog(
        title: Text(widget.challenge.title),
        content: Text(_startError ?? 'No questions available.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      );
    }

    if (_isSubmitting) {
      return const AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Grading attempt...'),
          ],
        ),
      );
    }

    final currentQ = _questions[_currentQuestionIndex];

    return AlertDialog(
      title: Row(
        children: [
          Text('Question ${_currentQuestionIndex + 1} of ${_questions.length}'),
          const Spacer(),
          Text(
            widget.challenge.title,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              currentQ.prompt,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            ...List.generate(currentQ.options.length, (optIdx) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: () => _handleAnswer(optIdx),
                  child: Text(
                    '   ${String.fromCharCode(65 + optIdx)}. ${currentQ.options[optIdx]}',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Quit'),
        ),
      ],
    );
  }
}

class _LeaderboardTab extends ConsumerStatefulWidget {
  final String viewerLearnerId;
  final String? sessionToken;
  final String? countryCode;
  final String? schoolId;
  final String? gradeId;

  const _LeaderboardTab({
    required this.viewerLearnerId,
    this.sessionToken,
    this.countryCode,
    this.schoolId,
    this.gradeId,
  });

  @override
  ConsumerState<_LeaderboardTab> createState() => _LeaderboardTabState();
}

class _LeaderboardTabState extends ConsumerState<_LeaderboardTab> {
  String _selectedScope = 'country';

  @override
  Widget build(BuildContext context) {
    final scopeId = switch (_selectedScope) {
      'country' => widget.countryCode,
      'school' => widget.schoolId,
      'class' => widget.gradeId,
      _ => null,
    };
    final isChallengeScope = _selectedScope == 'challenge';

    final leaderboardAsync = ref.watch(
      communityLeaderboardProvider((
        viewerLearnerId: widget.viewerLearnerId,
        scope: _selectedScope,
        scopeId: scopeId,
        limit: 25,
        sessionToken: widget.sessionToken,
        subjectId: null,
        challengeId: null,
      )),
    );

    return Column(
      children: [
        // Scope Selector
        Padding(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'country',
                  label: Text(
                    widget.countryCode == null
                        ? 'Country 🌍'
                        : '${widget.countryCode} Country 🌍',
                  ),
                ),
                if (widget.schoolId != null)
                  const ButtonSegment(
                    value: 'school',
                    label: Text('School 🏫'),
                  ),
                if (widget.gradeId != null)
                  const ButtonSegment(value: 'class', label: Text('Class 📚')),
              ],
              selected: {_selectedScope},
              onSelectionChanged: (val) {
                setState(() => _selectedScope = val.first);
              },
            ),
          ),
        ),
        const Divider(height: 1),

        // Leaderboard List
        Expanded(
          child: leaderboardAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, stack) => Center(child: Text('Error: $err')),
            data: (entries) {
              if (entries.isEmpty) {
                return const Center(
                  child: Text('No participants on the leaderboard yet.'),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: entries.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  final avatar = getAvatarPreset(entry.avatarPreset);
                  final isTop3 = entry.rank <= 3;
                  final isSelf = entry.isSelf;

                  Color rankColor = Colors.grey.shade700;
                  if (entry.rank == 1) rankColor = Colors.amber.shade700;
                  if (entry.rank == 2) rankColor = Colors.blueGrey;
                  if (entry.rank == 3) rankColor = Colors.brown;

                  return Card(
                    elevation: isTop3 || isSelf ? 2 : 1,
                    color: isSelf ? Colors.blue.shade50 : null,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: isSelf
                          ? BorderSide(color: Colors.blue.shade300)
                          : isTop3
                          ? BorderSide(color: rankColor.withValues(alpha: 0.5))
                          : BorderSide.none,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            alignment: Alignment.center,
                            child: Text(
                              '#${entry.rank}',
                              style: TextStyle(
                                fontSize: isTop3 ? 18 : 15,
                                fontWeight: FontWeight.bold,
                                color: rankColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: avatar.primaryColor,
                            child: Icon(
                              avatar.icon,
                              size: 20,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isSelf
                                      ? '${entry.displayName} (You)'
                                      : entry.displayName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                // Phase 4: server never sends school names;
                                // grade name shown only when present.
                                if (entry.gradeName != null)
                                  Text(
                                    entry.gradeName!,
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    color: Colors.amber,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    isChallengeScope
                                        ? '${entry.verifiedScore} pts'
                                        : '${entry.points} pts',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                              if (entry.badgesCount > 0)
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.military_tech,
                                      color: Colors.indigo,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      '${entry.badgesCount} badges',
                                      style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
