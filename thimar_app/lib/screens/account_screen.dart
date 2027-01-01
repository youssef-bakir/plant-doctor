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
  bool _registerMode = false;
  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  bool _busy = false;
  bool _loadingConsults = false;
  String? _error;
  List<dynamic> _consults = [];

  @override
  void initState() {
    super.initState();
    if (ThimarApi.instance.currentUser != null) _loadConsults();
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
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

  Future<void> _submitAuth() async {
    final u = _userCtrl.text.trim();
    final p = _passCtrl.text;
    final nm = _nameCtrl.text.trim();
    if (u.isEmpty || p.isEmpty || (_registerMode && nm.isEmpty)) {
      setState(() => _error = 'من فضلك أكمل البيانات المطلوبة');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = _registerMode
          ? await ThimarApi.instance.register(
              username: u,
              password: p,
              fullName: nm,
              phone: _phoneCtrl.text.trim(),
            )
          : await ThimarApi.instance.login(u, p);
      if (!mounted) return;
      if (res['ok'] == true) {
        _passCtrl.clear();
        setState(() => _busy = false);
        await _loadConsults();
      } else {
        setState(() {
          _busy = false;
          _error = _registerMode ? 'تعذر إنشاء الحساب — جرّب اسم مستخدم آخر' : 'بيانات الدخول غير صحيحة';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'تعذر الاتصال بالسيرفر، تأكد من الإنترنت';
        });
      }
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(deleted ? 'تم حذف الاستشارة بنجاح' : 'تعذر حذف الاستشارة')),
    );
    if (deleted) _loadConsults();
  }

  Future<void> _openConsultChat(int cid) async {
    final msgCtrl = TextEditingController();
    List<dynamic> msgs = await ThimarApi.instance.getConsultMessages(cid);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SizedBox(
            height: 400,
            child: Column(
              children: [
                Text('محادثة الاستشارة #$cid', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                const Divider(),
                Expanded(
                  child: msgs.isEmpty
                      ? const Center(child: Text('لا توجد رسائل بعد — ابدأ المحادثة مع المهندس.'))
                      : ListView.builder(
                          itemCount: msgs.length,
                          itemBuilder: (_, i) {
                            final m = msgs[i] as Map<String, dynamic>;
                            final mine = m['sender_id'] == ThimarApi.instance.currentUser?['id'];
                            return Align(
                              alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: mine ? ThimarTheme.emerald : ThimarTheme.emeraldSoft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  (m['body'] ?? '').toString(),
                                  style: TextStyle(color: mine ? Colors.white : ThimarTheme.inkLight),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: msgCtrl,
                        decoration: const InputDecoration(hintText: 'اكتب رسالتك للمهندس...'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      icon: const Icon(Icons.send_rounded),
                      style: IconButton.styleFrom(backgroundColor: ThimarTheme.emerald, foregroundColor: Colors.white),
                      onPressed: () async {
                        final txt = msgCtrl.text.trim();
                        if (txt.isEmpty) return;
                        msgCtrl.clear();
                        final ok = await ThimarApi.instance.sendConsultMessage(cid, txt);
                        if (ok) {
                          final fresh = await ThimarApi.instance.getConsultMessages(cid);
                          setSheet(() => msgs = fresh);
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openContact() async {
    final nameC = TextEditingController();
    final emailC = TextEditingController();
    final subjC = TextEditingController();
    final msgC = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('تواصل مع إدارة ثمار', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(controller: nameC, decoration: const InputDecoration(labelText: 'الاسم')),
              const SizedBox(height: 10),
              TextField(controller: emailC, decoration: const InputDecoration(labelText: 'البريد الإلكتروني')),
              const SizedBox(height: 10),
              TextField(controller: subjC, decoration: const InputDecoration(labelText: 'الموضوع')),
              const SizedBox(height: 10),
              TextField(controller: msgC, maxLines: 3, decoration: const InputDecoration(labelText: 'الرسالة')),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () async {
                  if (nameC.text.trim().isEmpty || msgC.text.trim().isEmpty) return;
                  final ok = await ThimarApi.instance.postContact(
                    name: nameC.text.trim(),
                    email: emailC.text.trim(),
                    subject: subjC.text.trim(),
                    message: msgC.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(ok ? 'تم إرسال رسالتك بنجاح!' : 'تعذر إرسال الرسالة حالياً.')),
                    );
                  }
                },
                child: const Text('إرسال الرسالة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusLabel(String s) {
    if (s == 'open') return 'بانتظار مهندس';
    if (s == 'claimed') return 'قيد المراجعة';
    if (s == 'closed') return 'مكتملة';
    return s;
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
            if (user == null) _buildAuthCard() else _buildUserCard(user),
            const SizedBox(height: 14),
            if (user != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('استشاراتي', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  TextButton.icon(onPressed: _loadConsults, icon: const Icon(Icons.refresh, size: 18), label: const Text('تحديث')),
                ],
              ),
              const SizedBox(height: 6),
              if (_loadingConsults)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else if (_consults.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Text('لا توجد استشارات مسجلة حتى الآن. أرسل حالة من تبويب «تشخيص».'),
                  ),
                )
              else
                ..._consults.map((c) => _buildConsultCard(c as Map<String, dynamic>)),
            ],
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(widget.isDark ? Icons.dark_mode : Icons.light_mode, color: ThimarTheme.emerald),
                    title: const Text('الوضع الداكن', style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('مريح للعين في الإضاءة الضعيفة'),
                    value: widget.isDark,
                    onChanged: (_) => widget.onToggleTheme(),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.mail_outline_rounded, color: ThimarTheme.emerald),
                    title: const Text('تواصل معنا / اقترح ميزة', style: TextStyle(fontWeight: FontWeight.w700)),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: _openContact,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Center(
              child: Column(
                children: [
                  SvgPicture.asset('assets/logo.svg', width: 42, height: 42),
                  const SizedBox(height: 8),
                  const Text(
                    'منصة ثمار الزراعية • الإصدار 2.0.0',
                    style: TextStyle(fontSize: 12.5, color: ThimarTheme.mutedLight, fontWeight: FontWeight.w600),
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

  Widget _buildAuthCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('تسجيل الدخول')),
                ButtonSegment(value: true, label: Text('حساب جديد')),
              ],
              selected: {_registerMode},
              onSelectionChanged: (s) => setState(() {
                _registerMode = s.first;
                _error = null;
              }),
            ),
            const SizedBox(height: 14),
            if (_registerMode) ...[
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'الاسم الكامل', prefixIcon: Icon(Icons.badge_outlined)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم الموبايل (اختياري)', prefixIcon: Icon(Icons.phone_outlined)),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _userCtrl,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixIcon: Icon(Icons.person_outline)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'كلمة المرور', prefixIcon: Icon(Icons.lock_outline)),
              onSubmitted: (_) => _submitAuth(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: ThimarTheme.danger, fontWeight: FontWeight.w700)),
            ],
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _busy ? null : _submitAuth,
              child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(_registerMode ? 'إنشاء حساب مجاني' : 'دخول'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserCard(Map<String, dynamic> user) {
    final name = (user['full_name'] ?? user['username'] ?? 'مستخدم').toString();
    final role = user['role'] == 'engineer' ? 'مهندس زراعي' : user['role'] == 'admin' ? 'مدير المنصة' : 'مزارع';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 26,
              backgroundColor: ThimarTheme.emeraldSoft,
              child: Icon(Icons.person, color: ThimarTheme.emerald, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                  Text(role, style: const TextStyle(color: ThimarTheme.emeraldBright, fontWeight: FontWeight.w700)),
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
    final canDelete = status == 'open' && c['engineer_id'] == null;
    final note = (c['farmer_note'] ?? '').toString();
    final verdict = (c['verdict_label'] ?? '').toString();
    final verdictNote = (c['verdict_note'] ?? '').toString();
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
                  decoration: BoxDecoration(color: ThimarTheme.emeraldSoft, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    'رد المهندس: ${verdict.isNotEmpty ? ThimarApi.instance.displayLabel(verdict) : ''}${verdictNote.isNotEmpty ? '\n$verdictNote' : ''}',
                    style: const TextStyle(color: ThimarTheme.inkLight, fontSize: 13),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () => _openConsultChat(id),
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                    label: const Text('محادثة المهندس'),
                  ),
                  if (canDelete)
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: ThimarTheme.danger),
                      onPressed: () => _deleteConsult(id),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('حذف'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
