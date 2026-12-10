import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/country_configuration.dart';
import '../../../core/state/app_providers.dart';
import '../../learners/learner_providers.dart';
import '../../learners/providers/learner_auth_providers.dart';
import '../social_models.dart';
import '../social_providers.dart';

/// Phase 1.1 Task C — parent-only, consent-based phone contact matching.
///
/// Safety contract (enforced client- and server-side):
/// * Available only under a real parent auth session. Learner-session
///   (child device) users never see this screen's actions, and the RPCs
///   themselves reject learner sessions server-side.
/// * Numbers are typed in manually — the app never reads the address book
///   and requests no contacts permission.
/// * Numbers are normalized (digits only) and SHA-256 hashed on-device.
///   Only 64-hex digests are transmitted; raw numbers never leave the phone.
/// * Suggestions carry no phone numbers or contact details, and any
///   connection still requires approval.
class ContactMatchingScreen extends ConsumerStatefulWidget {
  const ContactMatchingScreen({super.key});

  @override
  ConsumerState<ContactMatchingScreen> createState() =>
      _ContactMatchingScreenState();
}

class _ContactMatchingScreenState
    extends ConsumerState<ContactMatchingScreen> {
  final _controller = TextEditingController();
  final List<String> _entries = [];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _countryCode {
    final learner = ref.read(activeLearnerProvider);
    return learner?.countryCode ??
        ref.read(selectedCountryProvider).countryCode;
  }

  String get _dialCode => CountryConfiguration.phoneDialCodeFor(_countryCode);

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _addEntry() {
    final raw = _controller.text.trim();
    if (raw.isEmpty) return;
    final normalized = normalizePhoneForHashing(raw, dialCode: _dialCode);
    if (normalized.length < 7) {
      setState(() => _error = 'Please enter a valid phone number.');
      return;
    }
    setState(() {
      _error = null;
      if (!_entries.contains(raw)) _entries.add(raw);
      _controller.clear();
    });
  }

  Future<void> _grant() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(socialRepositoryProvider).grantContactMatchingConsent();
      ref.invalidate(contactMatchingConsentProvider);
      ref.invalidate(contactMatchSuggestionsProvider);
      _showMessage('Contact matching is on.');
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not turn on contact matching.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sync() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final hashes = _entries
          .map((e) => hashPhoneForContactMatching(e, dialCode: _dialCode))
          .toSet()
          .toList();
      await ref.read(socialRepositoryProvider).syncContactHashes(hashes);
      ref.invalidate(contactMatchSuggestionsProvider);
      _showMessage('Checking for matches…');
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not check for matches.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  Future<void> _withdraw() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(socialRepositoryProvider).withdrawContactMatchingConsent();
      ref.invalidate(contactMatchingConsentProvider);
      ref.invalidate(contactMatchSuggestionsProvider);
      if (mounted) {
        setState(_entries.clear);
        _showMessage('Contact matching turned off and its data deleted.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not turn off contact matching.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    final session = ref.watch(activeLearnerSessionProvider).asData?.value;
    // Parent-only: learner-session (child device) users are blocked here and
    // the server RPCs reject them too. Demo/parent-managed modes fall back to
    // the signed-in parent account, which is the correct actor.
    final blocked =
        identity?.isSessionBased == true ||
        (session != null && !session.isParentManagedMode);

    return Scaffold(
      appBar: AppBar(title: const Text('Find parents you may know')),
      body: blocked
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Contact matching is managed by a parent or guardian '
                  'account.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : _buildParentBody(),
    );
  }
  Widget _buildParentBody() {
    final consentAsync = ref.watch(contactMatchingConsentProvider);
    final granted = consentAsync.asData?.value.isGranted ?? false;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Find parents you may know',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Only with your permission: numbers you type below are hashed '
          'on this device and only the hashed values are sent. We never '
          'read your address book, and matches are only suggestions — '
          'nothing is shared without approval.',
        ),
        const SizedBox(height: 16),
        consentAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, stack) =>
              const Text('Could not load contact matching settings.'),
          data: (consent) => SwitchListTile(
            title: const Text('Contact matching'),
            subtitle: Text(
              consent.isGranted
                  ? 'On. You can turn this off anytime to delete matching data.'
                  : 'Off. Turn on to allow hashed-number matching.',
            ),
            value: consent.isGranted,
            onChanged: _busy ? null : (on) => on ? _grant() : _withdraw(),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          enabled: granted && !_busy,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: 'Phone number',
            hintText: 'e.g. 0711 000 001',
            prefixText: '$_dialCode ',
            suffixIcon: IconButton(
              tooltip: 'Add number',
              icon: const Icon(Icons.add),
              onPressed: granted && !_busy ? _addEntry : null,
            ),
          ),
          onSubmitted: (_) => _addEntry(),
        ),
        const SizedBox(height: 8),
        ..._entries.map(
          (entry) => ListTile(
            dense: true,
            leading: const Icon(Icons.phone_outlined),
            title: Text(entry),
            trailing: _busy
                ? null
                : IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _entries.remove(entry)),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: granted && !_busy && _entries.isNotEmpty ? _sync : null,
          child: _busy
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Check for matches'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: Colors.red.shade700)),
        ],
        const SizedBox(height: 24),
        const Text(
          'Suggestions',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        _buildSuggestions(granted),
      ],
    );
  }

  Widget _buildSuggestions(bool granted) {
    if (!granted) {
      return const Text('Turn on contact matching to see suggestions.');
    }
    final suggestionsAsync = ref.watch(contactMatchSuggestionsProvider);
    return suggestionsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => const Text('Could not load suggestions.'),
      data: (suggestions) {
        if (suggestions.isEmpty) {
          return const Text(
            'No matches yet. When another parent who also opted in '
            'shares a number you entered, they will appear here.',
          );
        }
        return Column(
          children: suggestions
              .map(
                (s) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: const Text('Parent in your country'),
                    subtitle: Text(
                      'Matched in ${s.countryCode} • ${s.matchType}',
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}
