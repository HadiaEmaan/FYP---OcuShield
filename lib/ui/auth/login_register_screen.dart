import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization.dart';
import '../../providers/app_providers.dart';
import '../../providers/session_sync.dart';
import '../../services/firebase_bootstrap.dart';
import '../../services/location_service.dart';

class LoginRegisterScreen extends ConsumerStatefulWidget {
  const LoginRegisterScreen({super.key});

  @override
  ConsumerState<LoginRegisterScreen> createState() =>
      _LoginRegisterScreenState();
}

class _LoginRegisterScreenState extends ConsumerState<LoginRegisterScreen>
    with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 2, vsync: this);
  final email = TextEditingController();
  final password = TextEditingController();
  final confirmPassword = TextEditingController();
  final fullName = TextEditingController();
  final age = TextEditingController();
  final location = TextEditingController();
  String gender = 'Prefer not to say';
  bool loading = false;
  bool locating = false;
  bool hasCapturedGps = false;

  @override
  void dispose() {
    tabs.dispose();
    email.dispose();
    password.dispose();
    confirmPassword.dispose();
    fullName.dispose();
    age.dispose();
    location.dispose();
    super.dispose();
  }

  Future<bool> _captureLocation({bool showErrors = false}) async {
    if (mounted) setState(() => locating = true);
    try {
      final detected = await LocationService.detectCurrentLocation(
        requestPermission: true,
        language: ref.read(languageProvider),
      );
      await SessionSync.saveLocation(
        ref,
        latitude: detected.latitude,
        longitude: detected.longitude,
        label: detected.label,
      );
      if (mounted) {
        location.text = detected.label;
        hasCapturedGps = true;
      }
      return true;
    } on LocationException catch (error) {
      if (showErrors && mounted) {
        final language = ref.read(languageProvider);
        final key = switch (error.issue) {
          LocationIssue.gpsDisabled => 'gps_disabled',
          LocationIssue.permissionRequired ||
          LocationIssue.permissionDeniedForever =>
            'location_permission_required',
        };
        _message(AppStrings.tr(language, key));
      }
      return false;
    } catch (_) {
      if (showErrors && mounted) {
        _message(
          AppStrings.tr(ref.read(languageProvider), 'location_search_failed'),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  int? _parseAge(String raw) {
    const map = {
      '۰': '0',
      '۱': '1',
      '۲': '2',
      '۳': '3',
      '۴': '4',
      '۵': '5',
      '۶': '6',
      '۷': '7',
      '۸': '8',
      '۹': '9',
      '٠': '0',
      '١': '1',
      '٢': '2',
      '٣': '3',
      '٤': '4',
      '٥': '5',
      '٦': '6',
      '٧': '7',
      '٨': '8',
      '٩': '9',
    };
    final normalized = raw
        .trim()
        .split('')
        .map((ch) => map[ch] ?? ch)
        .join()
        .replaceAll(RegExp(r'[^0-9]'), '');
    if (normalized.isEmpty) return null;
    return int.tryParse(normalized);
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final language = ref.read(languageProvider);
    final normalizedEmail = email.text.trim();
    if (!normalizedEmail.contains('@') || password.text.length < 6) {
      _message(AppStrings.tr(language, 'invalid_login'));
      return;
    }
    final isSignup = tabs.index == 1;
    int? parsedAge;
    if (isSignup) {
      if (fullName.text.trim().isEmpty || age.text.trim().isEmpty) {
        _message(AppStrings.tr(language, 'complete_registration'));
        return;
      }
      parsedAge = _parseAge(age.text);
      if (parsedAge == null || parsedAge < 1 || parsedAge > 120) {
        _message(AppStrings.tr(language, 'invalid_age'));
        return;
      }
      if (confirmPassword.text != password.text) {
        _message(AppStrings.tr(language, 'passwords_do_not_match'));
        return;
      }
    }
    setState(() => loading = true);
    try {
      if (!FirebaseBootstrap.live) {
        await FirebaseBootstrap.initialize();
      }
      if (!FirebaseBootstrap.live) {
        throw FirebaseAuthException(
          code: 'configuration-not-found',
          message: 'Firebase is not configured.',
        );
      }
      if (isSignup) {
        final credential = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(
              email: normalizedEmail,
              password: password.text,
            );
        await credential.user?.updateDisplayName(fullName.text.trim());
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: normalizedEmail,
          password: password.text,
        );
      }
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw FirebaseAuthException(code: 'no-user');
      var capturedFresh = hasCapturedGps;
      if (!isSignup || !hasCapturedGps) {
        capturedFresh =
            await _captureLocation(showErrors: false) || capturedFresh;
      }
      if (isSignup && !capturedFresh && location.text.trim().isNotEmpty) {
        await ref
            .read(preferencesProvider)
            .setString('location_label', location.text.trim());
        ref.read(cityProvider.notifier).state = location.text.trim();
        capturedFresh = true;
      }
      final isAdmin = await SessionSync.completeAuthSession(
        ref,
        user: user,
        email: normalizedEmail,
        fullName: fullName.text.trim(),
        isSignup: isSignup,
        hasFreshLocation: capturedFresh,
        age: parsedAge,
        gender: isSignup ? gender : null,
      );
      if (mounted) context.go(isAdmin ? '/admin' : '/app');
    } on FirebaseAuthException catch (error) {
      final message = switch (error.code) {
        'configuration-not-found' => AppStrings.tr(
          ref.read(languageProvider),
          'firebase_required',
        ),
        'invalid-credential' || 'wrong-password' || 'user-not-found' =>
          AppStrings.tr(ref.read(languageProvider), 'invalid_credentials'),
        'email-already-in-use' => AppStrings.tr(
          ref.read(languageProvider),
          'email_registered',
        ),
        'weak-password' => AppStrings.tr(
          ref.read(languageProvider),
          'weak_password',
        ),
        _ => error.message ?? 'Authentication failed.',
      };
      _message(message);
    } catch (_) {
      _message(
        AppStrings.tr(ref.read(languageProvider), 'authentication_failed'),
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 12),
            Center(
              child: SizedBox(
                height: 150,
                width: 280,
                child: Image.asset(
                  'assets/images/ocushield_logo.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TabBar(
              controller: tabs,
              onTap: (_) => setState(() {}),
              tabs: [
                Tab(text: AppStrings.tr(language, 'login')),
                Tab(text: AppStrings.tr(language, 'signup')),
              ],
            ),
            const SizedBox(height: 18),
            if (tabs.index == 1) ...[
              TextField(
                controller: fullName,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: AppStrings.tr(language, 'full_name'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: AppStrings.tr(language, 'email'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: password,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: AppStrings.tr(language, 'password'),
                border: const OutlineInputBorder(),
              ),
            ),
            if (tabs.index == 1) ...[
              const SizedBox(height: 12),
              TextField(
                controller: confirmPassword,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: AppStrings.tr(language, 'confirm_password'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final ageField = TextField(
                    controller: age,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppStrings.tr(language, 'age'),
                      border: const OutlineInputBorder(),
                    ),
                  );
                  final genderField = DropdownButtonFormField<String>(
                    initialValue: gender,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: AppStrings.tr(language, 'gender'),
                      border: const OutlineInputBorder(),
                    ),
                    selectedItemBuilder: (context) =>
                        ['prefer_not_to_say', 'female', 'male', 'other']
                            .map(
                              (key) => Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  AppStrings.tr(language, key),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                    items: [
                      DropdownMenuItem(
                        value: 'Prefer not to say',
                        child: Text(
                          AppStrings.tr(language, 'prefer_not_to_say'),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'Female',
                        child: Text(AppStrings.tr(language, 'female')),
                      ),
                      DropdownMenuItem(
                        value: 'Male',
                        child: Text(AppStrings.tr(language, 'male')),
                      ),
                      DropdownMenuItem(
                        value: 'Other',
                        child: Text(AppStrings.tr(language, 'other')),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => gender = value);
                    },
                  );
                  if (constraints.maxWidth < 380) {
                    return Column(
                      children: [
                        ageField,
                        const SizedBox(height: 12),
                        genderField,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: ageField),
                      const SizedBox(width: 12),
                      Expanded(child: genderField),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: location,
                readOnly: true,
                decoration: InputDecoration(
                  labelText: AppStrings.tr(language, 'location'),
                  hintText: AppStrings.tr(language, 'tap_detect_location'),
                  border: const OutlineInputBorder(),
                  suffixIcon: locating
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          tooltip: AppStrings.tr(
                            language,
                            'use_current_location',
                          ),
                          onPressed: () => _captureLocation(showErrors: true),
                          icon: const Icon(Icons.my_location),
                        ),
                ),
                onTap: () => _captureLocation(showErrors: true),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: loading ? null : _submit,
              child: loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      tabs.index == 0
                          ? AppStrings.tr(language, 'login')
                          : AppStrings.tr(language, 'create_account'),
                    ),
            ),
            if (tabs.index == 0)
              TextButton(
                onPressed: () async {
                  if (!email.text.contains('@')) {
                    _message(AppStrings.tr(language, 'enter_email_reset'));
                    return;
                  }
                  if (!FirebaseBootstrap.live) {
                    _message(AppStrings.tr(language, 'firebase_required'));
                    return;
                  }
                  await FirebaseAuth.instance.sendPasswordResetEmail(
                    email: email.text.trim(),
                  );
                  _message(AppStrings.tr(language, 'password_reset_sent'));
                },
                child: Text(AppStrings.tr(language, 'forgot_password')),
              ),
          ],
        ),
      ),
    );
  }
}
