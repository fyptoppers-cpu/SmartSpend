import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/session.dart';
import '../core/validators.dart';
import '../theme/app_theme.dart';
import 'server_dialog.dart';

/// Login (FR-02, FR-14) and Register (FR-01). One file, two screens.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.register});

  final bool register;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;
  Map<String, String?> _fieldErrors = {};

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _fieldErrors = {};
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final session = context.read<Session>();
    try {
      if (widget.register) {
        await session.register(_name.text.trim(), _email.text.trim(), _password.text);
      } else {
        await session.login(_email.text.trim(), _password.text);
      }
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _fieldErrors = {
          'full_name': e.field('full_name'),
          'email': e.field('email'),
          'password': e.field('password'),
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = context.watch<Session>().notice;
    final title = widget.register ? 'Create account' : 'Welcome back';
    return Scaffold(
      appBar: AppBar(backgroundColor: AppColors.bg, actions: const [ServerSettingsButton()]),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            children: [
              Text(title, style: AppTheme.heading(30)),
              const SizedBox(height: 6),
              Text(widget.register ? 'Start tracking and checking your spending.' : 'Log in to your wallet.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 15)),
              const SizedBox(height: 24),
              if (!widget.register && notice != null) _Banner(notice),
              if (_error != null) _Banner(_error!),
              if (widget.register) ...[
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 100,
                  decoration: InputDecoration(
                      labelText: 'Full name', errorText: _fieldErrors['full_name'], counterText: ''),
                  validator: validateName,
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(labelText: 'Email', errorText: _fieldErrors['email']),
                validator: validateEmail,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Password',
                  helperText: widget.register ? '8+ characters with a letter and a digit' : null,
                  errorText: _fieldErrors['password'],
                  suffixIcon: IconButton(
                    tooltip: _hide ? 'Show password' : 'Hide password',
                    icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: widget.register ? validateNewPassword : (v) => validateRequired(v, 'password'),
                onFieldSubmitted: (_) => _busy ? null : _submit(),
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                      : Text(widget.register ? 'Create account' : 'Log in'),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).pushReplacement(MaterialPageRoute(
                        builder: (_) => AuthScreen(register: !widget.register))),
                child: Text(widget.register ? 'I already have an account · Log in' : 'New here? Create an account'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.red, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(color: Color(0xFF991B1B)))),
        ],
      ),
    );
  }
}
