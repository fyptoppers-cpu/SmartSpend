import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/session.dart';

/// ⚙ button that opens the server-address dialog.
class ServerSettingsButton extends StatelessWidget {
  const ServerSettingsButton({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Server address',
      icon: Icon(Icons.settings_outlined, color: color),
      onPressed: () => showDialog<void>(context: context, builder: (_) => const ServerDialog()),
    );
  }
}

/// Lets the user point the app at the laptop running the backend, so one APK
/// works on any phone and network. The address is saved on the phone.
class ServerDialog extends StatefulWidget {
  const ServerDialog({super.key});

  @override
  State<ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<ServerDialog> {
  late final TextEditingController _ctrl;
  String? _error;
  String? _status;
  bool _ok = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: context.read<Session>().serverUrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String? _validUrl() {
    final url = normalizeServerUrl(_ctrl.text);
    setState(() => _error = url == null ? 'Enter an address like 192.168.1.5 or http://192.168.1.5:8000' : null);
    return url;
  }

  Future<void> _test() async {
    final url = _validUrl();
    if (url == null) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      // Long timeout: the cloud server may be asleep and need up to a minute to start.
      final res = await http.get(Uri.parse('$url/health')).timeout(const Duration(seconds: 75));
      final body = jsonDecode(res.body);
      final db = body is Map ? body['database'] : null;
      _ok = res.statusCode == 200 && body is Map && body['api'] == 'ok';
      _status = _ok
          ? (db == 'connected' ? 'Connected. Server and database are OK.' : 'Server reached, but database is "$db".')
          : 'That address answered, but it is not the SmartSpend server.';
    } on TimeoutException {
      _ok = false;
      _status = 'No answer. Check the address and your internet connection.';
    } catch (_) {
      _ok = false;
      _status = 'Cannot connect. Check the address and your internet connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    final url = _validUrl();
    if (url == null) return;
    await context.read<Session>().setServerUrl(url);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Server address'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
              'Default: the SmartSpend cloud server ($cloudApiBaseUrl). '
              'For local testing, enter the laptop running the backend (same Wi-Fi).',
              style: TextStyle(fontSize: 13)),
          const SizedBox(height: 12),
          TextField(
            key: const Key('server_url_field'),
            controller: _ctrl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Address',
              hintText: '192.168.1.5:8000',
              errorText: _error,
              errorMaxLines: 2,
            ),
            onSubmitted: (_) => _test(),
          ),
          if (_status != null) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(_ok ? Icons.check_circle : Icons.error_outline,
                    size: 18, color: _ok ? Colors.green : Theme.of(context).colorScheme.error),
                const SizedBox(width: 6),
                Expanded(child: Text(_status!, style: const TextStyle(fontSize: 13))),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const Key('server_use_default'),
          onPressed: _busy
              ? null
              : () => setState(() {
                    _ctrl.text = defaultApiBaseUrl;
                    _error = null;
                    _status = null;
                  }),
          child: const Text('Use default'),
        ),
        TextButton(
          onPressed: _busy ? null : _test,
          child: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Test'),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
      ],
    );
  }
}
