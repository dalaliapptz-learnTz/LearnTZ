enum AppEnvironmentName { development, staging, production }

class AppEnvironment {
  const AppEnvironment._({
    required this.name,
    required this.supabaseUrl,
    required this.supabasePublishableKey,
    required this.authRedirectUrl,
  });

  static const String defaultProductionSupabaseUrl =
      'https://jmllsuohmllklzhmhiva.supabase.co';
  static const String defaultProductionPublishableKey =
      'sb_publishable_bicPB5xPkjcNeKpuG4fVjg_GnpVQtXp';
  static const String defaultProductionRedirectUrl =
      'https://jmllsuohmllklzhmhiva.supabase.co/auth/v1/callback';

  factory AppEnvironment.fromCompileTime() {
    const hasExplicitEnv = bool.hasEnvironment('APP_ENV');
    const rawName = String.fromEnvironment(
      'APP_ENV',
      defaultValue: 'production',
    );
    const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
    const supabasePublishableKey = String.fromEnvironment(
      'SUPABASE_PUBLISHABLE_KEY',
    );
    const authRedirectUrl = String.fromEnvironment(
      'SUPABASE_AUTH_REDIRECT_URL',
    );

    final useDefaultProduction =
        !hasExplicitEnv &&
        rawName == 'production' &&
        supabaseUrl.isEmpty &&
        supabasePublishableKey.isEmpty;

    final effectiveUrl = supabaseUrl.isNotEmpty
        ? supabaseUrl
        : (useDefaultProduction ? defaultProductionSupabaseUrl : null);
    final effectiveKey = supabasePublishableKey.isNotEmpty
        ? supabasePublishableKey
        : (useDefaultProduction ? defaultProductionPublishableKey : null);
    final effectiveRedirect = authRedirectUrl.isNotEmpty
        ? authRedirectUrl
        : (useDefaultProduction
              ? defaultProductionRedirectUrl
              : (rawName == 'development'
                    ? 'http://localhost:3000/auth/callback'
                    : null));

    return AppEnvironment.fromValues(
      environment: rawName,
      supabaseUrl: effectiveUrl,
      supabasePublishableKey: effectiveKey,
      authRedirectUrl: effectiveRedirect,
    );
  }

  factory AppEnvironment.fromValues({
    required String environment,
    String? supabaseUrl,
    String? supabasePublishableKey,
    String? authRedirectUrl,
  }) {
    final name = switch (environment) {
      'development' => AppEnvironmentName.development,
      'staging' => AppEnvironmentName.staging,
      'production' => AppEnvironmentName.production,
      _ => throw FormatException('Unsupported APP_ENV value: $environment'),
    };
    final normalizedUrl = supabaseUrl?.trim();
    final normalizedKey = supabasePublishableKey?.trim();
    final hasUrl = normalizedUrl?.isNotEmpty ?? false;
    final hasKey = normalizedKey?.isNotEmpty ?? false;

    if (hasUrl != hasKey) {
      throw const FormatException(
        'SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY must be configured together '
        '(pass --dart-define-from-file=config/development.json or both --dart-define flags).',
      );
    }
    if (name == AppEnvironmentName.production && (!hasUrl || !hasKey)) {
      throw const FormatException(
        'Production builds require both SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY '
        '(pass --dart-define-from-file=config/production.json).',
      );
    }

    if (hasUrl) {
      final uri = Uri.tryParse(normalizedUrl!);
      if (name == AppEnvironmentName.development &&
          uri?.host == 'jmllsuohmllklzhmhiva.supabase.co') {
        throw const FormatException(
          'Development environment cannot target the production Supabase project. '
          'Use config/development.json (local Supabase) or APP_ENV=staging.',
        );
      }
      final isLocalDevelopmentEndpoint =
          uri != null &&
          name == AppEnvironmentName.development &&
          uri.scheme == 'http' &&
          const [
            'localhost',
            '127.0.0.1',
            '::1',
            '10.0.2.2',
          ].contains(uri.host);
      if (uri == null ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          (uri.scheme != 'https' && !isLocalDevelopmentEndpoint)) {
        throw const FormatException('SUPABASE_URL is not a valid endpoint.');
      }
    }

    final normalizedRedirectUrl = authRedirectUrl?.trim();
    if (normalizedRedirectUrl != null && normalizedRedirectUrl.isNotEmpty) {
      final redirectUri = Uri.tryParse(normalizedRedirectUrl);
      if (redirectUri == null ||
          redirectUri.scheme.isEmpty ||
          redirectUri.host.isEmpty ||
          redirectUri.userInfo.isNotEmpty ||
          !const ['https', 'http', 'learntz'].contains(redirectUri.scheme) ||
          (redirectUri.scheme == 'http' &&
              (name != AppEnvironmentName.development ||
                  !const [
                    'localhost',
                    '127.0.0.1',
                    '::1',
                  ].contains(redirectUri.host)))) {
        throw const FormatException(
          'SUPABASE_AUTH_REDIRECT_URL is not a valid callback URL.',
        );
      }
    }

    return AppEnvironment._(
      name: name,
      supabaseUrl: hasUrl ? normalizedUrl : null,
      supabasePublishableKey: hasKey ? normalizedKey : null,
      authRedirectUrl: normalizedRedirectUrl?.isNotEmpty == true
          ? normalizedRedirectUrl
          : null,
    );
  }

  final AppEnvironmentName name;
  final String? supabaseUrl;
  final String? supabasePublishableKey;
  final String? authRedirectUrl;

  /// Demo mode: set at build time with
  /// `--dart-define=LEARNTZ_DEMO=true`. Gates demo banner/chips client-side;
  /// server treats demo rows as ordinary rows flagged `is_demo`.
  static const bool isDemoMode = bool.fromEnvironment(
    'LEARNTZ_DEMO',
    defaultValue: false,
  );

  /// Whether demo-flagged rows may be included in feeds/lists. Production
  /// builds (no `LEARNTZ_DEMO`) always exclude demo data; demo builds opt in
  /// explicitly. Never hardcode `true` at call sites.
  static const bool includeDemoInFeed = isDemoMode;

  bool get hasSupabaseConfiguration =>
      supabaseUrl != null && supabasePublishableKey != null;
}
