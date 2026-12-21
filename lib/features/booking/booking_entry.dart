import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../admin/dashboard/admin_dashboard.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/widgets/primary_cta_button.dart';
import '../../core/theme/app_theme.dart';
import '../shell/user_shell.dart';

class BookingEntry extends StatelessWidget {
  const BookingEntry({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = auth.currentUser;
        return user == null
            ? const PlayerLogin()
            : _RoleHome(key: ValueKey(user.id), userId: user.id);
      },
    );
  }
}

final _role = FutureProvider.autoDispose.family<String, String>((
  ref,
  id,
) async {
  final profile = await Supabase.instance.client
      .from('profiles')
      .select('role')
      .eq('id', id)
      .single();
  return profile['role'] as String;
});

class _RoleHome extends ConsumerWidget {
  const _RoleHome({super.key, required this.userId});
  final String userId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> logout() =>
        Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
    return ref
        .watch(_role(userId))
        .when(
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (_, _) => Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Profil gagal dimuat.'),
                  TextButton(
                    onPressed: () => ref.invalidate(_role(userId)),
                    child: const Text('Coba lagi'),
                  ),
                  TextButton(onPressed: logout, child: const Text('Keluar')),
                ],
              ),
            ),
          ),
          data: (role) => role == 'admin'
              ? AdminDashboard(onLogout: logout)
              : UserShell(userId: userId, onLogout: logout),
        );
  }
}

class PlayerLogin extends StatefulWidget {
  const PlayerLogin({super.key});
  @override
  State<PlayerLogin> createState() => _LoginState();
}

class _LoginState extends State<PlayerLogin> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  bool registering = false;
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false, hidden = true;
  String? error;
  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (busy || form.currentState?.validate() != true) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      if (registering) {
        final response = await auth.signUp(
          email: email.text.trim(),
          password: password.text,
          data: {'full_name': name.text.trim()},
        );
        if (mounted && response.session == null) {
          setState(() {
            registering = false;
            password.clear();
            hidden = true;
            error = 'Periksa email untuk konfirmasi akun, lalu masuk.';
          });
        }
        return;
      }
      await auth.signInWithPassword(
        email: email.text.trim(),
        password: password.text,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        error = switch (e.code) {
          'email_not_confirmed' =>
            'Email belum dikonfirmasi. Buka tautan konfirmasi di kotak masuk atau folder Spam, lalu masuk lagi.',
          'invalid_credentials' => 'Email atau kata sandi tidak cocok.',
          'email_provider_disabled' || 'provider_disabled' =>
            'Masuk dan daftar lewat email sedang dinonaktifkan. Hubungi pengelola BinaMuda Hoops.',
          'signup_disabled' =>
            'Pendaftaran akun baru sedang ditutup. Akun yang sudah terdaftar bisa mencoba masuk.',
          'email_exists' || 'user_already_exists' =>
            'Email sudah terdaftar. Pilih Masuk untuk memakai akun yang ada.',
          'email_address_invalid' => 'Alamat email ini tidak bisa digunakan.',
          'email_address_not_authorized' =>
            'Supabase belum bisa mengirim konfirmasi ke alamat ini. Hubungi pengelola BinaMuda Hoops.',
          'over_request_rate_limit' || 'over_email_send_rate_limit' =>
            'Terlalu banyak percobaan. Tunggu beberapa menit, lalu coba lagi.',
          'weak_password' => 'Gunakan kata sandi yang lebih kuat.',
          _ =>
            registering
                ? 'Pendaftaran belum berhasil. Coba lagi.'
                : 'Belum bisa masuk. Coba lagi.',
        };
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Periksa koneksi lalu coba lagi.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          'assets/images/knights.png',
                          width: 88,
                          height: 88,
                          semanticLabel: 'Bina Muda Knights Basketball',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('BinaMuda Hoops', style: style.headlineLarge),
                    Text(
                      registering
                          ? 'Buat akun pemain'
                          : 'Masuk untuk memesan lapangan.',
                    ),
                    const SizedBox(height: 32),
                    if (registering) ...[
                      TextFormField(
                        key: const ValueKey('name'),
                        controller: name,
                        enabled: !busy,
                        autofillHints: const [AutofillHints.name],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Nama lengkap',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Isi nama lengkap.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      key: const ValueKey('email'),
                      enabled: !busy,
                      validator: (v) =>
                          RegExp(
                            r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                          ).hasMatch(v?.trim() ?? '')
                          ? null
                          : 'Masukkan email yang valid.',
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const ValueKey('password'),
                      enabled: !busy,
                      validator: (v) => v == null || v.isEmpty
                          ? 'Isi kata sandi.'
                          : registering && v.length < 6
                          ? 'Gunakan minimal 6 karakter.'
                          : null,
                      controller: password,
                      obscureText: hidden,
                      autofillHints: [
                        registering
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      onFieldSubmitted: (_) => login(),
                      decoration: InputDecoration(
                        labelText: 'Kata sandi',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: hidden ? 'Tampilkan' : 'Sembunyikan',
                          onPressed: () => setState(() => hidden = !hidden),
                          icon: Icon(
                            hidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    if (error != null)
                      Text(
                        error!,
                        style: const TextStyle(color: AppTheme.warning),
                      ),
                    const SizedBox(height: 24),
                    PrimaryCTAButton(
                      label: registering ? 'Buat akun' : 'Masuk',
                      onPressed: login,
                      isLoading: busy,
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              registering = !registering;
                              error = null;
                              hidden = true;
                              form.currentState?.reset();
                              password.clear();
                            }),
                      child: Text(
                        registering
                            ? 'Sudah punya akun? Masuk'
                            : 'Daftar akun pemain',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
