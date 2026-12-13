import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization.dart';
import '../../providers/app_providers.dart';
import '../../services/firebase_bootstrap.dart';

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

  Future<void> _captureLoginLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final prefs = ref.read(preferencesProvider);
      await prefs.setDouble('location_latitude', position.latitude);
      await prefs.setDouble('location_longitude', position.longitude);
      ref.read(latitudeProvider.notifier).state = position.latitude;
      ref.read(longitudeProvider.notifier).state = position.longitude;
      ref.read(cityProvider.notifier).state =
          '${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}';
    } catch (_) {
      // Login remains usable; the profile map supports manual selection.
    }
  }

  Future<void> _submit() async {
    final normalizedEmail = email.text.trim();
    if (!normalizedEmail.contains('@') || password.text.length < 6) {
      _message(AppStrings.tr(ref.read(languageProvider), 'invalid_login'));
      return;
    }
    setState(() => loading = true);
    try {
      if (!FirebaseBootstrap.live) {
        throw FirebaseAuthException(
          code: 'configuration-not-found',
          message: 'Firebase is not configured.',
        );
      }
      if (tabs.index == 1) {
        if (fullName.text.trim().isEmpty ||
            confirmPassword.text != password.text ||
            age.text.trim().isEmpty) {
          _message(
            AppStrings.tr(ref.read(languageProvider), 'complete_registration'),
          );
          return;
        }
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
      await ref.read(scanHistoryProvider.notifier).activateUser(user.uid);
      await ref
          .read(preferencesProvider)
          .setString('current_user_email', normalizedEmail);
      await ref
          .read(preferencesProvider)
          .setString(
            'current_user_name',
            fullName.text.trim().isEmpty
                ? (user.displayName ?? normalizedEmail.split('@').first)
                : fullName.text.trim(),
          );
      ref.read(currentUserIdProvider.notifier).state = user.uid;
      ref.read(isAdminProvider.notifier).state = false;
      ref.read(currentUserNameProvider.notifier).state =
          ref.read(preferencesProvider).getString('current_user_name') ??
          normalizedEmail.split('@').first;
      await _captureLoginLocation();
      if (mounted) context.go('/app');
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
                decoration: InputDecoration(
                  labelText: AppStrings.tr(language, 'location'),
                  border: const OutlineInputBorder(),
                  suffixIcon: const Icon(Icons.my_location),
                ),
                onTap: () => _captureLoginLocation(),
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
