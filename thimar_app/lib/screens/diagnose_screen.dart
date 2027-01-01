import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api.dart';
import '../theme.dart';

class DiagnoseScreen extends StatefulWidget {
  const DiagnoseScreen({super.key});

  @override
  State<DiagnoseScreen> createState() => _DiagnoseScreenState();
}

class _DiagnoseScreenState extends State<DiagnoseScreen> {
  final ImagePicker _picker = ImagePicker();
  final AudioPlayer _player = AudioPlayer();
  File? _image;
  bool _loading = false;
  bool _speaking = false;
  Map<String, dynamic>? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _speaking = false);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final xf = await _picker.pickImage(source: source, maxWidth: 1024, imageQuality: 88);
      if (xf == null) return;
      await _player.stop();
      setState(() {
        _image = File(xf.path);
        _result = null;
        _error = null;
        _speaking = false;
      });
    } catch (_) {
      setState(() => _error = 'تعذر فتح الكاميرا أو المعرض. تأكد من صلاحيات التطبيق.');
    }
  }

  Future<void> _runDiagnosis() async {
    if (_image == null || _loading) return;
    await _player.stop();
    setState(() {
      _loading = true;
      _error = null;
      _speaking = false;
    });
    try {
      final res = await ThimarApi.instance.diagnose(_image!);
      if (!mounted) return;
      setState(() => _result = res);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر الاتصال بالسيرفر، تأكد من الإنترنت وجرب مرة تانية.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _buildSpeechScript() {
    final res = _result;
    if (res == null) return '';
    final status = res['status']?.toString() ?? '';
    final code = res['predicted_label']?.toString() ?? 'unknown';
    if (status == 'blurry') return 'الصورة مهزوزة أو غير واضحة، صوّر الورقة مرة تانية في إضاءة جيدة.';
    if (status == 'too_small') return 'الصورة صغيرة جداً، قرّب الكاميرا من الورقة شوية.';
    if (status == 'unknown' || code == 'unknown') {
      return 'أهلاً بحضرتك في ثمار. الصورة غير واضحة كفاية أو خارج المحاصيل المدعومة حالياً. صوّر الورقة من قريب أو ابعتها لمهندس زراعي معتمد.';
    }
    final info = (ThimarApi.instance.labels[code] as Map<String, dynamic>?) ?? {};
    final full = ThimarApi.instance.displayLabel(code);
    final symptoms = (info['symptoms_ar'] ?? '').toString().trim();
    final prevention = (info['prevention_ar'] ?? info['cultural_ar'] ?? '').toString().trim();
    final isHealthy = code.endsWith('___healthy') || code.endsWith('___healthy_plant');
    final isViral = info['is_viral'] == true;
    final lines = <String>['أهلاً بحضرتك في ثمار.'];
    if (isHealthy) {
      lines.add('خبر حلو! حسب الصورة، $full باين إنها سليمة.');
      if (prevention.isNotEmpty) lines.add('عشان تحافظ عليها: $prevention');
      return lines.join(' ');
    }
    lines.add('حسب الصورة، الأقرب للعلامات الظاهرة هو $full.');
    if (symptoms.isNotEmpty) lines.add('الأعراض الواضحة: $symptoms');
    if (prevention.isNotEmpty) lines.add('خطة الوقاية والرعاية: $prevention');
    final aiList = (info['active_ingredients'] as List<dynamic>?) ?? [];
    final canChem = res['show_pesticide'] == true && aiList.isNotEmpty;
    if (isViral) {
      lines.add('الإصابة فيروسية، مافيش مبيد كيميائي بيعالجها. أهم حاجة تشيل النباتات المصابة وتكافح الحشرات الناقلة.');
    } else if (canChem) {
      final names = aiList.map((e) {
        final m = e as Map<String, dynamic>;
        final tr = (m['trade_names_ar'] ?? '').toString();
        final nm = (m['name_ar'] ?? m['name_en'] ?? '').toString();
        return tr.isNotEmpty ? '$tr بالمادة الفعالة $nm' : nm;
      }).where((s) => s.isNotEmpty).join('، أو ');
      if (names.isNotEmpty) {
        lines.add('أمثلة المبيدات المعروفة: $names. والتزم دائماً بجرعة الملصق وفترة الأمان.');
      }
    } else {
      lines.add('بالنسبة للعلاج الكيميائي، الأفضل تسأل مهندس زراعي معتمد قبل أي رش.');
    }
    return lines.join(' ');
  }

  Future<void> _toggleSpeak() async {
    if (_speaking) {
      await _player.stop();
      setState(() => _speaking = false);
      return;
    }
    final text = _buildSpeechScript();
    if (text.isEmpty) return;
    setState(() => _speaking = true);
    try {
      await _player.play(UrlSource(ThimarApi.instance.ttsUrl(text)));
    } catch (_) {
      if (mounted) {
        setState(() => _speaking = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تشغيل الصوت حالياً، جرب مرة تانية.')),
        );
      }
    }
  }

  Future<void> _sendToEngineer() async {
    if (_image == null || _result == null) return;
    if (ThimarApi.instance.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل دخولك أولاً من تبويب «حسابي» لإرسال استشارة لمهندس.')),
      );
      return;
    }
    final noteCtrl = TextEditingController();
    final send = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('إرسال استشارة لمهندس زراعي', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ThimarTheme.goldSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ThimarTheme.goldLight),
              ),
              child: const Text(
                'الاستشارة مجانية لفترة محدودة حالياً، وبعد كده هتكون برسوم للمهندس.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF5D3D07), fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'ملاحظة للمهندس (اختياري)'),
            ),
            const SizedBox(height: 8),
            const Text(
              'بإرسال الاستشارة بتوافق على مشاركة الصورة مع مهندسي ثمار المعتمدين فقط.',
              style: TextStyle(fontSize: 11.5, color: ThimarTheme.mutedLight),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.send_rounded, size: 19),
              label: const Text('إرسال الاستشارة الآن'),
            ),
          ],
        ),
      ),
    );
    if (send != true) return;
    final ok = await ThimarApi.instance.submitConsult(_image!, _result!, noteCtrl.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'تم إرسال الاستشارة بنجاح! تابعها من تبويب «حسابي».' : 'تعذر إرسال الاستشارة.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('تشخيص أمراض النبات'),
        actions: [
          if (_image != null)
            IconButton(
              tooltip: 'صورة جديدة',
              onPressed: () async {
                await _player.stop();
                setState(() {
                  _image = null;
                  _result = null;
                  _error = null;
                  _speaking = false;
                });
              },
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          // 3-step visual photography guide
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.tips_and_updates_rounded, color: ThimarTheme.gold, size: 20),
                      SizedBox(width: 7),
                      Text('إرشادات لأدق تشخيص', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _guidePill(Icons.eco_rounded, 'صوّر الورقة\nفقط', isDark),
                      const SizedBox(width: 8),
                      _guidePill(Icons.wb_sunny_outlined, 'إضاءة نهار\nواضحة', isDark),
                      const SizedBox(width: 8),
                      _guidePill(Icons.center_focus_strong, 'بدون اهتزاز\nومن قريب', isDark),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Upload / Preview card
          if (_image == null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
              decoration: BoxDecoration(
                color: isDark ? ThimarTheme.surfaceDark : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: ThimarTheme.emeraldBright.withValues(alpha: 0.4),
                  width: 1.5,
                ),
              ),
              child: Column(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF173127) : ThimarTheme.emeraldSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.document_scanner_rounded, size: 34, color: ThimarTheme.emerald),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'التقط أو ارفع صورة ورقة النبات',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'يدعم أكثر من 90 مرض وحالة لأشهر المحاصيل المصرية',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: isDark ? Colors.white60 : ThimarTheme.mutedLight),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _pick(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_rounded),
                          label: const Text('الكاميرا'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pick(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_rounded),
                          label: const Text('المعرض'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else ...[
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.file(_image!, height: 260, width: double.infinity, fit: BoxFit.cover),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  child: Material(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _pick(ImageSource.camera),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.camera_alt, color: Colors.white, size: 16),
                            SizedBox(width: 4),
                            Text('تغيير', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _loading ? null : _runDiagnosis,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.biotech_rounded),
              label: Text(_loading ? 'جاري فحص الورقة...' : 'ابدأ التشخيص الآن'),
            ),
          ],

          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ThimarTheme.dangerSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ThimarTheme.danger.withValues(alpha: 0.3)),
              ),
              child: Text(_error!, style: const TextStyle(color: ThimarTheme.danger, fontWeight: FontWeight.w700)),
            ),
          ],

          if (_result != null) ...[
            const SizedBox(height: 16),
            _buildResultView(_result!),
          ],
        ],
      ),
    );
  }

  Widget _guidePill(IconData icon, String text, bool isDark) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF172720) : ThimarTheme.bgLight,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: ThimarTheme.emeraldBright, size: 22),
            const SizedBox(height: 4),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultView(Map<String, dynamic> res) {
    final status = res['status']?.toString() ?? 'ok';
    final code = res['predicted_label']?.toString() ?? 'unknown';
    final label = ThimarApi.instance.displayLabel(code);
    final info = (ThimarApi.instance.labels[code] as Map<String, dynamic>?) ?? {};
    final symptoms = (info['symptoms_ar'] ?? '').toString().trim();
    final prevention = (info['prevention_ar'] ?? info['cultural_ar'] ?? '').toString().trim();
    final aiList = (info['active_ingredients'] as List<dynamic>?) ?? [];
    final canChem = res['show_pesticide'] == true && aiList.isNotEmpty;
    final conf = ((res['confidence'] as num?)?.toDouble() ?? 0).clamp(0.0, 1.0);
    final isWarn = status != 'ok' || code == 'unknown';

    final statusTitle = status == 'blurry'
        ? 'الصورة غير واضحة — أعد التصوير'
        : status == 'too_small'
            ? 'الصورة صغيرة جداً — قرّب الكاميرا'
            : status == 'unknown' || code == 'unknown'
                ? 'لم نتعرف على نبات مدعوم'
                : status == 'uncertain_healthy'
                    ? 'غير مؤكد — يُفضّل سؤال مهندس'
                    : label;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isWarn ? ThimarTheme.goldSoft : ThimarTheme.emeraldSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isWarn ? Icons.warning_amber_rounded : Icons.verified_rounded,
                        color: isWarn ? ThimarTheme.gold : ThimarTheme.emerald,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isWarn ? 'تنبيه من الفحص' : 'النتيجة المبدئية',
                            style: const TextStyle(fontSize: 11.5, color: ThimarTheme.mutedLight, fontWeight: FontWeight.w600),
                          ),
                          Text(statusTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ],
                ),
                if (status == 'ok' && code != 'unknown') ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('نسبة التطابق', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      Text(
                        '${(conf * 100).round()}%',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF7BE0B5)
                              : ThimarTheme.emerald,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: conf,
                      minHeight: 8,
                      backgroundColor: Theme.of(context).brightness == Brightness.dark
                          ? ThimarTheme.borderDark
                          : ThimarTheme.emeraldSoft,
                      valueColor: const AlwaysStoppedAnimation<Color>(ThimarTheme.emeraldBright),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _toggleSpeak,
                  icon: Icon(_speaking ? Icons.stop_circle_rounded : Icons.volume_up_rounded),
                  label: Text(_speaking ? 'إيقاف الشرح الصوتي' : 'استمع للخطة كاملة (صوت مصري)'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _speaking ? ThimarTheme.danger : ThimarTheme.emerald,
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _sendToEngineer,
                  icon: const Icon(Icons.support_agent_rounded),
                  label: const Text('اسأل مهندس زراعي (مجاني مؤقتاً)'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 46)),
                ),
              ],
            ),
          ),
        ),
        if (symptoms.isNotEmpty) ...[
          const SizedBox(height: 10),
          _planCard(Icons.visibility_rounded, '1. الأعراض المميزة', symptoms, ThimarTheme.info),
        ],
        if (prevention.isNotEmpty) ...[
          const SizedBox(height: 10),
          _planCard(Icons.shield_rounded, '2. الوقاية والرعاية اليومية', prevention, ThimarTheme.emerald),
        ],
        if (status == 'ok' && code != 'unknown' && !code.endsWith('___healthy') && !code.endsWith('___healthy_plant')) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.science_rounded, color: ThimarTheme.gold, size: 21),
                      SizedBox(width: 7),
                      Text('3. المعاملة المرجعية والعلاج', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (info['is_viral'] == true)
                    const Text(
                      'إصابة فيروسية لا يُجدي معها رش مبيد كيميائي علاجي — ركّز على الوقاية وإزالة النباتات المصابة ومكافحة الحشرات الناقلة.',
                      style: TextStyle(height: 1.55),
                    )
                  else if (canChem)
                    ...aiList.map((e) {
                      final m = e as Map<String, dynamic>;
                      final trade = (m['trade_names_ar'] ?? '').toString();
                      final active = (m['name_ar'] ?? m['name_en'] ?? '').toString();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '• ${trade.isNotEmpty ? '$trade — ' : ''}$active',
                          style: const TextStyle(fontWeight: FontWeight.w700, height: 1.45),
                        ),
                      );
                    })
                  else
                    const Text(
                      'لا تتوفر توصية رش كيميائي تلقائية لهذه الحالة — التزم بالرعاية الوقائية أو استشر مهندساً زراعياً معتمداً.',
                      style: TextStyle(height: 1.55),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _planCard(IconData icon, String title, String text, Color accent) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: accent, size: 21),
                const SizedBox(width: 7),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ],
            ),
            const SizedBox(height: 8),
            Text(text, style: const TextStyle(fontSize: 13.5, height: 1.65)),
          ],
        ),
      ),
    );
  }
}
