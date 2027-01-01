import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api.dart';
import '../theme.dart';

class ServicesScreen extends StatefulWidget {
  final int initialSection;
  const ServicesScreen({super.key, this.initialSection = 0});

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  static const List<String> _govs = [
    'القاهرة',
    'الجيزة',
    'البحيرة',
    'الغربية',
    'الدقهلية',
    'الشرقية',
    'المنوفية',
    'القليوبية',
    'كفر الشيخ',
    'الإسكندرية',
    'الإسماعيلية',
    'الفيوم',
    'بني سويف',
    'المنيا',
    'أسيوط',
    'سوهاج',
    'قنا',
    'الأقصر',
    'أسوان',
  ];

  static const List<Map<String, String>> _calendarData = [
    {'season': 'الشتوي', 'crop': 'القمح', 'plant': 'نوفمبر – ديسمبر', 'harvest': 'أبريل – مايو', 'tip': 'الري عند الحرث والمحاياه وطرد السنابل'},
    {'season': 'الشتوي', 'crop': 'الفول البلدي', 'plant': 'أكتوبر – نوفمبر', 'harvest': 'مارس – أبريل', 'tip': 'انتبه لمرض التبقع البني والهالوك'},
    {'season': 'الشتوي', 'crop': 'البرسيم المصري', 'plant': 'سبتمبر – أكتوبر', 'harvest': 'حشات متعددة حتى مايو', 'tip': 'مخصب طبيعي ممتاز للتربة بالنيتروجين'},
    {'season': 'الشتوي', 'crop': 'البصل الشتوي', 'plant': 'نوفمبر – ديسمبر', 'harvest': 'أبريل – مايو', 'tip': 'قلّل الري قبل الحصاد بأسبوعين لتحسين التخزين'},
    {'season': 'الشتوي', 'crop': 'البطاطس الشتوية', 'plant': 'سبتمبر – أكتوبر', 'harvest': 'ديسمبر – فبراير', 'tip': 'راقب الندوة المتأخرة في الطقس البارد الرطب'},
    {'season': 'الصيفي', 'crop': 'القطن', 'plant': 'مارس – أبريل', 'harvest': 'سبتمبر – أكتوبر', 'tip': 'التزم بجدول الري ومكافحة دودة ورق القطن'},
    {'season': 'الصيفي', 'crop': 'الأرز', 'plant': 'أبريل – مايو', 'harvest': 'أغسطس – سبتمبر', 'tip': 'اختر أصنافاً موفرة للمياه ومقاومة لللفحة'},
    {'season': 'الصيفي', 'crop': 'الذرة الشامية', 'plant': 'مايو – يونيو', 'harvest': 'سبتمبر – أكتوبر', 'tip': 'التسميد الآزوتي على دفعتين قبل وبعد الخف'},
    {'season': 'الصيفي', 'crop': 'الطماطم الصيفية', 'plant': 'فبراير – أبريل', 'harvest': 'مايو – أغسطس', 'tip': 'احمِ الشتلات من الذبابة البيضاء وفيروس التجعد'},
    {'season': 'النيلي', 'crop': 'الذرة النيلي', 'plant': 'يوليو – أغسطس', 'harvest': 'نوفمبر', 'tip': 'تجنب تأخير الزراعة لتفادي انخفاض الحرارة'},
    {'season': 'النيلي', 'crop': 'الفاصوليا النيلي', 'plant': 'أغسطس – سبتمبر', 'harvest': 'نوفمبر – ديسمبر', 'tip': 'الاعتدال في الري لتجنب أعفان الجذور'},
  ];

  late int _section;
  List<dynamic> _supplies = [];
  List<dynamic> _jobs = [];
  List<dynamic> _market = [];
  Map<String, dynamic>? _weather;
  String _selectedGov = 'البحيرة';
  String _supplyCat = 'all';
  String _supplyQuery = '';
  String _diseaseQuery = '';
  String _seasonFilter = 'الكل';
  bool _loadingLists = true;
  bool _loadingWeather = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _diseaseCtrl = TextEditingController();

  // Soil advisor state
  double _n = 70;
  double _p = 45;
  double _k = 45;
  double _temp = 26;
  double _hum = 62;
  double _ph = 6.8;
  double _rain = 120;
  bool _soilBusy = false;
  Map<String, dynamic>? _soilResult;

