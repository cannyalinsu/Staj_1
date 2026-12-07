import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/auth_service.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';
import '../../../core/widgets/parts.dart';
import '../../settings/views/privacy_screen.dart';

/// E-posta ile giriş ya da hesap açma. Başarılıysa bulut kipine geçer.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _invite = TextEditingController();
  bool _register = false;
  bool _consent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _invite]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_register && _name.text.trim().isEmpty) {
      setState(() => _error = 'Adını yaz.');
      return;
    }
    if (_register && !_consent) {
      setState(() => _error = 'Aydınlatma metnini oku ve onayla.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = context.read<AuthService?>()!;
    final err = _register
        ? await auth.register(_name.text, _email.text, _password.text, invite: _invite.text)
        : await auth.signIn(_email.text, _password.text);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    await context.read<Ledger>().useCloud();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<void> _reset() async {
    final auth = context.read<AuthService?>()!;
    final messenger = ScaffoldMessenger.of(context);
    final err = await auth.resetPassword(_email.text);
    if (!mounted) return;
    if (err != null || !auth.resetWithCode) {
      messenger.showSnackBar(SnackBar(content: Text(err ?? 'Şifre yenileme bağlantısı e-postana gönderildi.')));
      return;
    }
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ResetSheet(auth: auth, email: _email.text.trim()),
    );
    if (done == true && mounted) {
      _password.clear();
      messenger.showSnackBar(const SnackBar(content: Text('Şifren değişti. Yeni şifrenle giriş yap.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final auth = context.read<AuthService?>()!;
    return Scaffold(
      body: Column(
        children: [
          TopBar(
            title: _register ? 'Hesap aç' : 'Giriş yap',
            subtitle: 'Mükellef ve müşavir aynı firmayı kendi telefonlarından görür.',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: AutofillGroup(
                    child: Column(
                      children: [
                        if (_register) LabeledField(label: 'AD SOYAD', controller: _name, hint: 'Örn. Ayşe Yılmaz'),
                        LabeledField(
                          label: 'E-POSTA',
                          controller: _email,
                          hint: 'ornek@firma.com',
                          keyboardType: TextInputType.emailAddress,
                        ),
                        _PasswordField(controller: _password, hint: auth.passwordHint),
                        if (_register && auth.needsInvite)
                          LabeledField(
                            label: 'DAVET KODU',
                            controller: _invite,
                            hint: 'Müşavirinin verdiği kod',
                            formatters: [UpperCaseText()],
                          ),
                      ],
                    ),
                  ),
                ),
                if (_register)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 20, 0),
                    child: Row(
                      children: [
                        Checkbox(value: _consent, onChanged: (v) => setState(() => _consent = v ?? false)),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _consent = !_consent),
                            child: Text('Aydınlatma metnini okudum.', style: AppText.body.copyWith(color: p.ink2)),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PrivacyScreen())),
                          style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size(48, 48)),
                          child: Text('Metni aç', style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
                    child: Text(_error!, style: AppText.body.copyWith(color: p.err, fontWeight: FontWeight.w600)),
                  ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: () => setState(() {
                        _register = !_register;
                        _error = null;
                      }),
                      style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size(48, 48)),
                      child: Text(
                        _register ? 'Hesabım var, giriş yap' : 'Hesabım yok, aç',
                        style: AppText.body.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (!_register && auth.canResetPassword)
                      TextButton(
                        onPressed: _reset,
                        style: TextButton.styleFrom(foregroundColor: p.ink2, minimumSize: const Size(48, 48)),
                        child: Text('Şifremi unuttum', style: AppText.body),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(36, 12, 36, 0),
                  child: Text(
                    auth.dataNotice,
                    textAlign: TextAlign.center,
                    style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
          BottomBar(label: _busy ? 'Bekle…' : (_register ? 'Hesap aç' : 'Giriş yap'), onPressed: _busy ? null : _submit),
        ],
      ),
    );
  }
}

/// E-postadaki kod ve yeni şifre (Mizan sunucusu).
class _ResetSheet extends StatefulWidget {
  const _ResetSheet({required this.auth, required this.email});
  final AuthService auth;
  final String email;

  @override
  State<_ResetSheet> createState() => _ResetSheetState();
}

class _ResetSheetState extends State<_ResetSheet> {
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await widget.auth.confirmReset(widget.email, _code.text, _password.text);
    if (!mounted) return;
    if (err == null) return Navigator.pop(context, true);
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Text('Yeni şifre', style: AppText.title.copyWith(color: p.ink)),
          const SizedBox(height: 6),
          Text(
            'Hesabın varsa ${widget.email} adresine 6 haneli kod gönderildi. Kod birkaç dakika geçerli.',
            style: AppText.body.copyWith(color: p.ink2),
          ),
          LabeledField(
            label: 'KOD',
            controller: _code,
            hint: '6 haneli kod',
            keyboardType: TextInputType.number,
          ),
          _PasswordField(controller: _password, hint: widget.auth.passwordHint, label: 'YENİ ŞİFRE', newPassword: true),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: AppText.body.copyWith(color: p.err, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: p.accent),
            child: Text(_busy ? 'Bekle…' : 'Şifreyi değiştir'),
          ),
        ],
      ),
    );
  }
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({required this.controller, required this.hint, this.label = 'ŞİFRE', this.newPassword = false});
  final TextEditingController controller;
  final String hint;
  final String label;
  final bool newPassword;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    const none = InputBorder.none;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.label, style: AppText.label.copyWith(color: p.muted)),
          TextField(
            controller: widget.controller,
            obscureText: !_show,
            autofillHints: [widget.newPassword ? AutofillHints.newPassword : AutofillHints.password],
            style: AppText.row.copyWith(color: p.ink, fontSize: 17),
            decoration: InputDecoration(
              isDense: true,
              hintText: widget.hint,
              hintStyle: AppText.row.copyWith(color: p.badge, fontSize: 17),
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              border: none,
              enabledBorder: none,
              focusedBorder: none,
              suffixIcon: IconButton(
                tooltip: _show ? 'Gizle' : 'Göster',
                onPressed: () => setState(() => _show = !_show),
                icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: p.muted),
              ),
            ),
          ),
          Container(height: 1, color: p.line),
        ],
      ),
    );
  }
}
