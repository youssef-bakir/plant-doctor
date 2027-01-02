import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../helpers/ai_parse.dart';
import '../helpers/tr_maps.dart';
import '../services/api.dart';
import '../theme.dart';

class ConsultDetailScreen extends StatefulWidget {
  final Map<String, dynamic> initialCase;
  final bool isAr;
  final VoidCallback onChanged;
  const ConsultDetailScreen({
    super.key,
    required this.initialCase,
    required this.isAr,
    required this.onChanged,
  });

  @override
  State<ConsultDetailScreen> createState() => _ConsultDetailScreenState();
}

class _ConsultDetailScreenState extends State<ConsultDetailScreen> {
  final _picker = ImagePicker();
  final _msgCtrl = TextEditingController();
  final _reqMsgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  late Map<String, dynamic> _case;
  List<dynamic> _requests = [];
  List<dynamic> _messages = [];
  bool _loadingExtras = true;
  bool _sendingMsg = false;
  bool _busyAction = false;
  File? _pendingImage;

  int get _cid => (_case['id'] as num?)?.toInt() ?? 0;
  Map<String, dynamic>? get _me => ThimarApi.instance.currentUser;
  bool get _isEngineer => _me?['role'] == 'engineer';
  bool get _isFarmer => _me?['id'] != null && _me!['id'] == _case['farmer_id'];
  bool get _isAssignedEngineer => _me?['id'] != null && _case['engineer_id'] == _me!['id'];
  String get _status => (_case['status'] ?? 'open').toString();

  Map<String, dynamic> get _aiResult => extractAiResult(_case);

