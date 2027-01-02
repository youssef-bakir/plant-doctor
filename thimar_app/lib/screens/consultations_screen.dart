import 'package:flutter/material.dart';
import '../helpers/ai_parse.dart';
import '../services/api.dart';
import '../theme.dart';
import 'consult_detail_screen.dart';
import 'engineer_panel.dart';

/// Dedicated full-screen Consultations page (Farmer cases / Engineer workbench / Guest intro).
class ConsultationsScreen extends StatefulWidget {
  final bool isAr;
  final void Function(int tabIndex) onNavigate;
  const ConsultationsScreen({
    super.key,
    required this.isAr,
    required this.onNavigate,
  });

  @override
  State<ConsultationsScreen> createState() => _ConsultationsScreenState();
}

class _ConsultationsScreenState extends State<ConsultationsScreen> {
  String _filter = 'all';
  bool _loading = false;
  List<dynamic> _cases = [];

  Map<String, dynamic>? get _user => ThimarApi.instance.currentUser;

  @override
  void initState() {
    super.initState();
    if (_user != null && _user!['role'] == 'farmer') {
      _loadFarmerCases();
    }
  }

  Future<void> _loadFarmerCases() async {
    setState(() => _loading = true);
    try {
      final list = await ThimarApi.instance.getConsults();
      if (!mounted) return;
      setState(() {
        _cases = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isAr;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = _user;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          user?['role'] == 'engineer'
              ? (ar ? 'استشارات المهندس' : 'Engineer Cases')
              : (ar ? 'الاستشارات الزراعية' : 'Consultations'),
        ),
        actions: [
          if (user != null && user['role'] == 'farmer')
            IconButton(
              onPressed: _loadFarmerCases,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: user == null
          ? _buildGuestView(ar, isDark)
          : user['role'] == 'engineer'
              ? ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    EngineerPanel(
                      user: user,
                      isAr: ar,
                      onRefreshUser: () async {
                        await ThimarApi.instance.refreshMe();
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                )
              : user['role'] == 'admin'
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.admin_panel_settings_rounded, size: 48, color: ThimarTheme.emerald),
                            const SizedBox(height: 12),
                            Text(
                              ar ? 'يمكنك مراجعة وحذف جميع الاستشارات من لوحة الإدارة.' : 'Manage all consultations from the Admin tab.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton(
                              onPressed: () => widget.onNavigate(4),
                              child: Text(ar ? 'افتح لوحة الإدارة' : 'Open Admin Panel'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _buildFarmerView(ar, isDark),
    );
  }

  Widget _buildGuestView(bool ar, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1A3A2D) : ThimarTheme.emeraldSoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.support_agent_rounded, size: 34, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                ),
                const SizedBox(height: 14),
                Text(
                  ar ? 'استشارات المهندسين الزراعيين' : 'Certified Agronomist Consultations',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  ar
                      ? 'ارسل صورة الورقة لمهندس معتمد، اطّلع على ملفات المهندسين المتقدمين، واختار المناسب لك لبدء المحادثة.\nالخدمة مجانية لفترة محدودة!'
                      : 'Send your leaf photo to a certified agronomist, review applicants, pick the best match, and chat directly.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, height: 1.55, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => widget.onNavigate(4),
                    icon: const Icon(Icons.login_rounded),
                    label: Text(ar ? 'سجّل دخول أو أنشئ حساباً' : 'Sign In or Register'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFarmerView(bool ar, bool isDark) {
    final filtered = _cases.where((c) {
      if (_filter == 'all') return true;
      return c['status'] == _filter;
    }).toList();

    return RefreshIndicator(
      onRefresh: _loadFarmerCases,
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Row(
              children: [
                _chip(ar ? 'الكل' : 'All', _filter == 'all', () => setState(() => _filter = 'all')),
                const SizedBox(width: 8),
                _chip(ar ? 'بانتظار مهندس' : 'Open', _filter == 'open', () => setState(() => _filter = 'open')),
                const SizedBox(width: 8),
                _chip(ar ? 'قيد المراجعة' : 'Claimed', _filter == 'claimed', () => setState(() => _filter = 'claimed')),
                const SizedBox(width: 8),
                _chip(ar ? 'مكتملة' : 'Closed', _filter == 'closed', () => setState(() => _filter = 'closed')),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                children: [
                                  const Icon(Icons.eco_outlined, size: 42, color: ThimarTheme.emerald),
                                  const SizedBox(height: 10),
                                  Text(
                                    ar ? 'لا توجد استشارات في هذا القسم حالياً.' : 'No consultations here yet.',
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 12),
                                  ElevatedButton.icon(
                                    onPressed: () => widget.onNavigate(1),
                                    icon: const Icon(Icons.camera_alt_rounded),
                                    label: Text(ar ? 'افحص ورقة وأرسل استشارة' : 'Scan & Send Case'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final c = filtered[i] as Map<String, dynamic>;
                          final cid = (c['id'] as num?)?.toInt() ?? 0;
                          final status = (c['status'] ?? '').toString();
                          final ai = extractAiResult(c);
                          final aiLabel = extractPredictedLabel(ai);
                          final aiConf = extractConfidence(ai);
                          final engName = (c['engineer_full_name'] ?? c['engineer_username'] ?? '').toString();
                          final note = (c['farmer_note'] ?? '').toString();
                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ConsultDetailScreen(
                                      initialCase: c,
                                      isAr: ar,
                                      onChanged: _loadFarmerCases,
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
                                        ThimarApi.instance.consultImageUrl(cid),
                                        headers: ThimarApi.instance.authHeaders,
                                        width: 72,
                                        height: 72,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Container(
                                          width: 72,
                                          height: 72,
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
                                              Text('${ar ? 'استشارة' : 'Case'} #$cid', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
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
                                          const SizedBox(height: 3),
                                          Text(
                                            'AI: ${aiLabel.isNotEmpty ? ThimarApi.instance.displayLabel(aiLabel) : (ar ? 'غير محدد' : 'Unknown')}'
                                            '${aiConf > 0 ? ' (${(aiConf * 100).round()}%)' : ''}',
                                            style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w800, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                                          ),
                                          if (engName.isNotEmpty)
                                            Text('${ar ? 'المهندس:' : 'Engineer:'} $engName', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                          if (note.isNotEmpty)
                                            Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? ThimarTheme.emerald : (isDark ? ThimarTheme.surfaceDarkElevated : Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? ThimarTheme.emerald : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: active ? Colors.white : (isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight)),
        ),
      ),
    );
  }
}