  final List<Map<String, dynamic>> _sections = const [
    {'label': 'الأسمدة والمنافذ', 'icon': Icons.storefront_rounded},
    {'label': 'مستشار التربة', 'icon': Icons.grass_rounded},
    {'label': 'الطقس الحي', 'icon': Icons.wb_sunny_rounded},
    {'label': 'التقويم الزراعي', 'icon': Icons.calendar_month_rounded},
    {'label': 'فرص العمل', 'icon': Icons.work_rounded},
    {'label': 'السوق', 'icon': Icons.shopping_bag_rounded},
    {'label': 'دليل الأمراض', 'icon': Icons.menu_book_rounded},
  ];

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection.clamp(0, _sections.length - 1);
    _loadAll();
    _loadWeather(_selectedGov);
  }

  @override
  void didUpdateWidget(covariant ServicesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      setState(() => _section = widget.initialSection.clamp(0, _sections.length - 1));
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _diseaseCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loadingLists = true);
    try {
      final res = await Future.wait([
        ThimarApi.instance.getSupplies(),
        ThimarApi.instance.getJobs(),
        ThimarApi.instance.getMarket(),
      ]);
      if (!mounted) return;
      setState(() {
        _supplies = res[0];
        _jobs = res[1];
        _market = res[2];
        _loadingLists = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingLists = false);
    }
  }

  Future<void> _loadWeather(String gov) async {
    setState(() => _loadingWeather = true);
    try {
      final w = await ThimarApi.instance.getWeather(gov);
      if (!mounted) return;
      setState(() {
        _weather = w;
        _loadingWeather = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingWeather = false);
    }
  }

  Future<void> _runSoil() async {
    setState(() => _soilBusy = true);
    try {
      final res = await ThimarApi.instance.recommendSoil(
        n: _n,
        p: _p,
        k: _k,
        temperature: _temp,
        humidity: _hum,
        ph: _ph,
        rainfall: _rain,
      );
      if (!mounted) return;
      setState(() => _soilResult = res);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحليل بيانات التربة حالياً، حاول مرة أخرى.')),
        );
      }
    } finally {
      if (mounted) setState(() => _soilBusy = false);
    }
  }

  String? _extractPhone(String text) {
    final m = RegExp(r'(0\d{8,10}|19\d{3})').firstMatch(text.replaceAll(RegExp(r'[\s\-]'), ''));
    return m?.group(0);
  }

  Future<void> _call(String raw) async {
    final phone = _extractPhone(raw);
    if (phone == null) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: Text(_sections[_section]['label'] as String)),
      body: Column(
        children: [
          Container(
            color: isDark ? ThimarTheme.surfaceDark : Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: List.generate(_sections.length, (i) {
                  final active = _section == i;
                  return Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        _sections[i]['icon'] as IconData,
                        size: 16,
                        color: active ? Colors.white : ThimarTheme.emerald,
                      ),
                      label: Text(_sections[i]['label'] as String),
                      selected: active,
                      selectedColor: ThimarTheme.emerald,
                      backgroundColor: isDark ? const Color(0xFF172720) : ThimarTheme.bgLight,
                      side: BorderSide(color: active ? ThimarTheme.emerald : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
                      labelStyle: TextStyle(
                        color: active ? Colors.white : null,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                      onSelected: (_) => setState(() => _section = i),
                    ),
                  );
                }),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: IndexedStack(
              index: _section,
              children: [
                _buildSuppliesTab(),
                _buildSoilTab(),
                _buildWeatherTab(),
                _buildCalendarTab(),
                _buildJobsTab(),
                _buildMarketTab(),
                _buildDiseaseGuideTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuppliesTab() {
    final q = _supplyQuery.trim().toLowerCase();
    final items = _supplies.where((item) {
      final m = item as Map<String, dynamic>;
      final cat = (m['category'] ?? '').toString();
      if (_supplyCat != 'all' && cat != _supplyCat) return false;
      if (q.isEmpty) return true;
      final hay = [m['name'], m['crop_hint'], m['governorate'], m['outlet_location'], m['notes']]
          .map((e) => (e ?? '').toString().toLowerCase())
          .join(' ');
      return hay.contains(q);
    }).toList();

    String catLabel(String c) {
      if (c == 'seed') return 'تقاوي';
      if (c == 'fertilizer') return 'أسمدة';
      if (c == 'outlet') return 'منافذ';
      return 'الكل';
    }

    Color catColor(String c) {
      if (c == 'seed') return ThimarTheme.emeraldBright;
      if (c == 'fertilizer') return ThimarTheme.gold;
      if (c == 'outlet') return ThimarTheme.info;
      return ThimarTheme.emerald;
    }

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _supplyQuery = v),
              decoration: InputDecoration(
                hintText: 'ابحث باسم الصنف، المحصول، أو المحافظة...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _supplyQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _supplyQuery = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: ['all', 'seed', 'fertilizer', 'outlet'].map((cat) {
                final selected = _supplyCat == cat;
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: Text(catLabel(cat)),
                    selected: selected,
                    selectedColor: ThimarTheme.emeraldSoft,
                    labelStyle: TextStyle(color: selected ? ThimarTheme.emerald : null, fontWeight: FontWeight.w700),
                    onSelected: (_) => setState(() => _supplyCat = cat),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: _loadingLists
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? const Center(child: Text('لا توجد عناصر مطابقة للبحث حالياً'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final m = items[idx] as Map<String, dynamic>;
                          final cat = (m['category'] ?? '').toString();
                          final loc = (m['outlet_location'] ?? '').toString();
                          final notes = (m['notes'] ?? '').toString();
                          final phone = _extractPhone('$loc $notes');
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      _pill(catLabel(cat), catColor(cat)),
                                      if ((m['governorate'] ?? '').toString().isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Text(m['governorate'].toString(), style: const TextStyle(fontSize: 12.5, color: ThimarTheme.mutedLight)),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text((m['name'] ?? '').toString(), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                                  if ((m['price_info'] ?? '').toString().isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(m['price_info'].toString(), style: const TextStyle(color: ThimarTheme.emeraldBright, fontWeight: FontWeight.w700)),
                                  ],
                                  if (loc.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.location_on_outlined, size: 17, color: ThimarTheme.emerald),
                                        const SizedBox(width: 4),
                                        Expanded(child: Text(loc, style: const TextStyle(fontSize: 13))),
                                      ],
                                    ),
                                  ],
                                  if (notes.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Text(notes, style: const TextStyle(fontSize: 12.5, color: ThimarTheme.mutedLight)),
                                  ],
                                  if (phone != null) ...[
                                    const SizedBox(height: 10),
                                    OutlinedButton.icon(
                                      onPressed: () => _call(phone),
                                      icon: const Icon(Icons.call, size: 18),
                                      label: Text('اتصال مباشر: $phone'),
                                      style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 42)),
                                    ),
                                  ],
                                ],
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

  Widget _buildSoilTab() {
    final recs = (_soilResult?['recommendations'] as List<dynamic>?) ??
        (_soilResult?['top_crops'] as List<dynamic>?) ??
        [];
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.science_outlined, color: ThimarTheme.emerald),
                    SizedBox(width: 8),
                    Text('تحليل خصائص التربة والمناخ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'حرّك المؤشرات حسب نتيجة تحليل تربتك واحصل على أنسب المحاصيل المقترحة.',
                  style: TextStyle(fontSize: 12.5, color: ThimarTheme.mutedLight),
                ),
                const SizedBox(height: 12),
                _slider('النيتروجين (N)', _n, 0, 140, (v) => setState(() => _n = v)),
                _slider('الفوسفور (P)', _p, 0, 145, (v) => setState(() => _p = v)),
                _slider('البوتاسيوم (K)', _k, 0, 205, (v) => setState(() => _k = v)),
                _slider('درجة الحموضة (pH)', _ph, 3.5, 9.5, (v) => setState(() => _ph = v), decimals: 1),
                _slider('درجة الحرارة (°م)', _temp, 8, 46, (v) => setState(() => _temp = v)),
                _slider('الرطوبة (%)', _hum, 15, 100, (v) => setState(() => _hum = v)),
                _slider('كمية المياه/المطر (مم)', _rain, 20, 300, (v) => setState(() => _rain = v)),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: _soilBusy ? null : _runSoil,
                  icon: _soilBusy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.grass_rounded),
                  label: Text(_soilBusy ? 'جاري التحليل...' : 'اقترح أنسب المحاصيل'),
                  style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                ),
              ],
            ),
          ),
        ),
        if (recs.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('أفضل المحاصيل المناسبة لتربتك', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          ...recs.take(5).map((r) {
            final m = r as Map<String, dynamic>;
            final name = (m['crop_ar'] ?? m['name_ar'] ?? m['crop'] ?? '').toString();
            final prob = ((m['probability'] ?? m['confidence'] ?? m['score'] ?? 0) as num).toDouble();
            final pct = prob <= 1.0 ? (prob * 100).round() : prob.round();
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: ThimarTheme.emeraldSoft,
                    child: Icon(Icons.eco_rounded, color: ThimarTheme.emerald),
                  ),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                  trailing: _pill('$pct%', ThimarTheme.emeraldBright),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _slider(String label, double val, double min, double max, ValueChanged<double> onChanged, {int decimals = 0}) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            Text(val.toStringAsFixed(decimals), style: const TextStyle(color: ThimarTheme.emerald, fontWeight: FontWeight.w800)),
          ],
        ),
        Slider(value: val.clamp(min, max), min: min, max: max, activeColor: ThimarTheme.emerald, onChanged: onChanged),
      ],
    );
  }

  Widget _buildWeatherTab() {
    final current = _weather?['current'] as Map<String, dynamic>?;
    final advice = _weather?['advice'] ?? _weather?['agricultural_advice'];
    final daily = (_weather?['daily'] as List<dynamic>?) ?? [];
    return RefreshIndicator(
      onRefresh: () => _loadWeather(_selectedGov),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          DropdownButtonFormField<String>(
            value: _selectedGov,
            decoration: const InputDecoration(labelText: 'اختر المحافظة', prefixIcon: Icon(Icons.place_outlined)),
            items: _govs.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() => _selectedGov = v);
              _loadWeather(v);
            },
          ),
          const SizedBox(height: 14),
          if (_loadingWeather)
            const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator()))
          else if (_weather == null)
            const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('تعذر تحميل بيانات الطقس حالياً، اسحب للتحديث.')))
          else ...[
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [ThimarTheme.emeraldDeep, ThimarTheme.emeraldBright],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_selectedGov, style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(
                          '${current?['temp_c'] ?? _weather?['temp_c'] ?? '--'}° م',
                          style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'الرطوبة: ${current?['humidity'] ?? _weather?['humidity'] ?? '--'}%  •  الرياح: ${current?['wind_kmh'] ?? _weather?['wind_kmh'] ?? '--'} كم/س',
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.wb_sunny_rounded, color: ThimarTheme.goldLight, size: 54),
                ],
              ),
            ),
            if (advice != null && advice.toString().trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                color: ThimarTheme.goldSoft,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.lightbulb_outline, color: ThimarTheme.gold),
                      const SizedBox(width: 10),
                      Expanded(child: Text(advice.toString(), style: const TextStyle(color: ThimarTheme.inkLight, fontSize: 13.5, height: 1.55))),
                    ],
                  ),
                ),
              ),
            ],
            if (daily.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('توقعات الأيام القادمة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              ...daily.take(5).map((d) {
                final dm = d as Map<String, dynamic>;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: const Icon(Icons.cloud_outlined, color: ThimarTheme.emerald),
                      title: Text((dm['date'] ?? dm['day'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                      trailing: Text(
                        '${dm['temp_max'] ?? dm['max'] ?? '--'}° / ${dm['temp_min'] ?? dm['min'] ?? '--'}°',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: ThimarTheme.emerald),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildCalendarTab() {
    final rows = _calendarData.where((r) => _seasonFilter == 'الكل' || r['season'] == _seasonFilter).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Row(
            children: ['الكل', 'الشتوي', 'الصيفي', 'النيلي'].map((s) {
              final sel = _seasonFilter == s;
              return Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ChoiceChip(
                  label: Text(s),
                  selected: sel,
                  selectedColor: ThimarTheme.emeraldSoft,
                  labelStyle: TextStyle(color: sel ? ThimarTheme.emerald : null, fontWeight: FontWeight.w700),
                  onSelected: (_) => setState(() => _seasonFilter = s),
                ),
              );
            }).toList(),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final r = rows[i];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(r['crop']!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          _pill('الموسم ${r['season']}', r['season'] == 'الشتوي' ? ThimarTheme.info : r['season'] == 'الصيفي' ? ThimarTheme.gold : ThimarTheme.emerald),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('الزراعة: ${r['plant']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      Text('الحصاد: ${r['harvest']}', style: const TextStyle(fontSize: 13, color: ThimarTheme.emeraldBright, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(r['tip']!, style: const TextStyle(fontSize: 12.5, color: ThimarTheme.mutedLight)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildJobsTab() {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: _loadingLists
          ? const Center(child: CircularProgressIndicator())
          : _jobs.isEmpty
              ? const Center(child: Text('لا توجد فرص عمل متاحة حالياً'))
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: _jobs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final m = _jobs[i] as Map<String, dynamic>;
                    final phone = _extractPhone((m['contact_phone'] ?? '').toString());
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text((m['title'] ?? '').toString(), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if ((m['governorate'] ?? '').toString().isNotEmpty) _pill(m['governorate'].toString(), ThimarTheme.info),
                                if ((m['daily_wage'] ?? '').toString().isNotEmpty) _pill(m['daily_wage'].toString(), ThimarTheme.gold),
                                if (m['workers_needed'] != null) _pill('مطلوب: ${m['workers_needed']}', ThimarTheme.emerald),
                              ],
                            ),
                            if ((m['notes'] ?? '').toString().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(m['notes'].toString(), style: const TextStyle(fontSize: 13, height: 1.5)),
                            ],
                            if (phone != null) ...[
                              const SizedBox(height: 10),
                              ElevatedButton.icon(
                                onPressed: () => _call(phone),
                                icon: const Icon(Icons.call, size: 18),
                                label: Text('تواصل هاتفياً: $phone'),
                                style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 44)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  Widget _buildMarketTab() {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: _loadingLists
          ? const Center(child: CircularProgressIndicator())
          : _market.isEmpty
              ? const Center(child: Text('لا توجد عروض في السوق حالياً'))
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: _market.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final m = _market[i] as Map<String, dynamic>;
                    final phone = _extractPhone((m['contact_phone'] ?? '').toString());
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(child: Text((m['crop'] ?? '').toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                                if ((m['price_text'] ?? '').toString().isNotEmpty)
                                  Text(m['price_text'].toString(), style: const TextStyle(color: ThimarTheme.emeraldBright, fontWeight: FontWeight.w800, fontSize: 14)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if ((m['quantity_text'] ?? '').toString().isNotEmpty) _pill(m['quantity_text'].toString(), ThimarTheme.emerald),
                                if ((m['governorate'] ?? '').toString().isNotEmpty) _pill(m['governorate'].toString(), ThimarTheme.info),
                              ],
                            ),
                            if ((m['notes'] ?? '').toString().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(m['notes'].toString(), style: const TextStyle(fontSize: 13, height: 1.5)),
                            ],
                            if (phone != null) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () => _call(phone),
                                icon: const Icon(Icons.call, size: 18),
                                label: Text('اتصال بالبائع: $phone'),
                                style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  Widget _buildDiseaseGuideTab() {
    final q = _diseaseQuery.trim().toLowerCase();
    final entries = ThimarApi.instance.labels.entries.where((e) {
      if (e.key == 'unknown') return false;
      final m = e.value is Map ? e.value as Map<String, dynamic> : <String, dynamic>{};
      final ar = (m['ar'] ?? '').toString();
      if (q.isEmpty) return true;
      return ar.toLowerCase().contains(q) || e.key.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: TextField(
            controller: _diseaseCtrl,
            onChanged: (v) => setState(() => _diseaseQuery = v),
            decoration: const InputDecoration(
              hintText: 'ابحث باسم المحصول أو المرض...',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? const Center(child: Text('لا توجد أمراض مطابقة حالياً'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
                  itemCount: entries.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final e = entries[i];
                    final m = e.value is Map ? e.value as Map<String, dynamic> : <String, dynamic>{};
                    final title = (m['ar'] ?? e.key).toString();
                    final sym = (m['symptoms_ar'] ?? '').toString();
                    return Card(
                      child: ExpansionTile(
                        leading: Icon(
                          e.key.contains('healthy') ? Icons.verified_rounded : Icons.eco_outlined,
                          color: e.key.contains('healthy') ? ThimarTheme.emeraldBright : ThimarTheme.gold,
                        ),
                        title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                        children: [
                          if (sym.isNotEmpty)
                            Text(sym, style: const TextStyle(fontSize: 13, height: 1.55))
                          else
                            const Text('حالة مدعومة داخل نموذج التشخيص في ثمار.', style: TextStyle(fontSize: 12.5, color: ThimarTheme.mutedLight)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
    );
  }
}
