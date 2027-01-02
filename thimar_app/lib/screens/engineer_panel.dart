import 'package:flutter/material.dart';
import '../helpers/ai_parse.dart';
import '../services/api.dart';
import '../theme.dart';
import 'consult_detail_screen.dart';

class EngineerPanel extends StatefulWidget {
  final Map<String, dynamic> user;
  final VoidCallback onRefreshUser;
  final bool isAr;
  const EngineerPanel({
    super.key,
    required this.user,
    required this.onRefreshUser,
    this.isAr = true,
  });

  @override
  State<EngineerPanel> createState() => _EngineerPanelState();
}

class _EngineerPanelState extends State<EngineerPanel> {
  int _tab = 0; // 0 = open cases, 1 = my assigned/closed cases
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

  void _zoomLeaf(int cid) {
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
              child: Image.network(
                ThimarApi.instance.consultImageUrl(cid),
                headers: ThimarApi.instance.authHeaders,
                fit: BoxFit.contain,
              ),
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

  @override
  Widget build(BuildContext context) {
    final ar = widget.isAr;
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
                      ar ? 'حساب المهندس قيد المراجعة' : 'Engineer Account Pending Review',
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
                ar
                    ? 'إدارة ثمار تراجع بيانات اعتمادك وصورة الكارنيه الآن. الاستشارات مجانية لفترة محدودة وبعدها ستكون برسوم للمهندس.'
                    : 'Admin is reviewing your credentials and ID card. Consultations are free for a limited time, then paid per engineer.',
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
                label: Text(ar ? 'تحديث حالة الاعتماد' : 'Refresh Approval Status'),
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
            ar
                ? 'اضغط على الصورة لتكبيرها، أو اضغط على الكارت لفتح التفاصيل وإرسال طلب استلام للمزارع.'
                : 'Tap any photo to zoom, or tap the card to view details and send a claim request.',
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
            Expanded(child: _segBtn('${ar ? 'متاحة' : 'Open'} (${openCases.length})', _tab == 0, () => setState(() => _tab = 0))),
            const SizedBox(width: 8),
            Expanded(child: _segBtn('${ar ? 'حالاتي المقبولة' : 'My Cases'} (${myCases.length})', _tab == 1, () => setState(() => _tab = 1))),
            IconButton(tooltip: ar ? 'تحديث' : 'Refresh', onPressed: _loadCases, icon: const Icon(Icons.refresh_rounded)),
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
                    ? (ar ? 'لا توجد استشارات مفتوحة حالياً.' : 'No open consultations right now.')
                    : (ar ? 'لا توجد حالات مقبولة لك بعد — أرسل طلب استلام من تبويب «متاحة».' : 'No accepted cases yet.'),
              ),
            ),
          )
        else
          ...shown.map((c) {
            final m = c as Map<String, dynamic>;
            final cid = (m['id'] as num?)?.toInt() ?? 0;
            final status = (m['status'] ?? '').toString();
            final note = (m['farmer_note'] ?? '').toString();
            // Fixed: reads backend `ai_result` directly (no longer "غير محدد"!)
            final ai = extractAiResult(m);
            final aiLabel = extractPredictedLabel(ai);
            final aiConf = extractConfidence(ai);
            final isMine = m['engineer_id'] == myId;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ConsultDetailScreen(
                          initialCase: m,
                          isAr: ar,
                          onChanged: _loadCases,
                        ),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: () => _zoomLeaf(cid),
                              child: Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.network(
                                      ThimarApi.instance.consultImageUrl(cid),
                                      headers: ThimarApi.instance.authHeaders,
                                      width: 78,
                                      height: 78,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        width: 78,
                                        height: 78,
                                        color: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft,
                                        child: const Icon(Icons.eco_outlined, color: ThimarTheme.emerald),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 3,
                                    left: 3,
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                                      child: const Icon(Icons.zoom_in, color: Colors.white, size: 13),
                                    ),
                                  ),
                                ],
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
                                      Text('${ar ? 'استشارة' : 'Case'} #$cid', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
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
                                              : isMine
                                                  ? (ar ? 'مقبولة لك' : 'Accepted')
                                                  : (ar ? 'مفتوحة' : 'Open'),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: status == 'closed' ? ThimarTheme.emeraldBright : ThimarTheme.gold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'AI: ${aiLabel.isNotEmpty ? ThimarApi.instance.displayLabel(aiLabel) : (ar ? 'غير محدد' : 'Unknown')}'
                                    '${aiConf > 0 ? ' (${(aiConf * 100).round()}%)' : ''}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                                    ),
                                  ),
                                  if (note.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: ar ? Alignment.centerLeft : Alignment.centerRight,
                          child: Text(
                            isMine
                                ? (ar ? 'افتح المحادثة والرد النهائي ←' : 'Open chat & verdict →')
                                : (ar ? 'عرض التفاصيل وطلب الاستلام ←' : 'Inspect & request claim →'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                            ),
                          ),
                        ),
                      ],
                    ),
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
