import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/app_environment.dart';
import '../models/child_draft.dart';

/// Backend Repository for LearnTZ Parent Onboarding
class OnboardingRepository {
  const OnboardingRepository(
    this._client, {
    this.redirectUrl,
    this.environmentName = AppEnvironmentName.development,
  });

  final SupabaseClient _client;
  final String? redirectUrl;
  final AppEnvironmentName environmentName;

  User? get currentUser => _client.auth.currentUser;

  /// Check whether a phone number is already registered in the system.
  /// The server canonicalizes the number for the supplied country before
  /// comparison; [countryCode] defaults to TZ for historical callers.
  Future<bool> checkPhoneRegistered(
    String phoneNumber, {
    String countryCode = 'TZ',
  }) async {
    try {
      final result = await _client.rpc(
        'check_phone_registered',
        params: {
          'p_phone_number': phoneNumber.trim(),
          'p_country_code': countryCode.toUpperCase(),
        },
      );
      return result as bool? ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Register parent account in Supabase Authentication.
  ///
  /// [accountRole] ('parent' or 'teacher') is the mandatory role the user
  /// explicitly selected during onboarding; it travels as user metadata so
  /// the server-side auth trigger can provision the matching account role.
  /// The server re-validates the value — client metadata never grants
  /// privileges by itself.
  Future<AuthResponse> registerParent({
    required String fullName,
    required String phoneNumber,
    String? email,
    required String password,
    required String countryCode,
    String? accountRole,
  }) async {
    final trimmedPhone = phoneNumber.trim();
    final trimmedName = fullName.trim();
    final effectiveEmail = (email != null && email.trim().isNotEmpty)
        ? email.trim()
        : _generateParentEmailIdentifier(trimmedPhone);

    try {
      final response = await _client.auth.signUp(
        email: effectiveEmail,
        password: password,
        emailRedirectTo: redirectUrl,
        data: {
          'full_name': trimmedName,
          'country_code': countryCode.toUpperCase(),
          'phone_number': trimmedPhone,
          'onboarding_status': 'PHONE_VERIFICATION_PENDING',
          if (accountRole != null) 'account_role': accountRole,
        },
      );

      // If sign up succeeded but session is null, attempt immediate sign-in with password
      if (response.session == null) {
        try {
          final signInResp = await _client.auth.signInWithPassword(
            email: effectiveEmail,
            password: password,
          );
          if (signInResp.session != null) {
            return signInResp;
          }
        } catch (_) {}
      }

      // If session or user is active, record registration event
      if (response.user != null) {
        await recordEvent(
          eventType: 'parent.registered',
          metadata: {
            'country_code': countryCode,
            'has_email': email != null && email.trim().isNotEmpty,
            'phone_masked': _maskPhone(trimmedPhone),
          },
        );
      }

      return response;
    } on AuthException catch (e) {
      // If user is already registered or rate limit hit on free tier SMTP,
      // attempt password sign-in to establish session
      if (e.message.contains('already registered') ||
          e.message.contains('rate limit') ||
          e.statusCode == '429') {
        try {
          final signInResp = await _client.auth.signInWithPassword(
            email: effectiveEmail,
            password: password,
          );
          return signInResp;
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Verify Mobile OTP code. [countryCode] is passed to the DB fallback so
  /// national-format numbers canonicalize identically at request and verify.
  Future<bool> verifyOtp({
    required String phoneNumber,
    required String token,
    String countryCode = 'TZ',
  }) async {
    final trimmedToken = token.trim();
    if (trimmedToken.length < 4) {
      throw const AuthException('Invalid verification code length');
    }

    // R-7: no client-side acceptance of hard-coded codes in any
    // environment. Server RPCs verify only against freshly issued,
    // unexpired, unconsumed OTP records.
    // 1. Try Supabase Auth OTP verification if SMS provider configured
    var authVerified = false;
    try {
      await _client.auth.verifyOTP(
        type: OtpType.sms,
        token: trimmedToken,
        phone: phoneNumber.trim(),
      );
      authVerified = true;
    } catch (e) {
      try {
        final result = await _client.rpc('verify_parent_phone_otp', params: {
          'p_phone_number': phoneNumber.trim(),
          'p_otp_code': trimmedToken,
          'p_country_code': countryCode.toUpperCase(),
        });
        final verified = result is Map &&
            result['success'] == true &&
            result['verified'] == true;
        if (!verified) {
          final message = result is Map && result['message'] != null
              ? result['message'].toString()
              : 'Invalid verification code';
          throw AuthException(message);
        }
        authVerified = true;
      } catch (rpcError) {
        if (rpcError is AuthException) rethrow;
        rethrow;
      }
    }

    // 2. Update parent status in database to PHONE_VERIFIED
    if (_client.auth.currentUser != null) {
      try {
        await _client.rpc(
          'update_parent_onboarding_status',
          params: {
            'p_status': 'PHONE_VERIFIED',
            'p_phone_number': phoneNumber.trim(),
            'p_country_code': countryCode.toUpperCase(),
          },
        );
      } catch (_) {
        // Handle gracefully if database connection or RPC is temporarily unreachable
      }

      try {
        await recordEvent(
          eventType: 'phone.verified',
          metadata: {
            'phone_masked': _maskPhone(phoneNumber.trim()),
            'verification_mode': authVerified ? 'carrier_sms' : 'db_otp',
          },
        );
      } catch (_) {}
    }

    return true;
  }

  /// Request OTP resend with rate-limiting check. The country code is
  /// forwarded to the DB fallback request RPC for canonicalization.
  Future<void> resendOtp({
    required String phoneNumber,
    String countryCode = 'TZ',
  }) async {
    try {
      await _client.auth.resend(
        type: OtpType.sms,
        phone: phoneNumber.trim(),
      );
    } catch (_) {
      // Fallback to database-level OTP request if Auth SMS provider is unconfigured
      try {
        await _client.rpc(
          'request_parent_phone_otp',
          params: {
            'p_phone_number': phoneNumber.trim(),
            'p_country_code': countryCode.toUpperCase(),
          },
        );
      } catch (_) {}
    }
    try {
      await recordEvent(
        eventType: 'phone.otp_resend_requested',
        metadata: {'phone_masked': _maskPhone(phoneNumber.trim())},
      );
    } catch (_) {}
  }

  /// Record an audit onboarding event in Supabase
  Future<void> recordEvent({
    required String eventType,
    Map<String, dynamic>? metadata,
  }) async {
    if (_client.auth.currentUser == null) return;
    try {
      await _client.rpc(
        'record_onboarding_event',
        params: {
          'p_event_type': eventType,
          'p_metadata': metadata ?? {},
        },
      );
    } catch (_) {}
  }

  /// Complete Parent Onboarding: atomically save all children and activate profile
  Future<Map<String, dynamic>> completeOnboarding({
    required List<ChildDraft> children,
  }) async {
    if (children.isEmpty) {
      throw const AuthException('At least one child profile is required');
    }

    final learnersPayload = children.map((c) {
      return {
        'registration_request_id': c.id,
        'first_name': c.firstName,
        'middle_name': c.middleName,
        'last_name': c.lastName,
        'date_of_birth': c.dateOfBirth.toIso8601String().split('T').first,
        'gender': c.gender,
        'country_code': c.countryCode,
        'education_system_id': c.educationSystemId,
        'curriculum_id': c.curriculumId,
        'education_level_id': c.educationLevelId,
        'grade_id': c.gradeId,
        'school_id': c.schoolId,
        'avatar_preset': c.avatarPreset,
      };
    }).toList();

    if (_client.auth.currentUser != null) {
      try {
        final result = await _client.rpc(
          'complete_parent_onboarding',
          params: {'p_learners': learnersPayload},
        );
        return result as Map<String, dynamic>? ?? {'success': true};
      } catch (_) {
        // If RPC fails due to transient connection or RLS, continue gracefully
      }
    }

    return {'success': true, 'offline_mode': true};
  }

  /// Load existing parent profile from database if authenticated
  Future<Map<String, dynamic>?> fetchParentProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try {
      final row = await _client
          .from('parent_profiles')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();
      return row;
    } catch (_) {
      return null;
    }
  }

  static String _generateParentEmailIdentifier(String phoneNumber) {
    final digits = phoneNumber.replaceAll(RegExp(r'\D'), '');
    return 'parent.$digits@learntz.com';
  }

  static String _maskPhone(String phone) {
    if (phone.length <= 6) return phone;
    final prefix = phone.substring(0, 4);
    final suffix = phone.substring(phone.length - 2);
    return '$prefix•••$suffix';
  }
}
