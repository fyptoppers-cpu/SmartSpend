import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/session.dart';
import '../theme/app_theme.dart';

/// Admin home (FR-14, read-only part of FR-15). Suspend/activate arrives in Step 10.1.
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  List<Map<String, dynamic>> _users = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = _query.trim();
      final list = await context.read<Session>().api.get('/admin/users', query: q.isEmpty ? null : {'q': q});
      if (!mounted) return;
      setState(() => _users = (list as List).cast<Map<String, dynamic>>());
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.dark,
        foregroundColor: Colors.white,
        title: const Text('SmartSpend Admin'),
        actions: [
          IconButton(tooltip: 'Log out', icon: const Icon(Icons.logout), onPressed: session.logout),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search name or email',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onChanged: (v) {
                  _query = v;
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 400), _load);
                },
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.red)))
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: _users.isEmpty
                              ? ListView(children: const [
                                  Padding(
                                      padding: EdgeInsets.all(48),
                                      child: Text('No users found.', textAlign: TextAlign.center)),
                                ])
                              : ListView.separated(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: _users.length,
                                  separatorBuilder: (context, index) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final u = _users[i];
                                    final active = u['is_active'] == true;
                                    return Card(
                                      elevation: 0,
                                      color: Colors.white,
                                      child: ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor: const Color(0xFFCCEDE8),
                                          child: Text((u['full_name'] as String).trim().isEmpty
                                              ? '?'
                                              : (u['full_name'] as String).trim()[0].toUpperCase()),
                                        ),
                                        title: Text(u['full_name'] as String),
                                        subtitle: Text('${u['email']} · ${u['role']}'),
                                        trailing: Chip(
                                          label: Text(active ? 'Active' : 'Suspended'),
                                          backgroundColor:
                                              active ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
