import 'package:flutter/material.dart';
import '../helpers/ai_parse.dart';
import '../helpers/tr_maps.dart';
import '../services/api.dart';
import '../theme.dart';

class AdminPanel extends StatefulWidget {
  final bool isAr;
  const AdminPanel({super.key, this.isAr = true});

  @override
  State<AdminPanel> createState() => _AdminPanelState();
}

class _AdminPanelState extends State<AdminPanel> {
  int _tab = 0; // 0 = pending engineers, 1 = consults, 2 = contacts, 3 = tickets
  bool _loading = true;
  Map<String, dynamic> _counts = {};
  List<dynamic> _pending = [];
  List<dynamic> _consults = [];
  List<dynamic> _contacts = [];
  List<dynamic> _tickets = [];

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
        ThimarApi.instance.getAdminTickets(),
      ]);
      if (!mounted) return;
      final dash = res[0] as Map<String, dynamic>;
      setState(() {
        _counts = (dash['counts'] as Map<String, dynamic>?) ?? {};
        _pending = (dash['pending_engineers'] as List<dynamic>?) ?? [];
        _consults = res[1] as List<dynamic>;
        _contacts = res[2] as List<dynamic>;
        _tickets = res[3] as List<dynamic>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _zoomUrl(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(10),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Image.network(url, headers: ThimarApi.instance.authHeaders, fit: BoxFit.contain),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white),
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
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
    if (await ThimarApi.instance.deleteAdminConsult(cid)) _load();
  }

  Future<void> _deleteContact(int mid) async {
    if (await ThimarApi.instance.deleteAdminContact(mid)) _load();
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isAr;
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
            Text(ar ? 'لوحة تحكم الإدارة' : 'Admin Dashboard', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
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
            _kpi('${_counts['total_users'] ?? 0}', ar ? 'إجمالي المستخدمين' : 'Users', ThimarTheme.emerald),
            _kpi('${_counts['engineers_pending'] ?? 0}', ar ? 'مهندسون بانتظار الاعتماد' : 'Pending Eng.', ThimarTheme.gold),
            _kpi('${_counts['consultations_open'] ?? 0}', ar ? 'استشارات مفتوحة' : 'Open Cases', ThimarTheme.info),
            _kpi('${_counts['total_scans'] ?? 0}', ar ? 'فحوصات AI' : 'AI Scans', ThimarTheme.emeraldBright),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _seg('${ar ? 'المهندسون' : 'Pending'} (${_pending.length})', _tab == 0, () => setState(() => _tab = 0)),
              const SizedBox(width: 6),
              _seg('${ar ? 'الاستشارات' : 'Cases'} (${_consults.length})', _tab == 1, () => setState(() => _tab = 1)),
              const SizedBox(width: 6),
              _seg('${ar ? 'الرسائل' : 'Msgs'} (${_contacts.length})', _tab == 2, () => setState(() => _tab = 2)),
              const SizedBox(width: 6),
              _seg('${ar ? 'الشكاوى' : 'Tickets'} (${_tickets.length})', _tab == 3, () => setState(() => _tab = 3)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (_tab == 0)
          _pending.isEmpty
              ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(ar ? 'لا توجد طلبات مهندسين معلقة.' : 'No pending engineer requests.')))
              : Column(
                  children: _pending.map((u) {
                    final m = u as Map<String, dynamic>;
                    final uid = (m['id'] as num).toInt();
                    final hasCard = (m['id_card_file'] ?? '').toString().isNotEmpty;
                    final cardUrl = ThimarApi.instance.engineerIdCardUrl(uid);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${m['full_name'] ?? m['username']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                              Text(
                                '@${m['username'] ?? ''}  •  ${m['phone'] ?? ''}',
                                style: TextStyle(fontSize: 12, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${ThimarTr.specName((m['specialty'] ?? '').toString(), isAr: ar)}  •  ${ThimarTr.govName((m['governorate'] ?? '').toString(), isAr: ar)}',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                              ),
                              if ((m['credential_note'] ?? '').toString().isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text('${ar ? 'بيانات الاعتماد:' : 'Credentials:'} ${m['credential_note']}', style: const TextStyle(fontSize: 13)),
                              ],
                              if (hasCard) ...[
                                const SizedBox(height: 10),
                                Text(ar ? 'صورة كارنيه النقابة (اضغط للتكبير):' : 'ID Card Photo (tap to zoom):', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () => _zoomUrl(cardUrl),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.network(
                                      cardUrl,
                                      headers: ThimarApi.instance.authHeaders,
                                      height: 170,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        height: 100,
                                        color: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.bgLight,
                                        child: Center(child: Text(ar ? 'تعذر تحميل صورة الكارنيه' : 'Failed to load ID card')),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () => _decide(uid, true),
                                      icon: const Icon(Icons.check, size: 17),
                                      label: Text(ar ? 'اعتماد' : 'Approve'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(foregroundColor: ThimarTheme.danger),
                                      onPressed: () => _decide(uid, false),
                                      icon: const Icon(Icons.close, size: 17),
                                      label: Text(ar ? 'رفض' : 'Reject'),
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
              ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(ar ? 'لا توجد استشارات.' : 'No consultations.')))
              : Column(
                  children: _consults.take(40).map((c) {
                    final m = c as Map<String, dynamic>;
                    final cid = (m['id'] as num).toInt();
                    final ai = extractAiResult(m);
                    final lbl = extractPredictedLabel(ai);
                    final imgUrl = ThimarApi.instance.consultImageUrl(cid);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: GestureDetector(
                            onTap: () => _zoomUrl(imgUrl),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(imgUrl, headers: ThimarApi.instance.authHeaders, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.eco_outlined)),
                            ),
                          ),
                          title: Text('${ar ? 'استشارة' : 'Case'} #$cid • ${m['status']}'),
                          subtitle: Text(lbl.isNotEmpty ? ThimarApi.instance.displayLabel(lbl) : (m['farmer_note'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: IconButton(icon: const Icon(Icons.delete_outline, color: ThimarTheme.danger), onPressed: () => _deleteConsult(cid)),
                        ),
                      ),
                    );
                  }).toList(),
                )
        else if (_tab == 2)
          _contacts.isEmpty
              ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(ar ? 'لا توجد رسائل تواصل.' : 'No contact messages.')))
              : Column(
                  children: _contacts.take(40).map((msg) {
                    final m = msg as Map<String, dynamic>;
                    final mid = (m['id'] as num).toInt();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          title: Text('${m['name'] ?? ''} — ${m['subject'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          subtitle: Text('${m['message'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                          trailing: IconButton(icon: const Icon(Icons.delete_outline, color: ThimarTheme.danger), onPressed: () => _deleteContact(mid)),
                        ),
                      ),
                    );
                  }).toList(),
                )
        else
          _tickets.isEmpty
              ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(ar ? 'لا توجد شكاوى أو تذاكر دعم.' : 'No support tickets.')))
              : Column(
                  children: _tickets.take(40).map((t) {
                    final m = t as Map<String, dynamic>;
                    final tid = (m['id'] as num).toInt();
                    final st = (m['status'] ?? 'open').toString();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          title: Text('${m['subject'] ?? ''} ($st)', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          subtitle: Text('${m['description'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                          trailing: st != 'resolved'
                              ? TextButton(
                                  onPressed: () async {
                                    if (await ThimarApi.instance.resolveAdminTicket(tid, 'resolved', 'تمت المراجعة')) _load();
                                  },
                                  child: Text(ar ? 'إغلاق' : 'Resolve'),
                                )
                              : const Icon(Icons.check_circle, color: ThimarTheme.emeraldBright),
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
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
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
