import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api.dart';
import '../theme.dart';

class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key});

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

  List<dynamic> _supplies = [];
  List<dynamic> _jobs = [];
  List<dynamic> _market = [];
  Map<String, dynamic>? _weather;
  String _selectedGov = 'البحيرة';
  String _supplyCat = 'all';
  String _supplyQuery = '';
  bool _loadingLists = true;
  bool _loadingWeather = false;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAll();
    _loadWeather(_selectedGov);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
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

  String? _extractPhone(String text) {
    final m = RegExp(r'(0\d{8,10}|19\d{3})').firstMatch(text.replaceAll(RegExp(r'[\s\-]'), ''));
    return m?.group(0);
  }

  Future<void> _call(String raw) async {
    final phone = _extractPhone(raw);
    if (phone == null) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  String _catLabel(String c) {
    switch (c) {
      case 'seed':
        return 'تقاوي';
      case 'fertilizer':
        return 'أسمدة';
      case 'outlet':
        return 'منافذ';
      default:
        return 'الكل';
    }
  }

  Color _catColor(String c) {
    switch (c) {
      case 'seed':
        return const Color(0xFF1F7A56);
      case 'fertilizer':
        return const Color(0xFF8A6214);
      case 'outlet':
        return const Color(0xFF1E5F8A);
      default:
        return ThimarTheme.emerald;
    }
  }

  List<dynamic> get _filteredSupplies {
    final q = _supplyQuery.trim().toLowerCase();
    return _supplies.where((item) {
      final map = item as Map<String, dynamic>;
      final cat = (map['category'] ?? '').toString();
      if (_supplyCat != 'all' && cat != _supplyCat) return false;
      if (q.isEmpty) return true;
      final hay = [
        map['name'],
        map['crop_hint'],
        map['governorate'],
        map['outlet_location'],
        map['notes'],
      ].map((e) => (e ?? '').toString().toLowerCase()).join(' ');
      return hay.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('خدمات ثمار'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.center,
            indicatorColor: ThimarTheme.goldLight,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            tabs: [
              Tab(text: 'الأسمدة والتقاوي'),
              Tab(text: 'الطقس الحي'),
              Tab(text: 'فرص العمل'),
              Tab(text: 'السوق'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildSuppliesTab(),
            _buildWeatherTab(),
            _buildJobsTab(),
            _buildMarketTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildSuppliesTab() {
    final items = _filteredSupplies;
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: ['all', 'seed', 'fertilizer', 'outlet'].map((cat) {
                final selected = _supplyCat == cat;
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: Text(_catLabel(cat)),
                    selected: selected,
                    selectedColor: ThimarTheme.emeraldSoft,
                    labelStyle: TextStyle(
                      color: selected ? ThimarTheme.emerald : null,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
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
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 18),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final m = items[idx] as Map<String, dynamic>;
                          final cat = (m['category'] ?? '').toString();
                          final name = (m['name'] ?? '').toString();
                          final gov = (m['governorate'] ?? '').toString();
                          final loc = (m['outlet_location'] ?? '').toString();
                          final price = (m['price_info'] ?? '').toString();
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
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: _catColor(cat).withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          _catLabel(cat),
                                          style: TextStyle(
                                            color: _catColor(cat),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      if (gov.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Text(
                                          gov,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(name, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                                  if (price.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      price,
                                      style: const TextStyle(
                                        color: ThimarTheme.emeraldBright,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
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
                                    const SizedBox(height: 6),
                                    Text(
                                      notes,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                  if (phone != null) ...[
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        onPressed: () => _call(phone),
                                        icon: const Icon(Icons.call, size: 18),
                                        label: Text('اتصال: $phone'),
                                      ),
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
            initialValue: _selectedGov,
            decoration: const InputDecoration(
              labelText: 'اختر المحافظة',
              prefixIcon: Icon(Icons.place_outlined),
            ),
            items: _govs.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() => _selectedGov = v);
              _loadWeather(v);
            },
          ),
          const SizedBox(height: 14),
          if (_loadingWeather)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_weather == null)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('تعذر تحميل بيانات الطقس حالياً، اسحب للتحديث.'),
              ),
            )
          else ...[
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [ThimarTheme.emeraldDeep, ThimarTheme.emeraldBright],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _selectedGov,
                          style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${current?['temp_c'] ?? _weather?['temp_c'] ?? '--'}° م',
                          style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800),
                        ),
                        if ((current?['humidity'] ?? _weather?['humidity']) != null)
                          Text(
                            'الرطوبة: ${current?['humidity'] ?? _weather?['humidity']}%  •  الرياح: ${current?['wind_kmh'] ?? _weather?['wind_kmh'] ?? '--'} كم/س',
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.wb_sunny_rounded, color: ThimarTheme.goldLight, size: 52),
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
                      Expanded(
                        child: Text(
                          advice.toString(),
                          style: const TextStyle(color: ThimarTheme.inkLight, fontSize: 13.5, height: 1.5),
                        ),
                      ),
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
                    final title = (m['title'] ?? '').toString();
                    final gov = (m['governorate'] ?? '').toString();
                    final wage = (m['daily_wage'] ?? '').toString();
                    final workers = m['workers_needed'];
                    final notes = (m['notes'] ?? '').toString();
                    final phone = _extractPhone((m['contact_phone'] ?? '').toString());
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              children: [
                                if (gov.isNotEmpty) _badge(Icons.location_on_outlined, gov),
                                if (wage.isNotEmpty) _badge(Icons.payments_outlined, wage),
                                if (workers != null) _badge(Icons.groups_outlined, 'مطلوب: $workers'),
                              ],
                            ),
                            if (notes.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(notes, style: const TextStyle(fontSize: 13, height: 1.45)),
                            ],
                            if (phone != null) ...[
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: () => _call(phone),
                                  icon: const Icon(Icons.call, size: 18),
                                  label: Text('تواصل هاتفياً: $phone'),
                                ),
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
                    final crop = (m['crop'] ?? '').toString();
                    final qty = (m['quantity_text'] ?? '').toString();
                    final price = (m['price_text'] ?? '').toString();
                    final gov = (m['governorate'] ?? '').toString();
                    final notes = (m['notes'] ?? '').toString();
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
                                Expanded(
                                  child: Text(crop, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                ),
                                if (price.isNotEmpty)
                                  Text(
                                    price,
                                    style: const TextStyle(
                                      color: ThimarTheme.emeraldBright,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              children: [
                                if (qty.isNotEmpty) _badge(Icons.scale_outlined, qty),
                                if (gov.isNotEmpty) _badge(Icons.location_on_outlined, gov),
                              ],
                            ),
                            if (notes.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(notes, style: const TextStyle(fontSize: 13, height: 1.45)),
                            ],
                            if (phone != null) ...[
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () => _call(phone),
                                  icon: const Icon(Icons.call, size: 18),
                                  label: Text('اتصال بالبائع: $phone'),
                                ),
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

  Widget _badge(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: ThimarTheme.emeraldSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: ThimarTheme.emerald),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(color: ThimarTheme.emerald, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
