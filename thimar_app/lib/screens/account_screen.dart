import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/api.dart';
import '../theme.dart';

class AccountScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  const AccountScreen({super.key, required this.isDark, required this.onToggleTheme});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  bool _busy = false;
  bool _loadingConsults = false;
  String? _error;
  List<dynamic> _consults = [];

  @override
  void initState() {
    super.initState();
    if (ThimarApi.instance.currentUser != null) {
      _loadConsults();
    }
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadConsults() async {
    setState(() => _loadingConsults = true);
    try {
      final list = await ThimarApi.instance.getConsults();
      if (!mounted) return;
      setState(() {
        _consults = list;
        _loadingConsults = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingConsults = false);
    }
  }

  Future<void> _login() async {
    final u = _userCtrl.text.trim();
    final p = _passCtrl.text;
    if (u.isEmpty || p.isEmpty) {
      setState(() => _error = 'من فضلك اكتب اسم المستخدم وكلمة المرور');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ThimarApi.instance.login(u, p);
      if (!mounted) return;
      if (res['ok'] == true) {
        _passCtrl.clear();
        setState(() => _busy = false);
        await _loadConsults();
      } else {
        setState(() {
          _busy = false;
          _error = 'بيانات الدخول غير صحيحة، حاول مرة أخرى';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذر الاتصال بالسيرفر، تأكد من الإنترنت';
      });
    }
  }

  Future<void> _logout() async {
    setState(() => _busy = true);
    await ThimarApi.instance.logout();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _consults = [];
    });
  }

  Future<void> _deleteConsult(int id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الاستشارة'),
        content: const Text('هل تريد حذف هذه الاستشارة وصورتها نهائياً؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: ThimarTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final deleted = await ThimarApi.instance.deleteConsult(id);
    if (!mounted) return;
    if (deleted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حذف الاستشارة بنجاح')));
      _loadConsults();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر حذف الاستشارة')));
    }
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'open':
        return 'بانتظار مهندس';
      case 'claimed':
        return 'قيد المراجعة';
      case 'closed':
        return 'مكتملة';
      default:
        return s;
    }
  }

  String _roleLabel(String r) {
    switch (r) {
      case 'engineer':
        return 'مهندس زراعي';
      case 'admin':
        return 'مدير المنصة';
      default:
        return 'مزارع';
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ThimarApi.instance.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Text('حسابي واستشاراتي'),
        actions: [
          IconButton(
            tooltip: widget.isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(widget.isDark ? Icons.light_mode : Icons.dark_mode),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await ThimarApi.instance.refreshMe();
          if (ThimarApi.instance.currentUser != null) await _loadConsults();
          if (mounted) setState(() {});
        },
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            if (user == null) _buildLoginCard() else _buildUserCard(user),
            const SizedBox(height: 14),
            if (user != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('استشاراتي', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  TextButton.icon(
                    onPressed: _loadConsults,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('تحديث'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (_loadingConsults)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_consults.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Text('لا توجد استشارات مسجلة حتى الآن. يمكنك إرسال حالة من تبويب التشخيص.'),
                  ),
                )
              else
                ..._consults.map((c) => _buildConsultCard(c as Map<String, dynamic>)),
            ],
            const SizedBox(height: 18),
            Card(
              child: SwitchListTile(
                secondary: Icon(widget.isDark ? Icons.dark_mode : Icons.light_mode, color: ThimarTheme.emerald),
                title: const Text('الوضع الداكن', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('مناسب للاستخدام ليلاً أو لتقليل الإضاءة'),
                value: widget.isDark,
                onChanged: (_) => widget.onToggleTheme(),
              ),
            ),
            const SizedBox(height: 22),
            Center(
              child: Column(
                children: [
                  SvgPicture.asset('assets/logo.svg', width: 42, height: 42),
                  const SizedBox(height: 8),
                  Text(
                    'منصة ثمار الزراعية • الإصدار 1.0.0',
                    style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('تسجيل الدخول', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
              'سجل دخولك لمتابعة استشاراتك مع المهندسين الزراعيين.',
              style: TextStyle(fontSize: 13.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _userCtrl,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'اسم المستخدم',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'كلمة المرور',
                prefixIcon: Icon(Icons.lock_outline),
              ),
              onSubmitted: (_) => _login(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: ThimarTheme.danger, fontWeight: FontWeight.w700)),
            ],
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _busy ? null : _login,
              child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('دخول'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserCard(Map<String, dynamic> user) {
    final name = (user['full_name'] ?? user['username'] ?? 'مستخدم').toString();
    final role = (user['role'] ?? 'farmer').toString();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: ThimarTheme.emeraldSoft,
              child: const Icon(Icons.person, color: ThimarTheme.emerald, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(_roleLabel(role), style: const TextStyle(color: ThimarTheme.emeraldBright, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _logout,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('خروج'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConsultCard(Map<String, dynamic> c) {
    final id = (c['id'] as num?)?.toInt() ?? 0;
    final status = (c['status'] ?? '').toString();
    final engId = c['engineer_id'];
    final note = (c['farmer_note'] ?? '').toString();
    final verdict = (c['verdict_label'] ?? '').toString();
    final verdictNote = (c['verdict_note'] ?? '').toString();
    final canDelete = status == 'open' && engId == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      ThimarApi.instance.consultImageUrl(id),
                      headers: ThimarApi.instance.authHeaders,
                      width: 66,
                      height: 66,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 66,
                        height: 66,
                        color: ThimarTheme.emeraldSoft,
                        child: const Icon(Icons.eco_outlined, color: ThimarTheme.emerald),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('استشارة #$id', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: status == 'closed' ? ThimarTheme.emeraldSoft : ThimarTheme.goldSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _statusLabel(status),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: status == 'closed' ? ThimarTheme.emerald : ThimarTheme.gold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (note.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (verdict.isNotEmpty || verdictNote.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: ThimarTheme.emeraldSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'رد المهندس: ${verdict.isNotEmpty ? ThimarApi.instance.displayLabel(verdict) : ''}${verdictNote.isNotEmpty ? '\n$verdictNote' : ''}',
                    style: const TextStyle(color: ThimarTheme.inkLight, fontSize: 13),
                  ),
                ),
              ],
              if (canDelete) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: ThimarTheme.danger),
                    onPressed: () => _deleteConsult(id),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('حذف الاستشارة'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