  @override
  void initState() {
    super.initState();
    _case = Map<String, dynamic>.from(widget.initialCase);
    _loadExtras();
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _reqMsgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExtras() async {
    setState(() => _loadingExtras = true);
    try {
      final futures = <Future<dynamic>>[ThimarApi.instance.getConsultRequests(_cid)];
      if (_isFarmer || _isAssignedEngineer) {
        futures.add(ThimarApi.instance.getConsultMessages(_cid));
      }
      final res = await Future.wait(futures);
      if (!mounted) return;
      setState(() {
        _requests = res[0] as List<dynamic>;
        if (res.length > 1) _messages = res[1] as List<dynamic>;
        _loadingExtras = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingExtras = false);
    }
  }

  void _zoomPhoto() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Image.network(
                ThimarApi.instance.consultImageUrl(_cid),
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

  Future<void> _sendClaimRequest() async {
    setState(() => _busyAction = true);
    final res = await ThimarApi.instance.requestClaimConsult(_cid, _reqMsgCtrl.text.trim());
    if (!mounted) return;
    setState(() => _busyAction = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['ok'] == true
            ? (widget.isAr ? 'تم إرسال طلب استلام الحالة للمزارع وبانتظار موافقته.' : 'Claim request sent to farmer.')
            : (widget.isAr ? 'تعذر إرسال الطلب (${res['error']}).' : 'Failed (${res['error']}).')),
      ),
    );
    if (res['ok'] == true) {
      _reqMsgCtrl.clear();
      _loadExtras();
      widget.onChanged();
    }
  }

  Future<void> _acceptRequest(int reqId) async {
    setState(() => _busyAction = true);
    final res = await ThimarApi.instance.acceptConsultRequest(_cid, reqId);
    if (!mounted) return;
    setState(() => _busyAction = false);
    if (res['ok'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'تم قبول المهندس! يمكنك الآن بدء المحادثة.' : 'Engineer accepted! You can now chat.')),
      );
      _case['status'] = 'claimed';
      _case['engineer_id'] = 1; // refreshed on parent
      widget.onChanged();
      await _loadExtras();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'تعذر قبول الطلب (${res['error']}).' : 'Failed (${res['error']}).')),
      );
    }
  }

  Future<void> _sendMessage() async {
    final txt = _msgCtrl.text.trim();
    if (txt.isEmpty && _pendingImage == null) return;
    setState(() => _sendingMsg = true);
    try {
      final res = await ThimarApi.instance.sendConsultMessageWithImage(_cid, txt, _pendingImage);
      if (!mounted) return;
      if (res['ok'] == true) {
        _msgCtrl.clear();
        setState(() => _pendingImage = null);
        await _loadExtras();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isAr ? 'تعذر إرسال الرسالة (${res['error']}).' : 'Failed (${res['error']}).')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingMsg = false);
    }
  }

  Future<void> _pickChatImage() async {
    final xf = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1024, imageQuality: 85);
    if (xf != null) setState(() => _pendingImage = File(xf.path));
  }

  Future<void> _submitVerdict() async {
    final keys = ThimarApi.instance.labels.keys.where((k) => k != 'unknown').toList()..sort();
    if (keys.isEmpty) return;
    final aiPred = (_aiResult['predicted_label'] ?? '').toString();
    String selected = keys.contains(aiPred) ? aiPred : keys.first;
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
                Text(widget.isAr ? 'إرسال التشخيص والرد النهائي' : 'Submit Final Verdict', style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selected,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: widget.isAr ? 'التشخيص المعتمد' : 'Verified Diagnosis'),
                  items: keys.map((k) => DropdownMenuItem(value: k, child: Text(ThimarApi.instance.displayLabel(k), overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: (v) {
                    if (v != null) setSheet(() => selected = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  maxLines: 4,
                  decoration: InputDecoration(labelText: widget.isAr ? 'خطة العلاج والتوصية التفصيلية' : 'Treatment & Care Recommendation'),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.verified_rounded),
                  label: Text(widget.isAr ? 'اعتماد وإغلاق الاستشارة' : 'Confirm & Close'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    final res = await ThimarApi.instance.submitVerdict(_cid, selected, noteCtrl.text.trim());
    if (!mounted) return;
    if (res['ok'] == true) {
      setState(() {
        _case['status'] = 'closed';
        _case['verdict_label'] = selected;
        _case['verdict_note'] = noteCtrl.text.trim();
      });
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'تم إرسال القرار النهائي للمزارع بنجاح!' : 'Final verdict submitted!')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'تعذر الإرسال (${res['error']}).' : 'Failed (${res['error']}).')),
      );
    }
  }

  Future<void> _rateEngineer() async {
    int stars = 5;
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
                Text(widget.isAr ? 'تقييم المهندس الزراعي' : 'Rate Engineer', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final filled = i < stars;
                    return IconButton(
                      onPressed: () => setSheet(() => stars = i + 1),
                      icon: Icon(filled ? Icons.star_rounded : Icons.star_outline_rounded, size: 36, color: ThimarTheme.goldLight),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(labelText: widget.isAr ? 'ملاحظة عن تجربتك (اختياري)' : 'Feedback (optional)'),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(widget.isAr ? 'إرسال التقييم' : 'Submit Rating'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    final res = await ThimarApi.instance.rateConsult(_cid, stars, noteCtrl.text.trim());
    if (!mounted) return;
    if (res['ok'] == true) {
      setState(() {
        _case['rating'] = stars;
        _case['rating_note'] = noteCtrl.text.trim();
      });
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'شكراً لك! تم حفظ تقييمك.' : 'Rating saved!')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'تعذر حفظ التقييم (${res['error']}).' : 'Failed.')),
      );
    }
  }

  Future<void> _deleteCase() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.isAr ? 'حذف الاستشارة' : 'Delete Case'),
        content: Text(widget.isAr ? 'هل تريد حذف الاستشارة وصورتها نهائياً؟' : 'Delete this consultation permanently?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(widget.isAr ? 'إلغاء' : 'Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: ThimarTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(widget.isAr ? 'حذف' : 'Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final deleted = await ThimarApi.instance.deleteConsult(_cid);
    if (!mounted) return;
    if (deleted) {
      widget.onChanged();
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isAr;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ai = _aiResult;
    final aiLabel = extractPredictedLabel(ai);
    final aiConf = extractConfidence(ai);
    final aiTop3 = extractAiTopK(ai);
    final aiStatus = (ai['status'] ?? 'ok').toString();
    final note = (_case['farmer_note'] ?? '').toString();
    final verdict = (_case['verdict_label'] ?? '').toString();
    final verdictNote = (_case['verdict_note'] ?? '').toString();
    final alreadyRequestedByMe = _isEngineer && _requests.any((r) => r['engineer_id'] == _me?['id']);
    final canDelete = _isFarmer && _status == 'open' && _case['engineer_id'] == null;

    return Scaffold(
      appBar: AppBar(
        title: Text('${ar ? 'تفاصيل الاستشارة' : 'Case'} #$_cid'),
        actions: [
          IconButton(onPressed: _loadExtras, icon: const Icon(Icons.refresh_rounded)),
          if (canDelete)
            IconButton(onPressed: _deleteCase, icon: const Icon(Icons.delete_outline_rounded)),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scrollCtrl,
              padding: const EdgeInsets.all(14),
              children: [
                // Zoomable leaf image
                GestureDetector(
                  onTap: _zoomPhoto,
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.network(
                          ThimarApi.instance.consultImageUrl(_cid),
                          headers: ThimarApi.instance.authHeaders,
                          height: 220,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            height: 200,
                            color: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft,
                            child: const Center(child: Icon(Icons.eco_outlined, size: 48)),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.zoom_in_rounded, color: Colors.white, size: 16),
                              const SizedBox(width: 4),
                              Text(ar ? 'اضغط للتكبير' : 'Tap to zoom', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Full AI Analysis Card (visible to BOTH Farmer and Engineer!)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.biotech_rounded, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                                const SizedBox(width: 6),
                                Text(ar ? 'تحليل الذكاء الاصطناعي' : 'AI Analysis', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: _status == 'closed'
                                    ? (isDark ? const Color(0xFF1A3A2D) : ThimarTheme.emeraldSoft)
                                    : (isDark ? const Color(0xFF382C13) : ThimarTheme.goldSoft),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _status == 'closed'
                                    ? (ar ? 'مكتملة' : 'Closed')
                                    : _status == 'claimed'
                                        ? (ar ? 'قيد المراجعة' : 'Claimed')
                                        : (ar ? 'بانتظار مهندس' : 'Open'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: _status == 'closed' ? ThimarTheme.emeraldBright : ThimarTheme.gold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          aiLabel.isNotEmpty
                              ? ThimarApi.instance.displayLabel(aiLabel)
                              : (ar ? 'غير محدد' : 'Unknown'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        if (aiConf > 0) ...[
                          const SizedBox(height: 6),
                          Text(
                            '${ar ? 'نسبة الثقة المبدئية' : 'Confidence'}: ${(aiConf * 100).round()}%  •  ${ar ? 'الحالة' : 'Status'}: $aiStatus',
                            style: TextStyle(fontSize: 12.5, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: aiConf,
                              minHeight: 7,
                              backgroundColor: isDark ? ThimarTheme.borderDark : ThimarTheme.emeraldSoft,
                              valueColor: const AlwaysStoppedAnimation<Color>(ThimarTheme.emeraldBright),
                            ),
                          ),
                        ],
                        if (aiTop3.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(ar ? 'أقرب الاحتمالات:' : 'Top candidates:', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          ...aiTop3.take(3).map((item) {
                            final m = item is Map ? item : <String, dynamic>{};
                            final lbl = (m['label'] ?? m['class'] ?? m['name'] ?? '').toString();
                            final p = ((m['prob'] ?? m['probability'] ?? m['confidence'] ?? 0) as num).toDouble();
                            final pct = p <= 1 ? (p * 100).round() : p.round();
                            return Text(
                              '• ${ThimarApi.instance.displayLabel(lbl)} ($pct%)',
                              style: const TextStyle(fontSize: 12.5, height: 1.45),
                            );
                          }),
                        ],
                        if (note.isNotEmpty) ...[
                          const Divider(height: 18),
                          Text(ar ? 'ملاحظة المزارع:' : 'Farmer note:', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 3),
                          Text(note, style: const TextStyle(fontSize: 13.5, height: 1.5)),
                        ],
                      ],
                    ),
                  ),
                ),

                // Final Verdict Card
                if (verdict.isNotEmpty || verdictNote.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Card(
                    color: isDark ? const Color(0xFF173127) : ThimarTheme.emeraldSoft,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.verified_rounded, color: ThimarTheme.emeraldBright),
                              const SizedBox(width: 6),
                              Text(ar ? 'التشخيص النهائي للمهندس' : 'Verified Engineer Verdict', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (verdict.isNotEmpty)
                            Text(ThimarApi.instance.displayLabel(verdict), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                          if (verdictNote.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(verdictNote, style: const TextStyle(fontSize: 13.5, height: 1.55)),
                          ],
                          if (_isFarmer && _status == 'closed' && _case['rating'] == null) ...[
                            const SizedBox(height: 10),
                            ElevatedButton.icon(
                              onPressed: _rateEngineer,
                              icon: const Icon(Icons.star_rounded),
                              label: Text(ar ? 'قيّم المهندس الآن' : 'Rate Engineer'),
                            ),
                          ] else if (_case['rating'] != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: List.generate(
                                5,
                                (i) => Icon(
                                  i < ((_case['rating'] as num).toInt()) ? Icons.star_rounded : Icons.star_outline_rounded,
                                  color: ThimarTheme.goldLight,
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],

                // ENGINEER: Open case → ONLY allow Request Claim (NO Verdict until Farmer approves!)
                if (_isEngineer && _status == 'open' && !_isAssignedEngineer) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            alreadyRequestedByMe
                                ? (ar ? 'تم إرسال طلب استلام للمزارع ✓' : 'Claim Request Sent ✓')
                                : (ar ? 'طلب استلام الحالة من المزارع' : 'Request to Claim This Case'),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            alreadyRequestedByMe
                                ? (ar ? 'بانتظار موافقة المزارع قبل فتح المحادثة وإرسال القرار النهائي.' : 'Waiting for farmer approval before chatting or submitting verdict.')
                                : (ar ? 'لن تُفتح المحادثة أو الرد النهائي إلا بعد موافقة المزارع على طلبك.' : 'Chat and verdict unlock only after farmer approval.'),
                            style: TextStyle(fontSize: 12.5, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight),
                          ),
                          if (!alreadyRequestedByMe) ...[
                            const SizedBox(height: 10),
                            TextField(
                              controller: _reqMsgCtrl,
                              maxLines: 2,
                              decoration: InputDecoration(
                                labelText: ar ? 'رسالة تعريفية قصيرة للمزارع (اختياري)' : 'Short intro message (optional)',
                              ),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton.icon(
                              onPressed: _busyAction ? null : _sendClaimRequest,
                              icon: const Icon(Icons.pan_tool_alt_outlined),
                              label: Text(ar ? 'إرسال طلب استلام للمزارع' : 'Send Claim Request'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],

                // FARMER: Open case → Show incoming Engineer requests & Accept button!
                if (_isFarmer && _status == 'open') ...[
                  const SizedBox(height: 12),
                  Text(ar ? 'طلبات المهندسين لمراجعة حالتك (${_requests.length})' : 'Engineer Requests (${_requests.length})', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (_loadingExtras)
                    const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                  else if (_requests.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(ar ? 'لا توجد طلبات من مهندسين بعد. سيصلك إشعار فور تقدم أحد المهندسين.' : 'No engineer requests yet. You will be notified soon.'),
                      ),
                    )
                  else
                    ..._requests.map((r) {
                      final rm = r as Map<String, dynamic>;
                      final reqId = (rm['id'] as num).toInt();
                      final engName = (rm['engineer_full_name'] ?? rm['engineer_username'] ?? '').toString();
                      final spec = ThimarTr.specName((rm['engineer_specialty'] ?? '').toString(), isAr: ar);
                      final gov = ThimarTr.govName((rm['engineer_governorate'] ?? '').toString(), isAr: ar);
                      final msg = (rm['message'] ?? '').toString();
                      final avg = rm['engineer_avg_rating'];
                      final engAvatar = (rm['engineer_avatar'] ?? '').toString();
                      final engBio = (rm['engineer_bio'] ?? '').toString();
                      final engCount = (rm['engineer_rating_count'] as num?)?.toInt() ?? 0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      radius: 26,
                                      backgroundColor: ThimarTheme.emeraldSoft,
                                      backgroundImage: engAvatar.isNotEmpty
                                          ? NetworkImage(
                                              ThimarApi.instance.avatarUrl(engAvatar),
                                              headers: ThimarApi.instance.authHeaders,
                                            )
                                          : null,
                                      child: engAvatar.isEmpty
                                          ? const Icon(Icons.engineering_rounded, color: ThimarTheme.emerald, size: 26)
                                          : null,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(engName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                                          const SizedBox(height: 2),
                                          Text(
                                            '$spec${gov.isNotEmpty ? ' • $gov' : ''}',
                                            style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                                          ),
                                          if (avg != null)
                                            Text(
                                              '⭐ $avg${engCount > 0 ? ' ($engCount ${ar ? 'تقييم' : 'reviews'})' : ''}',
                                              style: TextStyle(fontSize: 12, color: isDark ? ThimarTheme.goldLight : ThimarTheme.gold, fontWeight: FontWeight.w700),
                                            ),
                                          if (engBio.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              engBio,
                                              style: TextStyle(fontSize: 12.2, height: 1.4, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (msg.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.bgLight,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '«$msg»',
                                      style: const TextStyle(fontSize: 13, height: 1.4),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                ElevatedButton.icon(
                                  onPressed: _busyAction ? null : () => _acceptRequest(reqId),
                                  icon: const Icon(Icons.check_circle_outline_rounded),
                                  label: Text(ar ? 'قبول هذا المهندس وبدء المحادثة' : 'Accept Engineer & Start Chat'),
                                  style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 44)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                ],

                // Assigned Engineer Verdict Action (ONLY after farmer accepted!)
                if (_isAssignedEngineer && _status == 'claimed') ...[
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _submitVerdict,
                    icon: const Icon(Icons.verified_rounded),
                    label: Text(ar ? 'إرسال التشخيص النهائي وإغلاق الاستشارة' : 'Submit Final Verdict & Close'),
                    style: ElevatedButton.styleFrom(backgroundColor: ThimarTheme.gold, foregroundColor: Colors.white),
                  ),
                ],

                // Live Chat between Farmer & Accepted Engineer
                if (_isAssignedEngineer || (_isFarmer && _case['engineer_id'] != null)) ...[
                  const SizedBox(height: 16),
                  Text(ar ? 'المحادثة المباشرة' : 'Direct Chat', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (_messages.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(ar ? 'لا توجد رسائل بعد — ابدأ المحادثة أدناه.' : 'No messages yet.'),
                      ),
                    )
                  else
                    ..._messages.map((m) {
                      final mm = m as Map<String, dynamic>;
                      final mine = mm['sender_id'] == _me?['id'];
                      final txt = (mm['text'] ?? '').toString();
                      final imgs = (mm['images'] as List<dynamic>?) ?? [];
                      return Align(
                        alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                          decoration: BoxDecoration(
                            color: mine
                                ? ThimarTheme.emerald
                                : (isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!mine)
                                Text(
                                  '${mm['sender_username'] ?? ''} • ${mm['sender_role'] == 'engineer' ? (ar ? 'مهندس' : 'Eng') : (ar ? 'مزارع' : 'Farmer')}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                                  ),
                                ),
                              if (txt.isNotEmpty)
                                Text(
                                  txt,
                                  style: TextStyle(color: mine ? Colors.white : (isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight), fontSize: 13.8),
                                ),
                              ...imgs.map((img) => Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.network(
                                        ThimarApi.instance.chatImageUrl(_cid, img.toString()),
                                        headers: ThimarApi.instance.authHeaders,
                                        width: 180,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  )),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ],
            ),
          ),

          // Chat composer bar (ONLY when Farmer + Assigned Engineer are connected!)
          if ((_isAssignedEngineer || (_isFarmer && _case['engineer_id'] != null)) && _status != 'closed')
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                decoration: BoxDecoration(
                  color: isDark ? ThimarTheme.surfaceDark : Colors.white,
                  border: Border(top: BorderSide(color: isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_pendingImage != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(_pendingImage!, width: 48, height: 48, fit: BoxFit.cover),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(ar ? 'صورة مرفقة جاهزة للإرسال' : 'Photo attached')),
                            IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _pendingImage = null)),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        IconButton(
                          tooltip: ar ? 'إرفاق صورة' : 'Attach photo',
                          onPressed: _pickChatImage,
                          icon: Icon(Icons.image_outlined, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _msgCtrl,
                            decoration: InputDecoration(hintText: ar ? 'اكتب رسالتك...' : 'Type a message...'),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filled(
                          onPressed: _sendingMsg ? null : _sendMessage,
                          icon: _sendingMsg
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.send_rounded),
                          style: IconButton.styleFrom(backgroundColor: ThimarTheme.emerald, foregroundColor: Colors.white),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
