import 'package:flutter/material.dart';
import '../services/api.dart';
import '../theme.dart';

class EngineerPanel extends StatefulWidget {
  final Map<String, dynamic> user;
  final VoidCallback onRefreshUser;
  final void Function(int cid, {required bool hasEngineer}) onOpenChat;
  final bool isAr;
  const EngineerPanel({
    super.key,
    required this.user,
    required this.onRefreshUser,
    required this.onOpenChat,
    this.isAr = true,
  });

  @override
  State<EngineerPanel> createState() => _EngineerPanelState();
}

class _EngineerPanelState extends State<EngineerPanel> {
  int _tab = 0; // 0 = open, 1 = mine
  bool _loading = true;
  List<dynamic> _cases = [];

  bool get _approved => widget.user['engineer_status'] == 'approved';

  @override
  void initState() {
    super.initState();
    if (_approved) {
      _loadCases();
    } else {
      _loading = false;
    }
  }

  Future<void> _loadCases() async {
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

  Future<void> _claim(int cid) async {
    final res = await ThimarApi.instance.claimConsult(cid);
    if (!mounted) return;
    if (res['ok'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'تم استلام الحالة #$cid بنجاح!' : 'Case #$cid claimed!')),
      );
      _loadCases();
      setState(() => _tab = 1);
    } else {
      // Fall back to claim request if backend requires farmer approval
      final req = await ThimarApi.instance.requestClaimConsult(cid, widget.isAr ? 'جاهز لمراجعة الحالة' : 'Ready to review this case');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(req['ok'] == true
              ? (widget.isAr ? 'تم إرسال طلب استلام للمزارع.' : 'Claim request sent to farmer.')
              : (widget.isAr ? 'تعذر استلام الحالة (${res['error']}).' : 'Could not claim (${res['error']}).')),
        ),
      );
    }
  }

  Future<void> _submitVerdict(int cid) async {
    final keys = ThimarApi.instance.labels.keys.where((k) => k != 'unknown').toList()..sort();
    if (keys.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'جارٍ تحميل قائمة التشخيصات...' : 'Loading labels...')),
      );
      return;
    }
    String selected = keys.first;
    final noteCtrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.isAr ? 'إرسال التشخيص النهائي للحالة #$cid' : 'Submit Final Verdict #$cid',
                  style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selected,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: widget.isAr ? 'التشخيص المعتمد' : 'Verified Diagnosis'),
                  items: keys
                      .map((k) => DropdownMenuItem(
                            value: k,
                            child: Text(ThimarApi.instance.displayLabel(k), overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheet(() => selected = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: widget.isAr ? 'توصية وخطة العلاج للمزارع' : 'Recommendation & Care Plan'),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.verified_rounded),
                  label: Text(widget.isAr ? 'اعتماد وإرسال للمزارع' : 'Confirm & Send'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    final res = await ThimarApi.instance.submitVerdict(cid, selected, noteCtrl.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['ok'] == true
            ? (widget.isAr ? 'تم إرسال القرار النهائي للمزارع بنجاح!' : 'Final verdict submitted!')
            : (widget.isAr ? 'تعذر إرسال القرار (${res['error']}).' : 'Failed (${res['error']}).')),
      ),
    );
    if (res['ok'] == true) _loadCases();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!_approved) {
      return Card(
        color: isDark ? const Color(0xFF2B2210) : ThimarTheme.goldSoft,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.hourglass_top_rounded, color: isDark ? ThimarTheme.goldLight : ThimarTheme.gold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.isAr ? 'حساب المهندس قيد المراجعة' : 'Engineer Account Pending Review',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: isDark ? ThimarTheme.goldLight : const Color(0xFF5D3D07),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.isAr
                    ? 'إدارة ثمار تراجع بيانات اعتمادك الآن. الاستشارات مجانية لفترة محدودة وبعدها ستكون برسوم للمهندس.'
                    : 'Admin is reviewing your credentials. Consultations are free for a limited time, then paid per engineer.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: isDark ? ThimarTheme.inkDark : const Color(0xFF4F3406),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: widget.onRefreshUser,
                icon: const Icon(Icons.refresh),
                label: Text(widget.isAr ? 'تحديث حالة الاعتماد' : 'Refresh Approval Status'),
              ),
            ],
          ),
        ),
      );
    }

    final myId = widget.user['id'];
    final openCases = _cases.where((c) => c['status'] == 'open' && c['engineer_id'] == null).toList();
    final myCases = _cases.where((c) => c['engineer_id'] == myId).toList();
    final shown = _tab == 0 ? openCases : myCases;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF2B2210) : ThimarTheme.goldSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ThimarTheme.goldLight.withValues(alpha: 0.6)),
          ),
          child: Text(
            widget.isAr
                ? 'مرحباً دكتور! الاستشارات حالياً مجانية لفترة محدودة وبعدها ستكون برسوم للمهندس.'
                : 'Welcome! Consultations are free for a limited time, then paid to engineers.',
            style: TextStyle(
              fontSize: 12.2,
              fontWeight: FontWeight.w700,
              color: isDark ? ThimarTheme.goldLight : const Color(0xFF5D3D07),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _segBtn(
                '${widget.isAr ? 'متاحة' : 'Open'} (${openCases.length})',
                _tab == 0,
                () => setState(() => _tab = 0),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _segBtn(
                '${widget.isAr ? 'حالاتي' : 'My Cases'} (${myCases.length})',
                _tab == 1,
                () => setState(() => _tab = 1),
              ),
            ),
            IconButton(
              tooltip: widget.isAr ? 'تحديث' : 'Refresh',
              onPressed: _loadCases,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_loading)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (shown.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                _tab == 0
                    ? (widget.isAr ? 'لا توجد استشارات مفتوحة حالياً.' : 'No open consultations right now.')
                    : (widget.isAr ? 'لم تستلم أي استشارة بعد.' : 'You have not claimed any consultations yet.'),
              ),
            ),
          )
        else
          ...shown.map((c) {
            final m = c as Map<String, dynamic>;
            final cid = (m['id'] as num?)?.toInt() ?? 0;
            final status = (m['status'] ?? '').toString();
            final note = (m['farmer_note'] ?? '').toString();
            final isMine = m['engineer_id'] == myId;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              ThimarApi.instance.consultImageUrl(cid),
                              headers: ThimarApi.instance.authHeaders,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 64,
                                height: 64,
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
                                Text(
                                  '${widget.isAr ? 'استشارة' : 'Case'} #$cid',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                                ),
                                if (note.isNotEmpty)
                                  Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                                Text(
                                  status == 'closed'
                                      ? (widget.isAr ? 'مكتملة' : 'Closed')
                                      : status == 'claimed'
                                          ? (widget.isAr ? 'قيد مراجعتك' : 'Claimed')
                                          : (widget.isAr ? 'مفتوحة' : 'Open'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: status == 'closed' ? ThimarTheme.emeraldBright : ThimarTheme.gold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (!isMine)
                        ElevatedButton.icon(
                          onPressed: () => _claim(cid),
                          icon: const Icon(Icons.assignment_turned_in_outlined, size: 18),
                          label: Text(widget.isAr ? 'استلام الحالة' : 'Claim Case'),
                          style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 42)),
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => widget.onOpenChat(cid, hasEngineer: true),
                                icon: const Icon(Icons.chat_bubble_outline, size: 17),
                                label: Text(widget.isAr ? 'محادثة المزارع' : 'Chat'),
                              ),
                            ),
                            if (status != 'closed') ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _submitVerdict(cid),
                                  icon: const Icon(Icons.verified_outlined, size: 17),
                                  label: Text(widget.isAr ? 'رد نهائي' : 'Verdict'),
                                ),
                              ),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _segBtn(String text, bool active, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? ThimarTheme.emerald : (isDark ? ThimarTheme.surfaceDarkElevated : Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? ThimarTheme.emerald : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: active ? Colors.white : (isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight),
          ),
        ),
      ),
    );
  }
}
