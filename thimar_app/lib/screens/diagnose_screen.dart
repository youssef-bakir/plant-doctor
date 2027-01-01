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
      setState(() => _error = 'تعذر فتح الكاميرا أو المعرض. تأكد من الصلاحيات.');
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
      if (mounted) setState(() => _error = 'تعذر الاتصال بالسيرفر، تأكد من الإنترنت وجرب تاني.');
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
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إرسال استشارة لمهندس'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ThimarTheme.goldSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'استشارة المهندس مجانية لفترة محدودة حالياً، وبعد كده هتكون برسوم للمهندس.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF6B4706), fontWeight: FontWeight.w600),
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
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إرسال الآن')),
        ],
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // Photo guide card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.lightbulb_rounded, color: ThimarTheme.gold, size: 20),
                    SizedBox(width: 6),
                    Text('إرشادات قبل التصوير', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  '• صوّر الورقة نفسها من قريب (مش الثمرة أو الشجرة كلها).\n• استخدم إضاءة نهار واضحة وخلفية هادية وبدون اهتزاز.',
                  style: TextStyle(fontSize: 13, height: 1.55),
                ),
                const SizedBox(height: 12),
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
          ),
        ),
        const SizedBox(height: 14),

        if (_image != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(_image!, height: 240, width: double.infinity, fit: BoxFit.cover),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _loading ? null : _runDiagnosis,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.search_rounded),
              label: Text(_loading ? 'جاري فحص الورقة...' : 'ابدأ التشخيص الآن'),
            ),
          ),
        ],

        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ThimarTheme.dangerSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(_error!, style: const TextStyle(color: ThimarTheme.danger, fontWeight: FontWeight.w600)),
          ),
        ],

        if (_result != null) ...[
          const SizedBox(height: 16),
          _buildResultView(_result!),
        ],
      ],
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
    final conf = ((res['confidence'] as num?)?.toDouble() ?? 0) * 100;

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
                    Icon(
                      isWarn ? Icons.warning_amber_rounded : Icons.verified_rounded,
                      color: isWarn ? ThimarTheme.gold : ThimarTheme.emerald,
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        statusTitle,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                if (status == 'ok' && code != 'unknown') ...[
                  const SizedBox(height: 6),
                  Text('نسبة التطابق المبدئي: ${conf.round()}%', style: const TextStyle(color: ThimarTheme.mutedLight, fontSize: 13)),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _toggleSpeak,
                        icon: Icon(_speaking ? Icons.stop_rounded : Icons.volume_up_rounded),
                        label: Text(_speaking ? 'إيقاف الصوت' : 'استمع للخطة الكاملة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _sendToEngineer,
                    icon: const Icon(Icons.support_agent_rounded),
                    label: const Text('اسأل مهندس زراعي (مجاني مؤقتاً)'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (symptoms.isNotEmpty) ...[
          const SizedBox(height: 10),
          _planCard(Icons.visibility_rounded, '1. الأعراض المميزة', symptoms),
        ],
        if (prevention.isNotEmpty) ...[
          const SizedBox(height: 10),
          _planCard(Icons.shield_rounded, '2. الوقاية والرعاية اليومية', prevention),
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
                      Icon(Icons.science_rounded, color: ThimarTheme.emerald, size: 20),
                      SizedBox(width: 6),
                      Text('3. المعاملة المرجعية والعلاج', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (info['is_viral'] == true)
                    const Text('إصابة لا يُجدي معها رش مبيد كيميائي علاجي — ركّز على الوقاية وإزالة الأجزاء المصابة ومكافحة الحشرات الناقلة.')
                  else if (canChem)
                    ...aiList.map((e) {
                      final m = e as Map<String, dynamic>;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '• ${(m['trade_names_ar'] ?? '').toString().isNotEmpty ? '${m['trade_names_ar']} — ' : ''}${m['name_ar'] ?? m['name_en'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w600, height: 1.4),
                        ),
                      );
                    })
                  else
                    const Text('لا تتوفر توصية رش كيميائي تلقائية لهذه الحالة — التزم بالرعاية الوقائية أو استشر مهندساً زراعياً معتمداً.'),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _planCard(IconData icon, String title, String text) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: ThimarTheme.emerald, size: 20),
                const SizedBox(width: 6),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              ],
            ),
            const SizedBox(height: 8),
            Text(text, style: const TextStyle(fontSize: 13.5, height: 1.6)),
          ],
        ),
      ),
    );
  }
}
