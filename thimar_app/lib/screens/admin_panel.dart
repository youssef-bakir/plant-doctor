import 'package:flutter/material.dart';
import '../services/api.dart';
import '../theme.dart';

class AdminPanel extends StatefulWidget {
  final bool isAr;
  const AdminPanel({super.key, this.isAr = true});

  @override
  State<AdminPanel> createState() => _AdminPanelState();
}

class _AdminPanelState extends State<AdminPanel> {
  int _tab = 0; // 0 = pending engineers, 1 = consults, 2 = contacts
  bool _loading = true;
  Map<String, dynamic> _counts = {};
  List<dynamic> _pending = [];
  List<dynamic> _consults = [];
  List<dynamic> _contacts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        ThimarApi.instance.getAdminDashboard(),
        ThimarApi.instance.getAdminConsults(),
        ThimarApi.instance.getAdminContacts(),
      ]);
      if (!mounted) return;
      final dash = res[0] as Map<String, dynamic>;
      setState(() {
        _counts = (dash['counts'] as Map<String, dynamic>?) ?? {};
        _pending = (dash['pending_engineers'] as List<dynamic>?) ?? [];
        _consults = res[1] as List<dynamic>;
        _contacts = res[2] as List<dynamic>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _decide(int uid, bool approve) async {
    final ok = await ThimarApi.instance.decideEngineer(uid, approve: approve);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok
            ? (approve ? (widget.isAr ? 'تم اعتماد المهندس بنجاح!' : 'Engineer approved!') : (widget.isAr ? 'تم رفض الطلب.' : 'Rejected.'))
            : (widget.isAr ? 'تعذر تنفيذ الإجراء.' : 'Action failed.')),
      ),
    );
    if (ok) _load();
  }

  Future<void> _deleteConsult(int cid) async {
    final ok = await ThimarApi.instance.deleteAdminConsult(cid);
    if (!mounted) return;
    if (ok) _load();
  }

  Future<void> _deleteContact(int mid) async {
    final ok = await ThimarApi.instance.deleteAdminContact(mid);
    if (!mounted) return;
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(widget.isAr ? 'لوحة تحكم الإدارة' : 'Admin Dashboard', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        GridView.count(
          crossAxisCount: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _kpi('${_counts['total_users'] ?? 0}', widget.isAr ? 'إجمالي المستخدمين' : 'Users', ThimarTheme.emerald),
            _kpi('${_counts['engineers_pending'] ?? 0}', widget.isAr ? 'مهندسون بانتظار الاعتماد' : 'Pending Eng.', ThimarTheme.gold),
            _kpi('${_counts['consultations_open'] ?? 0}', widget.isAr ? 'استشارات مفتوحة' : 'Open Cases', ThimarTheme.info),
            _kpi('${_counts['total_scans'] ?? 0}', widget.isAr ? 'فحوصات AI' : 'AI Scans', ThimarTheme.emeraldBright),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _seg('${widget.isAr ? 'المهندسون' : 'Pending'} (${_pending.length})', _tab == 0, () => setState(() => _tab = 0))),
            const SizedBox(width: 6),
            Expanded(child: _seg('${widget.isAr ? 'الاستشارات' : 'Cases'} (${_consults.length})', _tab == 1, () => setState(() => _tab = 1))),
            const SizedBox(width: 6),
            Expanded(child: _seg('${widget.isAr ? 'الرسائل' : 'Msgs'} (${_contacts.length})', _tab == 2, () => setState(() => _tab = 2))),
          ],
        ),
        const SizedBox(height: 10),
        if (_tab == 0)
          _pending.isEmpty
              ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(widget.isAr ? 'لا توجد طلبات مهندسين معلقة.' : 'No pending engineer requests.')))
              : Column(
                  children: _pending.map((u) {
                    final m = u as Map<String, dynamic>;
                    final uid = (m['id'] as num).toInt();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${m['full_name'] ?? m['username']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              if ((m['governorate'] ?? '').toString().isNotEmpty)
                                Text('${m['governorate']} • ${m['specialty'] ?? ''}', style: TextStyle(fontSize: 12.5, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight)),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () => _decide(uid, true),
                                      icon: const Icon(Icons.check, size: 17),
                                      label: Text(widget.isAr ? 'اعتماد' : 'Approve'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(foregroundColor: ThimarTheme.danger),
                                      onPressed: () => _decide(uid, false),
                                      icon: const Icon(Icons.close, size: 17),
                                      label: Text(widget.isAr ? 'رفض' : 'Reject'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                )
        else if (_tab == 1)
          _consults.isEmpty
              ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(widget.isAr ? 'لا توجد استشارات.' : 'No consultations.')))
              : Column(
                  children: _consults.take(30).map((c) {
                    final m = c as Map<String, dynamic>;
                    final cid = (m['id'] as num).toInt();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              ThimarApi.instance.consultImageUrl(cid),
                              headers: ThimarApi.instance.authHeaders,
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(Icons.eco_outlined),
                            ),
                          ),
                          title: Text('${widget.isAr ? 'استشارة' : 'Case'} #$cid • ${m['status']}'),
                          subtitle: Text((m['farmer_note'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: ThimarTheme.danger),
                            onPressed: () => _deleteConsult(cid),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                )
        else
          _contacts.isEmpty
              ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(widget.isAr ? 'لا توجد رسائل تواصل.' : 'No contact messages.')))
              : Column(
                  children: _contacts.take(30).map((msg) {
                    final m = msg as Map<String, dynamic>;
                    final mid = (m['id'] as num).toInt();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          title: Text('${m['name'] ?? ''} — ${m['subject'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          subtitle: Text('${m['message'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: ThimarTheme.danger),
                            onPressed: () => _deleteContact(mid),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
      ],
    );
  }

  Widget _kpi(String val, String label, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(val, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: isDark ? Colors.white : color, height: 1.1)),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight)),
          ],
        ),
      ),
    );
  }

  Widget _seg(String text, bool active, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? ThimarTheme.emerald : (isDark ? ThimarTheme.surfaceDarkElevated : Colors.white),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? ThimarTheme.emerald : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: active ? Colors.white : (isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight)),
        ),
      ),
    );
  }
}
