import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/api.dart';
import '../theme.dart';
import 'admin_panel.dart';
import 'engineer_panel.dart';

class AccountScreen extends StatefulWidget {
  final bool isDark;
  final bool isAr;
  final VoidCallback onToggleTheme;
  final VoidCallback onToggleLang;
  final VoidCallback onUserChanged;
  const AccountScreen({
    super.key,
    required this.isDark,
    required this.isAr,
    required this.onToggleTheme,
    required this.onToggleLang,
    required this.onUserChanged,
  });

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
        widget.onUserChanged();
        if (ThimarApi.instance.currentUser?['role'] == 'farmer') {
          await _loadConsults();
        }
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
    widget.onUserChanged();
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

  Future<void> _openConsultChat(int cid, {required bool hasEngineer}) async {
    final msgCtrl = TextEditingController();
    final scrollCtrl = ScrollController();
    List<dynamic> msgs = [];
    bool loading = true;
    bool sending = false;
    String? chatErr;

    Future<void> fetchMsgs(StateSetter setSheet) async {
      try {
        final fresh = await ThimarApi.instance.getConsultMessages(cid);
        setSheet(() {
          msgs = fresh;
          loading = false;
          chatErr = null;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (scrollCtrl.hasClients) {
            scrollCtrl.jumpTo(scrollCtrl.position.maxScrollExtent);
          }
        });
      } catch (_) {
        setSheet(() {
          loading = false;
          chatErr = 'تعذر تحميل الرسائل — تأكد من الإنترنت وحاول التحديث.';
        });
      }
    }

    bool firstLoad = true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            if (firstLoad) {
              firstLoad = false;
              fetchMsgs(setSheet);
            }
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom + 14),
                child: SizedBox(
                  height: MediaQuery.of(ctx).size.height * 0.68,
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('محادثة الاستشارة #$cid', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                          IconButton(
                            tooltip: 'تحديث الرسائل',
                            onPressed: () {
                              setSheet(() => loading = true);
                              fetchMsgs(setSheet);
                            },
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ],
                      ),
                      if (!hasEngineer)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF2B2210) : ThimarTheme.goldSoft,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: ThimarTheme.goldLight.withValues(alpha: 0.6)),
                          ),
                          child: Text(
                            'الاستشارة بانتظار استلام مهندس معتمد. يمكنك ترك تفاصيل إضافية هنا الآن.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isDark ? ThimarTheme.goldLight : const Color(0xFF5D3D07),
                            ),
                          ),
                        ),
                      if (chatErr != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF3E1813) : ThimarTheme.dangerSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            chatErr!,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? const Color(0xFFFFB2A8) : ThimarTheme.danger,
                            ),
                          ),
                        ),
                      const Divider(height: 1),
                      Expanded(
                        child: loading
                            ? const Center(child: CircularProgressIndicator())
                            : msgs.isEmpty
                                ? const Center(
                                    child: Text(
                                      'لا توجد رسائل بعد — اكتب أول رسالة أدناه.',
                                      style: TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                  )
                                : ListView.builder(
                                    controller: scrollCtrl,
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    itemCount: msgs.length,
                                    itemBuilder: (_, i) {
                                      final m = msgs[i] as Map<String, dynamic>;
                                      final mine = m['sender_id'] == ThimarApi.instance.currentUser?['id'];
                                      // Exact backend key from app/db.py: "text"
                                      final bodyText = (m['text'] ?? '').toString();
                                      final senderName = (m['sender_username'] ?? '').toString();
                                      final senderRole = (m['sender_role'] ?? '') == 'engineer' ? 'مهندس زراعي' : 'مزارع';
                                      return Align(
                                        alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                                        child: Container(
                                          margin: const EdgeInsets.only(bottom: 8),
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                          constraints: BoxConstraints(maxWidth: MediaQuery.of(ctx).size.width * 0.78),
                                          decoration: BoxDecoration(
                                            color: mine
                                                ? ThimarTheme.emerald
                                                : (isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft),
                                            borderRadius: BorderRadius.circular(14),
                                            border: mine ? null : Border.all(color: isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              if (!mine && senderName.isNotEmpty)
                                                Text(
                                                  '$senderName • $senderRole',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
                                                    color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                                                  ),
                                                ),
                                              Text(
                                                bodyText,
                                                style: TextStyle(
                                                  fontSize: 13.8,
                                                  height: 1.45,
                                                  color: mine ? Colors.white : (isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: msgCtrl,
                              textInputAction: TextInputAction.send,
                              decoration: const InputDecoration(hintText: 'اكتب رسالتك...'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            icon: sending
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Icon(Icons.send_rounded),
                            style: IconButton.styleFrom(
                              backgroundColor: ThimarTheme.emerald,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(48, 48),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: sending
                                ? null
                                : () async {
                                    final txt = msgCtrl.text.trim();
                                    if (txt.isEmpty) return;
                                    setSheet(() {
                                      sending = true;
                                      chatErr = null;
                                    });
                                    try {
                                      final res = await ThimarApi.instance.sendConsultMessage(cid, txt);
                                      if (res['ok'] == true) {
                                        msgCtrl.clear();
                                        await fetchMsgs(setSheet);
                                      } else {
                                        setSheet(() => chatErr = 'تعذر إرسال الرسالة (${res['error']}).');
                                      }
                                    } catch (_) {
                                      setSheet(() => chatErr = 'تعذر الاتصال بالسيرفر أثناء الإرسال.');
                                    } finally {
                                      setSheet(() => sending = false);
                                    }
                                  },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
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
      builder: (ctx) => SafeArea(
        child: Padding(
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ThimarApi.instance.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          user?['role'] == 'admin'
              ? (widget.isAr ? 'لوحة الإدارة وحسابي' : 'Admin Dashboard')
              : user?['role'] == 'engineer'
                  ? (widget.isAr ? 'لوحة المهندس الزراعي' : 'Engineer Workbench')
                  : (widget.isAr ? 'حسابي واستشاراتي' : 'Account & Consultations'),
        ),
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
          widget.onUserChanged();
          if (ThimarApi.instance.currentUser?['role'] == 'farmer') await _loadConsults();
          if (mounted) setState(() {});
        },
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            if (user == null) _buildAuthCard() else _buildUserCard(user),
            const SizedBox(height: 14),
            if (user != null && user['role'] == 'engineer') ...[
              EngineerPanel(
                user: user,
                isAr: widget.isAr,
                onRefreshUser: () async {
                  await ThimarApi.instance.refreshMe();
                  widget.onUserChanged();
                  if (mounted) setState(() {});
                },
                onOpenChat: _openConsultChat,
              ),
            ] else if (user != null && user['role'] == 'admin') ...[
              AdminPanel(isAr: widget.isAr),
            ] else if (user != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(widget.isAr ? 'استشاراتي' : 'My Consultations', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  TextButton.icon(onPressed: _loadConsults, icon: const Icon(Icons.refresh, size: 18), label: Text(widget.isAr ? 'تحديث' : 'Refresh')),
                ],
              ),
              const SizedBox(height: 6),
              if (_loadingConsults)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else if (_consults.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(widget.isAr ? 'لا توجد استشارات مسجلة حتى الآن. أرسل حالة من تبويب «تشخيص».' : 'No consultations yet. Submit one from the Scan tab.'),
                  ),
                )
              else
                ..._consults.map((c) => _buildConsultCard(c as Map<String, dynamic>)),
            ],
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.language_rounded, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                    title: Text(widget.isAr ? 'اللغة' : 'Language', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(widget.isAr ? 'العربية (الافتراضية)' : 'English'),
                    trailing: Text(widget.isAr ? 'English' : 'العربية', style: const TextStyle(fontWeight: FontWeight.w800)),
                    onTap: widget.onToggleLang,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: Icon(widget.isDark ? Icons.dark_mode : Icons.light_mode, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                    title: Text(widget.isAr ? 'الوضع الداكن' : 'Dark Mode', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(widget.isAr ? 'مريح للعين في الإضاءة الضعيفة' : 'Easier on the eyes in low light'),
                    value: widget.isDark,
                    onChanged: (_) => widget.onToggleTheme(),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.mail_outline_rounded, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                    title: Text(widget.isAr ? 'تواصل معنا / اقترح ميزة' : 'Contact Us', style: const TextStyle(fontWeight: FontWeight.w700)),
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
                  Text(
                    widget.isAr ? 'منصة ثمار الزراعية • الإصدار 3.0.0' : 'Thimar Platform • v3.0.0',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight,
                      fontWeight: FontWeight.w600,
                    ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() {
                      _registerMode = false;
                      _error = null;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        color: !_registerMode
                            ? ThimarTheme.emerald
                            : (isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.bgLight),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: !_registerMode ? ThimarTheme.emerald : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
                      ),
                      child: Text(
                        'تسجيل الدخول',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: !_registerMode ? Colors.white : (isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() {
                      _registerMode = true;
                      _error = null;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        color: _registerMode
                            ? ThimarTheme.emerald
                            : (isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.bgLight),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _registerMode ? ThimarTheme.emerald : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
                      ),
                      child: Text(
                        'حساب جديد',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _registerMode ? Colors.white : (isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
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
              Text(
                _error!,
                style: TextStyle(color: isDark ? const Color(0xFFFF9B8F) : ThimarTheme.danger, fontWeight: FontWeight.w700),
              ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final name = (user['full_name'] ?? user['username'] ?? 'مستخدم').toString();
    final role = user['role'] == 'engineer' ? 'مهندس زراعي' : user['role'] == 'admin' ? 'مدير المنصة' : 'مزارع';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft,
              child: Icon(Icons.person, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                  Text(role, style: TextStyle(color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright, fontWeight: FontWeight.w700)),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final id = (c['id'] as num?)?.toInt() ?? 0;
    final status = (c['status'] ?? '').toString();
    final hasEngineer = c['engineer_id'] != null;
    final canDelete = status == 'open' && !hasEngineer;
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
                        color: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft,
                        child: Icon(Icons.eco_outlined, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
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
                                color: status == 'closed'
                                    ? (isDark ? const Color(0xFF1A3A2D) : ThimarTheme.emeraldSoft)
                                    : (isDark ? const Color(0xFF382C13) : ThimarTheme.goldSoft),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _statusLabel(status),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: status == 'closed'
                                      ? (isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald)
                                      : (isDark ? ThimarTheme.goldLight : ThimarTheme.gold),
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
                    color: isDark ? const Color(0xFF1A3A2D) : ThimarTheme.emeraldSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'رد المهندس: ${verdict.isNotEmpty ? ThimarApi.instance.displayLabel(verdict) : ''}${verdictNote.isNotEmpty ? '\n$verdictNote' : ''}',
                    style: TextStyle(color: isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight, fontSize: 13),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () => _openConsultChat(id, hasEngineer: hasEngineer),
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                    label: const Text('محادثة المهندس'),
                  ),
                  if (canDelete)
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: isDark ? const Color(0xFFFF9B8F) : ThimarTheme.danger),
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
