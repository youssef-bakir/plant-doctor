import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../helpers/tr_maps.dart';
import '../services/api.dart';
import '../theme.dart';
import 'admin_panel.dart';
import 'consult_detail_screen.dart';
import 'engineer_panel.dart';
import 'profile_edit_sheet.dart';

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
    if (ThimarApi.instance.currentUser?['role'] == 'farmer') _loadConsults();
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
      setState(() => _error = widget.isAr ? 'من فضلك أكمل البيانات المطلوبة' : 'Please fill all required fields');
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
        if (ThimarApi.instance.currentUser?['role'] == 'farmer') await _loadConsults();
      } else {
        setState(() {
          _busy = false;
          _error = _registerMode
              ? (widget.isAr ? 'تعذر إنشاء الحساب — جرّب اسم مستخدم آخر' : 'Could not register')
              : (widget.isAr ? 'بيانات الدخول غير صحيحة' : 'Invalid credentials');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = widget.isAr ? 'تعذر الاتصال بالسيرفر، تأكد من الإنترنت' : 'Network error';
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

  Future<void> _openContact() async {
    final ar = widget.isAr;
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
                Text(ar ? 'تواصل مع يوسف بكير / إدارة ثمار' : 'Contact Thimar Team', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TextField(controller: nameC, decoration: InputDecoration(labelText: ar ? 'الاسم' : 'Name')),
                const SizedBox(height: 10),
                TextField(controller: emailC, decoration: InputDecoration(labelText: ar ? 'البريد الإلكتروني' : 'Email')),
                const SizedBox(height: 10),
                TextField(controller: subjC, decoration: InputDecoration(labelText: ar ? 'الموضوع' : 'Subject')),
                const SizedBox(height: 10),
                TextField(controller: msgC, maxLines: 3, decoration: InputDecoration(labelText: ar ? 'الرسالة' : 'Message')),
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
                        SnackBar(content: Text(ok ? (ar ? 'تم إرسال رسالتك بنجاح!' : 'Message sent!') : (ar ? 'تعذر الإرسال.' : 'Failed.'))),
                      );
                    }
                  },
                  child: Text(ar ? 'إرسال الرسالة' : 'Send Message'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Map<String, dynamic> _parseAi(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is String && raw.isNotEmpty) {
      try {
        return jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    return {};
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isAr;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ThimarApi.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          user?['role'] == 'admin'
              ? (ar ? 'لوحة الإدارة' : 'Admin Dashboard')
              : user?['role'] == 'engineer'
                  ? (ar ? 'لوحة المهندس الزراعي' : 'Engineer Workbench')
                  : (ar ? 'حسابي واستشاراتي' : 'Account & Consultations'),
        ),
        // Clean compact actions in AppBar instead of cluttering the body!
        actions: [
          IconButton(
            tooltip: ar ? 'Switch to English' : 'التبديل للعربية',
            onPressed: widget.onToggleLang,
            icon: Text(
              ar ? 'EN' : 'ع',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
            ),
          ),
          IconButton(
            tooltip: widget.isDark ? (ar ? 'الوضع الفاتح' : 'Light mode') : (ar ? 'الوضع الداكن' : 'Dark mode'),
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
                isAr: ar,
                onRefreshUser: () async {
                  await ThimarApi.instance.refreshMe();
                  widget.onUserChanged();
                  if (mounted) setState(() {});
                },
              ),
            ] else if (user != null && user['role'] == 'admin') ...[
              AdminPanel(isAr: ar),
            ] else if (user != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(ar ? 'استشاراتي' : 'My Consultations', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  TextButton.icon(onPressed: _loadConsults, icon: const Icon(Icons.refresh, size: 18), label: Text(ar ? 'تحديث' : 'Refresh')),
                ],
              ),
              const SizedBox(height: 6),
              if (_loadingConsults)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else if (_consults.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(ar ? 'لا توجد استشارات مسجلة حتى الآن. أرسل حالة من تبويب «تشخيص».' : 'No consultations yet. Submit one from the Scan tab.'),
                  ),
                )
              else
                ..._consults.map((c) => _buildConsultCard(c as Map<String, dynamic>)),
            ],
            const SizedBox(height: 18),
            Center(
              child: Column(
                children: [
                  SvgPicture.asset('assets/logo.svg', width: 40, height: 40),
                  const SizedBox(height: 8),
                  Text(
                    ar ? 'تم تطوير منصة ثمار بواسطة يوسف بكير' : 'Developed by Youssef Bakir',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _openContact,
                    icon: const Icon(Icons.mail_outline_rounded, size: 16),
                    label: Text(ar ? 'تواصل مع المطوّر' : 'Contact Developer'),
                  ),
                  Text(
                    ar ? 'الإصدار 4.0.0' : 'v4.0.0',
                    style: TextStyle(fontSize: 11.5, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight),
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
    final ar = widget.isAr;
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
                        color: !_registerMode ? ThimarTheme.emerald : (isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.bgLight),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: !_registerMode ? ThimarTheme.emerald : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
                      ),
                      child: Text(
                        ar ? 'تسجيل الدخول' : 'Sign In',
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
                        color: _registerMode ? ThimarTheme.emerald : (isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.bgLight),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _registerMode ? ThimarTheme.emerald : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
                      ),
                      child: Text(
                        ar ? 'حساب جديد' : 'Register',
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
              TextField(controller: _nameCtrl, decoration: InputDecoration(labelText: ar ? 'الاسم الكامل' : 'Full Name', prefixIcon: const Icon(Icons.badge_outlined))),
              const SizedBox(height: 10),
              TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: ar ? 'رقم الموبايل (اختياري)' : 'Phone (optional)', prefixIcon: const Icon(Icons.phone_outlined))),
              const SizedBox(height: 10),
            ],
            TextField(controller: _userCtrl, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: ar ? 'اسم المستخدم' : 'Username', prefixIcon: const Icon(Icons.person_outline))),
            const SizedBox(height: 10),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: ar ? 'كلمة المرور' : 'Password', prefixIcon: const Icon(Icons.lock_outline)),
              onSubmitted: (_) => _submitAuth(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: isDark ? const Color(0xFFFF9B8F) : ThimarTheme.danger, fontWeight: FontWeight.w700)),
            ],
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _busy ? null : _submitAuth,
              child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(_registerMode ? (ar ? 'إنشاء حساب مجاني' : 'Create Free Account') : (ar ? 'دخول' : 'Sign In')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserCard(Map<String, dynamic> user) {
    final ar = widget.isAr;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final name = (user['full_name'] ?? user['username'] ?? '').toString();
    final role = user['role'] == 'engineer'
        ? (ar ? 'مهندس زراعي' : 'Agronomist')
        : user['role'] == 'admin'
            ? (ar ? 'مدير المنصة' : 'Admin')
            : (ar ? 'مزارع' : 'Farmer');
    final avatar = (user['avatar_file'] ?? '').toString();
    final gov = (user['governorate'] ?? '').toString();
    final bio = (user['bio'] ?? '').toString();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft,
                  backgroundImage: avatar.isNotEmpty
                      ? NetworkImage(ThimarApi.instance.avatarUrl(avatar), headers: ThimarApi.instance.authHeaders)
                      : null,
                  child: avatar.isEmpty
                      ? Icon(Icons.person_rounded, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald, size: 30)
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                      Text(
                        '$role${gov.isNotEmpty ? ' • ${ThimarTr.govName(gov, isAr: ar)}' : ''}',
                        style: TextStyle(color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright, fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                      if (bio.isNotEmpty)
                        Text(bio, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ProfileEditScreen(
                            user: user,
                            isAr: ar,
                            onUpdated: () {
                              widget.onUserChanged();
                              if (mounted) setState(() {});
                            },
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(ar ? 'الملف الشخصي وكلمة المرور' : 'Edit Profile'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: ar ? 'تسجيل الخروج' : 'Logout',
                  onPressed: _busy ? null : _logout,
                  icon: const Icon(Icons.logout_rounded, size: 20),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConsultCard(Map<String, dynamic> c) {
    final ar = widget.isAr;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final id = (c['id'] as num?)?.toInt() ?? 0;
    final status = (c['status'] ?? '').toString();
    final ai = _parseAi(c['ai_result_json']);
    final aiLabel = (ai['predicted_label'] ?? '').toString();
    final note = (c['farmer_note'] ?? '').toString();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ConsultDetailScreen(
                  initialCase: c,
                  isAr: ar,
                  onChanged: _loadConsults,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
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
                          Text('${ar ? 'استشارة' : 'Case'} #$id', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: status == 'closed'
                                  ? (isDark ? const Color(0xFF1A3A2D) : ThimarTheme.emeraldSoft)
                                  : (isDark ? const Color(0xFF382C13) : ThimarTheme.goldSoft),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              status == 'closed'
                                  ? (ar ? 'مكتملة' : 'Closed')
                                  : status == 'claimed'
                                      ? (ar ? 'قيد المراجعة' : 'Claimed')
                                      : (ar ? 'بانتظار مهندس' : 'Open'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: status == 'closed' ? ThimarTheme.emeraldBright : ThimarTheme.gold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (aiLabel.isNotEmpty)
                        Text(
                          ThimarApi.instance.displayLabel(aiLabel),
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                        ),
                      if (note.isNotEmpty)
                        Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                      const SizedBox(height: 4),
                      Text(
                        ar ? 'اضغط لعرض التفاصيل والطلبات والمحادثة ←' : 'Tap for details, requests & chat →',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
