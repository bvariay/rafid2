import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../security.dart';
import '../session.dart';
import '../widgets.dart';

/// Login with PIN. On first run (no users) it creates the owner account.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  List<Map<String, Object?>> _users = [];
  bool _loaded = false;
  int? _selected;
  final _pin = TextEditingController();
  final _name = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _busy = false;
  int _fails = 0;
  DateTime? _lockedUntil;

  bool get _setup => _loaded && _users.isEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pin.dispose();
    _name.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await Db.users();
    if (!mounted) return;
    setState(() {
      _users = rows;
      _selected = rows.isEmpty ? null : rows.first['id'] as int;
      _loaded = true;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_setup) {
      await _createOwner();
    } else {
      await _login();
    }
  }

  Future<void> _createOwner() async {
    final name = _name.text.trim();
    final pin = _pin.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'أدخل الاسم');
      return;
    }
    if (pin.length < 4) {
      setState(() => _error = 'PIN يجب أن يكون 4 أرقام على الأقل');
      return;
    }
    if (pin != _confirm.text.trim()) {
      setState(() => _error = 'رمزا PIN غير متطابقين');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final id = await Db.addUser(name, 'owner', PinHash.create(pin));
    Session.user.value = AppUser(id, name, 'owner');
  }

  Future<void> _login() async {
    final until = _lockedUntil;
    if (until != null && DateTime.now().isBefore(until)) {
      setState(() => _error = 'محاولات كثيرة، انتظر قليلاً ثم أعد المحاولة');
      return;
    }
    final matches = _users.where((u) => u['id'] == _selected);
    if (matches.isEmpty) return;
    final u = matches.first;
    setState(() {
      _busy = true;
      _error = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final ok = PinHash.verify(_pin.text.trim(), u['pin_hash'] as String);
    if (!mounted) return;
    if (ok) {
      _fails = 0;
      Session.user.value = AppUser(u['id'] as int, u['name'] as String, u['role'] as String);
      return;
    }
    _fails++;
    if (_fails >= 5) {
      _lockedUntil = DateTime.now().add(const Duration(seconds: 30));
      _fails = 0;
    }
    setState(() {
      _busy = false;
      _pin.clear();
      _error = 'رمز PIN غير صحيح';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: !_loaded
            ? const CircularProgressIndicator()
            : SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(child: RafidMark(size: 64)),
                          const SizedBox(height: 12),
                          Center(
                            child: ValueListenableBuilder<String>(
                              valueListenable: AppState.storeName,
                              builder: (_, name, __) =>
                                  Text(name, style: Theme.of(context).textTheme.titleLarge),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Center(
                            child: Text(
                              _setup ? 'إعداد أول مرة: أنشئ حساب المالك' : 'تسجيل الدخول',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (_setup) ...[
                            TextField(
                              controller: _name,
                              autofocus: true,
                              decoration: const InputDecoration(
                                  labelText: 'الاسم', border: OutlineInputBorder()),
                            ),
                            const SizedBox(height: 12),
                          ] else
                            DropdownButtonFormField<int>(
                              value: _selected,
                              decoration: const InputDecoration(
                                  labelText: 'المستخدم', border: OutlineInputBorder()),
                              items: [
                                for (final u in _users)
                                  DropdownMenuItem<int>(
                                    value: u['id'] as int,
                                    child: Text('${u['name']}  (${Session.roleLabels[u['role']] ?? u['role']})'),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _selected = v),
                            ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _pin,
                            obscureText: true,
                            autofocus: !_setup,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'PIN', border: OutlineInputBorder()),
                            onSubmitted: (_) => _setup ? null : _submit(),
                          ),
                          if (_setup) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _confirm,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                  labelText: 'تأكيد PIN', border: OutlineInputBorder()),
                              onSubmitted: (_) => _submit(),
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 10),
                            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(_busy ? 'جارٍ التحقق...' : (_setup ? 'إنشاء ودخول' : 'دخول')),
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
