import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../helpers/location_helper.dart';
import '../helpers/tr_maps.dart';
import '../services/api.dart';
import '../theme.dart';
import 'service_guide_card.dart';

class ServicesScreen extends StatefulWidget {
  final int initialSection;
  final bool standalone;
  final String? standaloneTitle;
  final bool isAr;
  const ServicesScreen({
    super.key,
    this.initialSection = 0,
    this.standalone = false,
    this.standaloneTitle,
    this.isAr = true,
  });

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  // Exact English keys required by app/main.py EGYPT_GOV_COORDS
  static const List<Map<String, String>> _govs = [
    {'key': 'beheira', 'ar': 'البحيرة'},
    {'key': 'cairo', 'ar': 'القاهرة'},
    {'key': 'giza', 'ar': 'الجيزة'},
    {'key': 'alexandria', 'ar': 'الإسكندرية'},
    {'key': 'dakahlia', 'ar': 'الدقهلية'},
    {'key': 'sharqia', 'ar': 'الشرقية'},
    {'key': 'gharbia', 'ar': 'الغربية'},
    {'key': 'menoufia', 'ar': 'المنوفية'},
    {'key': 'qalyubia', 'ar': 'القليوبية'},
    {'key': 'kafr_el_sheikh', 'ar': 'كفر الشيخ'},
    {'key': 'damietta', 'ar': 'دمياط'},
    {'key': 'ismailia', 'ar': 'الإسماعيلية'},
    {'key': 'suez', 'ar': 'السويس'},
    {'key': 'port_said', 'ar': 'بورسعيد'},
    {'key': 'fayoum', 'ar': 'الفيوم'},
    {'key': 'beni_suef', 'ar': 'بني سويف'},
    {'key': 'minya', 'ar': 'المنيا'},
    {'key': 'assiut', 'ar': 'أسيوط'},
    {'key': 'sohag', 'ar': 'سوهاج'},
    {'key': 'qena', 'ar': 'قنا'},
    {'key': 'luxor', 'ar': 'الأقصر'},
    {'key': 'aswan', 'ar': 'أسوان'},
    {'key': 'red_sea', 'ar': 'البحر الأحمر'},
    {'key': 'new_valley', 'ar': 'الوادي الجديد'},
    {'key': 'matrouh', 'ar': 'مطروح'},
    {'key': 'north_sinai', 'ar': 'شمال سيناء'},
    {'key': 'south_sinai', 'ar': 'جنوب سيناء'},
  ];

  static const List<Map<String, String>> _weatherCrops = [
    {'key': 'general', 'ar': 'محصول عام'},
    {'key': 'tomato', 'ar': 'طماطم'},
    {'key': 'potato', 'ar': 'بطاطس'},
    {'key': 'wheat', 'ar': 'قمح'},
    {'key': 'cotton', 'ar': 'قطن'},
    {'key': 'maize', 'ar': 'ذرة'},
    {'key': 'grape', 'ar': 'عنب'},
    {'key': 'citrus', 'ar': 'موالح'},
  ];

  static const List<Map<String, String>> _weatherSoils = [
    {'key': 'loamy', 'ar': 'صفراء/طمية'},
    {'key': 'sandy', 'ar': 'رملية'},
    {'key': 'clay', 'ar': 'طينية'},
  ];

  static const Map<String, String> _soilCropAr = {
    'rice': 'أرز',
    'maize': 'ذرة شامية',
    'chickpea': 'حمص',
    'kidneybeans': 'فاصوليا حمراء',
    'pigeonpeas': 'لوبيا/بسلة هندية',
    'mothbeans': 'لوبيا علفية',
    'mungbean': 'فول مونج',
    'blackgram': 'عدس أسود',
    'lentil': 'عدس',
    'pomegranate': 'رمان',
    'banana': 'موز',
    'mango': 'مانجو',
    'grapes': 'عنب',
    'watermelon': 'بطيخ',
    'muskmelon': 'شمام/كانتالوب',
    'apple': 'تفاح',
    'orange': 'برتقال/موالح',
    'papaya': 'بابايا',
    'coconut': 'جوز هند',
    'cotton': 'قطن',
    'jute': 'جوت/تيل',
    'coffee': 'بن',
  };

  static const Map<String, String> _featureAr = {
    'N': 'النيتروجين (N)',
    'P': 'الفوسفور (P)',
    'K': 'البوتاسيوم (K)',
    'temperature': 'الحرارة',
    'humidity': 'الرطوبة',
    'ph': 'الحموضة (pH)',
    'rainfall': 'الأمطار/المياه',
  };

  static const Map<String, String> _weatherTipAr = {
    'tip_rain_wash': 'احتمال أمطار مرتفع — تجنّب الرش الآن حتى لا يُغسل المبيد.',
    'tip_wind_drift': 'الرياح نشطة — أجّل الرش لتفادي انجراف الرذاذ.',
    'tip_fungal_risk': 'الرطوبة عالية — راقب ظهور الفطريات والندوة على الأوراق.',
    'tip_heat_stress': 'الحرارة مرتفعة — اروِ في الصباح الباكر أو المساء لتقليل الإجهاد الحراري.',
    'tip_frost_risk': 'خطر صقيع — احمِ المحاصيل الحساسة والشتلات ليلاً.',
    'tip_cool_crop': 'الطقس بارد نسبياً على هذا المحصول — تابع النمو بعناية.',
    'tip_water_high': 'هذا المحصول يحتاج رطوبة تربة منتظمة وعالية نسبياً.',
    'tip_water_low': 'هذا المحصول يفضّل الري المعتدل وتفادي التغريق.',
    'tip_soil_sandy': 'التربة الرملية تحتاج رياً متقارباً بكميات أصغر وتسميداً مقسماً.',
    'tip_soil_clay': 'التربة الطينية تحتفظ بالماء — تجنّب الري الزائد حتى لا تختنق الجذور.',
    'tip_soil_loamy': 'التربة الصفراء متوازنة الصرف والتهوية وممتازة لأغلب المحاصيل.',
    'tip_crop_tomato': 'للطماطم: تجنّب بلل الأوراق ليلاً لتقليل خطر الندوة.',
    'tip_crop_potato': 'للبطاطس: راقب الندوة المتأخرة مع انخفاض الحرارة وارتفاع الرطوبة.',
    'tip_crop_wheat': 'للقمح: احرص على انتظام الري في مرحلتي المحاياه وطرد السنابل.',
    'tip_crop_cotton': 'للقطن: راقب الآفات الثاقبة الماصة مع تغير درجات الحرارة.',
    'tip_crop_maize': 'للذرة: الري المنتظم عند التزهير أساسي لامتلاء الكيزان.',
    'tip_crop_grape': 'للعنب: التهوية الجيدة داخل العريشة تقلل البياض الدقيقي والزغبي.',
    'tip_crop_citrus': 'للموالح: تجنّب الرش وقت الظهيرة الحارة لحماية الأوراق والثمار.',
  };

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
  String? _weatherError;
  String _selectedGovKey = 'beheira';
  String _selectedCropKey = 'general';
  String _selectedSoilKey = 'loamy';
  String _supplyCat = 'all';
  String _supplyQuery = '';
  String _diseaseQuery = '';
  String _seasonFilter = 'الكل';
  bool _loadingLists = true;
  bool _loadingWeather = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _diseaseCtrl = TextEditingController();

  // Soil advisor state
  double _n = 90;
  double _p = 42;
  double _k = 43;
  double _temp = 24;
  double _hum = 75;
  double _ph = 6.5;
  double _rain = 180;
  bool _soilBusy = false;
  String? _soilError;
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

  double? _gpsLat;
  double? _gpsLon;
  bool _usingGps = false;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection.clamp(0, _sections.length - 1);
    _loadAll();
    _autoLocateAndLoadWeather();
  }

  /// Automatically locates user via GPS (default behavior) and updates both Weather & Soil temp/humidity.
  Future<void> _autoLocateAndLoadWeather({bool forceGps = true}) async {
    setState(() {
      _loadingWeather = true;
      _weatherError = null;
    });
    if (forceGps) {
      final pos = await LocationHelper.tryGetPosition();
      if (pos != null) {
        _gpsLat = pos.latitude;
        _gpsLon = pos.longitude;
        _usingGps = true;
      } else {
        _usingGps = false;
      }
    }
    try {
      final w = (_usingGps && _gpsLat != null && _gpsLon != null)
          ? await ThimarApi.instance.getWeatherByCoords(_gpsLat!, _gpsLon!, crop: _selectedCropKey, soil: _selectedSoilKey)
          : await ThimarApi.instance.getWeather(_selectedGovKey, crop: _selectedCropKey, soil: _selectedSoilKey);
      if (!mounted) return;
      final detectedGov = (w['gov'] ?? '').toString();
      final liveTemp = (w['temperature_c'] as num?)?.toDouble();
      final liveHum = (w['humidity_pct'] as num?)?.toDouble();
      setState(() {
        _weather = w;
        if (_usingGps && _govs.any((g) => g['key'] == detectedGov)) {
          _selectedGovKey = detectedGov;
        }
        // Pre-fill Soil Advisor temperature & humidity automatically from live GPS weather!
        if (liveTemp != null) _temp = liveTemp.clamp(8.0, 46.0);
        if (liveHum != null) _hum = liveHum.clamp(15.0, 100.0);
        _loadingWeather = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _weather = null;
        _weatherError = 'تعذر تحميل بيانات الطقس الآن. تأكد من الإنترنت وجرب التحديث.';
        _loadingWeather = false;
      });
    }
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

  Future<void> _loadWeather() => _autoLocateAndLoadWeather(forceGps: false);

  Future<void> _openAddJobSheet() async {
    final ar = widget.isAr;
    if (ThimarApi.instance.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ar ? 'سجّل دخولك أولاً من تبويب «حسابي» لإضافة فرصة عمل.' : 'Please sign in first to post a job.')),
      );
      return;
    }
    final titleC = TextEditingController();
    final wageC = TextEditingController();
    final workersC = TextEditingController(text: '1');
    final phoneC = TextEditingController(text: (ThimarApi.instance.currentUser?['phone'] ?? '').toString());
    final notesC = TextEditingController();
    String gov = 'beheira';
    String jobType = 'general';

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(ctx).viewInsets.bottom + 18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(ar ? 'إضافة فرصة عمل جديدة' : 'Post a New Job', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  TextField(controller: titleC, decoration: InputDecoration(labelText: ar ? 'المسمى الوظيفي' : 'Job Title')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: gov,
                    decoration: InputDecoration(labelText: ar ? 'المحافظة' : 'Governorate'),
                    items: ThimarTr.govList.map((g) => DropdownMenuItem(value: g['key'], child: Text(ar ? g['ar']! : g['en']!))).toList(),
                    onChanged: (v) => setSheet(() => gov = v ?? gov),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: jobType,
                    decoration: InputDecoration(labelText: ar ? 'نوع الوظيفة' : 'Job Type'),
                    items: ThimarTr.jobTypes.map((t) => DropdownMenuItem(value: t['key'], child: Text(ar ? t['ar']! : t['key']!))).toList(),
                    onChanged: (v) => setSheet(() => jobType = v ?? jobType),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: workersC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: ar ? 'العدد المطلوب' : 'Needed'))),
                      const SizedBox(width: 10),
                      Expanded(child: TextField(controller: wageC, decoration: InputDecoration(labelText: ar ? 'الأجر / الراتب' : 'Wage'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: phoneC, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: ar ? 'رقم التواصل' : 'Contact Phone')),
                  const SizedBox(height: 10),
                  TextField(controller: notesC, maxLines: 2, decoration: InputDecoration(labelText: ar ? 'تفاصيل وملاحظات' : 'Notes')),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.publish_rounded),
                    label: Text(ar ? 'نشر فرصة العمل' : 'Publish Job'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (ok != true || titleC.text.trim().isEmpty) return;
    final res = await ThimarApi.instance.createJob(
      title: titleC.text.trim(),
      governorate: gov,
      jobType: jobType,
      workersNeeded: int.tryParse(workersC.text.trim()) ?? 1,
      dailyWage: wageC.text.trim(),
      contactPhone: phoneC.text.trim(),
      notes: notesC.text.trim(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res['ok'] == true ? (ar ? 'تم نشر فرصة العمل بنجاح!' : 'Job posted!') : (ar ? 'تعذر النشر (${res['error']}).' : 'Failed.'))),
    );
    if (res['ok'] == true) _loadAll();
  }

  Future<void> _openAddMarketSheet() async {
    final ar = widget.isAr;
    if (ThimarApi.instance.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ar ? 'سجّل دخولك أولاً من تبويب «حسابي» لإضافة محصول للبيع.' : 'Please sign in first to add a listing.')),
      );
      return;
    }
    final cropC = TextEditingController();
    final qtyC = TextEditingController();
    final priceC = TextEditingController();
    final phoneC = TextEditingController(text: (ThimarApi.instance.currentUser?['phone'] ?? '').toString());
    final notesC = TextEditingController();
    String gov = 'beheira';

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(ctx).viewInsets.bottom + 18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(ar ? 'إضافة محصول للبيع في السوق' : 'Add Crop Listing', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  TextField(controller: cropC, decoration: InputDecoration(labelText: ar ? 'اسم المحصول (مثال: طماطم / بطاطس)' : 'Crop Name')),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: qtyC, decoration: InputDecoration(labelText: ar ? 'الكمية' : 'Quantity'))),
                      const SizedBox(width: 10),
                      Expanded(child: TextField(controller: priceC, decoration: InputDecoration(labelText: ar ? 'السعر' : 'Price'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: gov,
                    decoration: InputDecoration(labelText: ar ? 'المحافظة' : 'Governorate'),
                    items: ThimarTr.govList.map((g) => DropdownMenuItem(value: g['key'], child: Text(ar ? g['ar']! : g['en']!))).toList(),
                    onChanged: (v) => setSheet(() => gov = v ?? gov),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: phoneC, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: ar ? 'رقم التواصل' : 'Contact Phone')),
                  const SizedBox(height: 10),
                  TextField(controller: notesC, maxLines: 2, decoration: InputDecoration(labelText: ar ? 'تفاصيل الجودة والتسليم' : 'Notes')),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.publish_rounded),
                    label: Text(ar ? 'نشر العرض في السوق' : 'Publish Listing'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (ok != true || cropC.text.trim().isEmpty) return;
    final res = await ThimarApi.instance.createMarket(
      crop: cropC.text.trim(),
      quantityText: qtyC.text.trim(),
      priceText: priceC.text.trim(),
      governorate: gov,
      contactPhone: phoneC.text.trim(),
      notes: notesC.text.trim(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res['ok'] == true ? (ar ? 'تم نشر العرض في السوق بنجاح!' : 'Listing published!') : (ar ? 'تعذر النشر (${res['error']}).' : 'Failed.'))),
    );
    if (res['ok'] == true) _loadAll();
  }

  Future<void> _runSoil() async {
    setState(() {
      _soilBusy = true;
      _soilError = null;
    });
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
      if (!mounted) return;
      setState(() => _soilError = 'تعذر تحليل بيانات التربة الآن. تأكد من اتصال الإنترنت وحاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _soilBusy = false);
    }
  }

  String _govNameAr(String key) {
    for (final g in _govs) {
      if (g['key'] == key) return g['ar']!;
    }
    return key;
  }

  String _sprayStatusText(String code) {
    switch (code) {
      case 'spray_ok':
        return 'الطقس مناسب للرش الآن';
      case 'spray_avoid_rain':
        return 'تجنّب الرش — توجد أمطار';
      case 'spray_avoid_wind':
        return 'تجنّب الرش — الرياح مرتفعة';
      case 'spray_avoid_heat':
        return 'تجنّب الرش — الحرارة عالية';
      default:
        return 'راجع حالة الرياح والحرارة قبل الرش';
    }
  }

  String _irrigationStatusText(String code) {
    switch (code) {
      case 'irrigate_delay_rain':
        return 'أجّل الري بسبب الأمطار';
      case 'irrigate_evening':
        return 'يفضّل الري مساءً لتفادي البخر';
      default:
        return 'الري طبيعي (صباحاً مبكراً أو مساءً)';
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

  Color _muted(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight;

  Color _ink(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? ThimarTheme.inkDark : ThimarTheme.inkLight;

  Widget _guideFor(int section) {
    final ar = widget.isAr;
    switch (section) {
      case 0:
        return ServiceGuideCard(
          title: ar ? 'كيف تستخدم دليل الأسمدة والتقاوي؟' : 'How to use Supplies & Outlets?',
          steps: ar
              ? ['ابحث باسم الصنف أو المحصول أو المحافظة.', 'استخدم أزرار التصنيف (الكل / تقاوي / أسمدة / منافذ).', 'اضغط «اتصال مباشر» للاتصال بالمنفذ أو المديرية فوراً.']
              : ['Search by item, crop, or governorate.', 'Filter by category (All / Seeds / Fertilizers / Outlets).', 'Tap Direct Call to dial the outlet immediately.'],
        );
      case 1:
        return ServiceGuideCard(
          title: ar ? 'كيف تستخدم مستشار التربة؟' : 'How to use Soil Advisor?',
          steps: ar
              ? ['اختر نموذجاً جاهزاً (الدلتا / صحراوية / بارد) أو حرّك المؤشرات حسب تحليل تربتك.', 'اضغط «اقترح أنسب 3 محاصيل» ليقوم الذكاء الاصطناعي بترتيب الخيارات.', 'راجع الشارات الخضراء (داخل المدى) والصفراء (خارج المدى) لكل عنصر.']
              : ['Pick a preset or adjust sliders from your soil test.', 'Tap Recommend Top 3 Crops.', 'Check green (in range) vs amber (out of range) badges per parameter.'],
        );
      case 2:
        return ServiceGuideCard(
          title: ar ? 'كيف تستخدم الطقس الحي للرش والري؟' : 'How to use Live Weather?',
          steps: ar
              ? ['اختر محافظتك من قائمة الـ 27 محافظة مصرية.', 'حدد المحصول ونوع التربة للحصول على توصيات دقيقة.', 'راجع مؤشر الرش (0–100) وأفضل ساعات الرش والري قبل النزول للحقل.']
              : ['Select your Egyptian governorate (all 27 supported).', 'Choose crop and soil type for tailored rules.', 'Review the spray score (0–100) and optimal windows before spraying.'],
        );
      case 3:
        return ServiceGuideCard(
          title: ar ? 'كيف تستخدم التقويم الزراعي؟' : 'How to use Crop Calendar?',
          steps: ar
              ? ['صفّي حسب الموسم الزراعي (الشتوي / الصيفي / النيلي).', 'راجع مواعيد الزراعة والحصاد والنصيحة الذهبية لكل محصول.']
              : ['Filter by season (Winter / Summer / Nili).', 'Review planting, harvest windows, and key tips.'],
        );
      case 4:
        return ServiceGuideCard(
          title: ar ? 'كيف تتقدم لفرص العمل؟' : 'How to apply for Jobs?',
          steps: ar
              ? ['تصفّح الوظائف المتاحة للمهندسين والعمالة الزراعية.', 'اضغط «تواصل هاتفياً» للاتصال بصاحب العمل مباشرة.']
              : ['Browse open roles for agronomists and farm workers.', 'Tap Call to contact the employer directly.'],
        );
      case 5:
        return ServiceGuideCard(
          title: ar ? 'كيف تتعامل مع السوق المباشر؟' : 'How to use Direct Market?',
          steps: ar
              ? ['راجع المحصول والكمية والسعر والمحافظة لكل عرض.', 'اضغط «اتصال بالبائع» للتفاوض والاتفاق المباشر بدون وسيط.']
              : ['Review crop, quantity, price, and governorate.', 'Tap Call Seller to negotiate directly.'],
        );
      default:
        return ServiceGuideCard(
          title: ar ? 'كيف تستخدم دليل الأمراض؟' : 'How to use Disease Guide?',
          steps: ar
              ? ['اكتب اسم المحصول أو المرض في مربع البحث.', 'اضغط على أي حالة لعرض الأعراض الرئيسية المميزة لها.']
              : ['Search by crop or disease name.', 'Tap any entry to view key symptoms.'],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pages = [
      _buildSuppliesTab(),
      _buildSoilTab(),
      _buildWeatherTab(),
      _buildCalendarTab(),
      _buildJobsTab(),
      _buildMarketTab(),
      _buildDiseaseGuideTab(),
    ];

    if (widget.standalone) {
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.standaloneTitle ?? (_sections[_section]['label'] as String)),
          actions: [
            if (_section == 1 || _section == 2)
              IconButton(
                tooltip: widget.isAr ? 'تحديث تلقائي عبر GPS' : 'Update via GPS',
                onPressed: () => _autoLocateAndLoadWeather(forceGps: true),
                icon: const Icon(Icons.my_location_rounded),
              ),
          ],
        ),
        floatingActionButton: _section == 4
            ? FloatingActionButton.extended(
                backgroundColor: ThimarTheme.emerald,
                foregroundColor: Colors.white,
                onPressed: _openAddJobSheet,
                icon: const Icon(Icons.add),
                label: Text(widget.isAr ? 'إضافة وظيفة' : 'Post Job'),
              )
            : _section == 5
                ? FloatingActionButton.extended(
                    backgroundColor: ThimarTheme.emerald,
                    foregroundColor: Colors.white,
                    onPressed: _openAddMarketSheet,
                    icon: const Icon(Icons.add),
                    label: Text(widget.isAr ? 'أضف محصولاً' : 'Add Listing'),
                  )
                : null,
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: _guideFor(_section),
            ),
            Expanded(child: pages[_section]),
          ],
        ),
      );
    }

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
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _section = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: active
                              ? ThimarTheme.emerald
                              : (isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.bgLight),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: active
                                ? ThimarTheme.emerald
                                : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _sections[i]['icon'] as IconData,
                              size: 16,
                              color: active
                                  ? Colors.white
                                  : (isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _sections[i]['label'] as String,
                              style: TextStyle(
                                color: active ? Colors.white : _ink(context),
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: IndexedStack(index: _section, children: pages),
          ),
        ],
      ),
    );
  }

  Widget _buildSuppliesTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
      if (c == 'seed') return isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright;
      if (c == 'fertilizer') return isDark ? ThimarTheme.goldLight : ThimarTheme.gold;
      if (c == 'outlet') return isDark ? const Color(0xFF7EC5F0) : ThimarTheme.info;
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: ['all', 'seed', 'fertilizer', 'outlet'].map((cat) {
                final selected = _supplyCat == cat;
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _filterChip(catLabel(cat), selected, () => setState(() => _supplyCat = cat)),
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
                                        Text(
                                          ThimarTr.govName(m['governorate'].toString(), isAr: widget.isAr),
                                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _muted(context)),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text((m['name'] ?? '').toString(), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                                  if ((m['price_info'] ?? '').toString().isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      m['price_info'].toString(),
                                      style: TextStyle(
                                        color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                  if (loc.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Icon(Icons.location_on_outlined, size: 17, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                                        const SizedBox(width: 4),
                                        Expanded(child: Text(loc, style: const TextStyle(fontSize: 13))),
                                      ],
                                    ),
                                  ],
                                  if (notes.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Text(notes, style: TextStyle(fontSize: 12.5, color: _muted(context))),
                                  ],
                                  if (phone != null) ...[
                                    const SizedBox(height: 10),
                                    OutlinedButton.icon(
                                      onPressed: () => _call(phone),
                                      icon: const Icon(Icons.call, size: 18),
                                      label: Text('اتصال مباشر: $phone'),
                                      style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44)),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Exact key returned by app/soil.py: "top3"
    final recs = (_soilResult?['top3'] as List<dynamic>?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.science_outlined, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                    const SizedBox(width: 8),
                    const Text('تحليل خصائص التربة والمناخ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'اضبط المؤشرات أو اختر نموذجاً جاهزاً ثم اضغط اقتراح أنسب المحاصيل.',
                  style: TextStyle(fontSize: 12.5, color: _muted(context)),
                ),
                if (_usingGps) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF173127) : ThimarTheme.emeraldSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.my_location_rounded, size: 15, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.isAr
                                ? 'تم ضبط الحرارة والرطوبة تلقائياً عبر GPS (${_govNameAr(_selectedGovKey)})'
                                : 'Temperature & humidity auto-filled via GPS (${ThimarTr.govName(_selectedGovKey, isAr: false)})',
                            style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w700, color: isDark ? const Color(0xFF9DEBC9) : ThimarTheme.emeraldDeep),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _filterChip('تربة الدلتا (طينية)', false, () {
                      setState(() {
                        _n = 90;
                        _p = 45;
                        _k = 40;
                        _ph = 6.8;
                        _temp = 24;
                        _hum = 75;
                        _rain = 180;
                      });
                    }),
                    _filterChip('أرض صحراوية (رملية)', false, () {
                      setState(() {
                        _n = 35;
                        _p = 25;
                        _k = 30;
                        _ph = 7.4;
                        _temp = 30;
                        _hum = 45;
                        _rain = 60;
                      });
                    }),
                    _filterChip('مناخ بارد (شتوي)', false, () {
                      setState(() {
                        _n = 60;
                        _p = 55;
                        _k = 45;
                        _ph = 6.5;
                        _temp = 17;
                        _hum = 65;
                        _rain = 95;
                      });
                    }),
                  ],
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
                  label: Text(_soilBusy ? 'جاري التحليل...' : 'اقترح أنسب 3 محاصيل'),
                  style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                ),
              ],
            ),
          ),
        ),
        if (_soilError != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF3E1813) : ThimarTheme.dangerSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ThimarTheme.danger.withValues(alpha: 0.4)),
            ),
            child: Text(
              _soilError!,
              style: TextStyle(color: isDark ? const Color(0xFFFFB2A8) : ThimarTheme.danger, fontWeight: FontWeight.w700),
            ),
          ),
        ],
        if (recs.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('أفضل 3 محاصيل مناسبة لبياناتك', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ...recs.asMap().entries.map((entry) {
            final idx = entry.key;
            final m = entry.value as Map<String, dynamic>;
            final rawCrop = (m['crop'] ?? '').toString().toLowerCase();
            final name = _soilCropAr[rawCrop] ?? rawCrop;
            final prob = ((m['probability'] as num?)?.toDouble() ?? 0).clamp(0.0, 1.0);
            final checks = (m['checks'] as List<dynamic>?) ?? [];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 19,
                            backgroundColor: idx == 0 ? ThimarTheme.emerald : (isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft),
                            child: Text(
                              '${idx + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: idx == 0 ? Colors.white : (isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(name, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                          ),
                          _pill('${(prob * 100).round()}%', isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: prob,
                          minHeight: 7,
                          backgroundColor: isDark ? ThimarTheme.borderDark : ThimarTheme.emeraldSoft,
                          valueColor: const AlwaysStoppedAnimation<Color>(ThimarTheme.emeraldBright),
                        ),
                      ),
                      if (checks.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: checks.map((ch) {
                            final cm = ch as Map<String, dynamic>;
                            final ok = cm['status'] == 'inside';
                            final feat = _featureAr[cm['feature']] ?? cm['feature'].toString();
                            return _pill(
                              '${ok ? '✓' : '!'} $feat',
                              ok
                                  ? (isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright)
                                  : (isDark ? ThimarTheme.goldLight : ThimarTheme.gold),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _slider(String label, double val, double min, double max, ValueChanged<double> onChanged, {int decimals = 0}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                val.toStringAsFixed(decimals),
                style: TextStyle(
                  color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
        Slider(value: val.clamp(min, max), min: min, max: max, onChanged: onChanged),
      ],
    );
  }

  Widget _buildWeatherTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final w = _weather;
    final daily = (w?['daily'] as List<dynamic>?) ?? [];
    final tips = (w?['tips'] as List<dynamic>?) ?? [];
    final sprayWindows = (w?['best_spray_windows'] as List<dynamic>?) ?? [];
    final irrWindows = (w?['best_irrigate_windows'] as List<dynamic>?) ?? [];
    final sprayLevel = (w?['spray_level'] ?? 'ok').toString();
    final sprayCode = (w?['spray_code'] ?? '').toString();
    final irrCode = (w?['irrigation_code'] ?? '').toString();
    final sprayScore = w?['spray_score'];

    return RefreshIndicator(
      onRefresh: _loadWeather,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (_usingGps) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF173127) : ThimarTheme.emeraldSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.my_location_rounded, size: 16, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.isAr
                          ? 'تم تحديد موقعك تلقائياً عبر GPS (${_govNameAr(_selectedGovKey)})'
                          : 'Auto-located via GPS (${ThimarTr.govName(_selectedGovKey, isAr: false)})',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: isDark ? const Color(0xFF9DEBC9) : ThimarTheme.emeraldDeep),
                    ),
                  ),
                ],
              ),
            ),
          ],
          DropdownButtonFormField<String>(
            value: _selectedGovKey,
            dropdownColor: isDark ? ThimarTheme.surfaceDarkElevated : Colors.white,
            decoration: const InputDecoration(labelText: 'المحافظة', prefixIcon: Icon(Icons.place_outlined)),
            items: _govs.map((g) => DropdownMenuItem(value: g['key'], child: Text(g['ar']!))).toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _selectedGovKey = v;
                _usingGps = false;
              });
              _loadWeather();
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _selectedCropKey,
                  dropdownColor: isDark ? ThimarTheme.surfaceDarkElevated : Colors.white,
                  decoration: const InputDecoration(labelText: 'المحصول'),
                  items: _weatherCrops.map((c) => DropdownMenuItem(value: c['key'], child: Text(c['ar']!))).toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _selectedCropKey = v);
                    _loadWeather();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _selectedSoilKey,
                  dropdownColor: isDark ? ThimarTheme.surfaceDarkElevated : Colors.white,
                  decoration: const InputDecoration(labelText: 'نوع التربة'),
                  items: _weatherSoils.map((s) => DropdownMenuItem(value: s['key'], child: Text(s['ar']!))).toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _selectedSoilKey = v);
                    _loadWeather();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_loadingWeather)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (_weatherError != null || w == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 42, color: _muted(context)),
                    const SizedBox(height: 8),
                    Text(_weatherError ?? 'تعذر تحميل الطقس حالياً.', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _loadWeather,
                      icon: const Icon(Icons.refresh),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            // Main current weather gradient card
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
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _govNameAr((w['gov'] ?? _selectedGovKey).toString()),
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${w['temperature_c'] ?? '--'}° م',
                              style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w800, height: 1.1),
                            ),
                            Text(
                              'المحسوسة: ${w['feels_like_c'] ?? '--'}° م  •  تحديث: ${w['updated_at'] ?? '--'}',
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.wb_sunny_rounded, color: ThimarTheme.goldLight, size: 58),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _weatherMini(Icons.water_drop_outlined, 'الرطوبة', '${w['humidity_pct'] ?? '--'}%'),
                      _weatherMini(Icons.air_rounded, 'الرياح', '${w['wind_kmh'] ?? '--'} كم/س'),
                      _weatherMini(Icons.grain_rounded, 'فرصة مطر', '${w['max_rain_prob_24'] ?? 0}%'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Spray & Irrigation Decision Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('توصية الرش والري اليوم', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                        if (sprayScore != null)
                          _pill(
                            'مؤشر الرش: $sprayScore/100',
                            sprayLevel == 'ok'
                                ? (isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright)
                                : (isDark ? ThimarTheme.goldLight : ThimarTheme.gold),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          sprayLevel == 'ok' ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                          color: sprayLevel == 'ok' ? ThimarTheme.emeraldBright : ThimarTheme.gold,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_sprayStatusText(sprayCode), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.water_outlined, color: isDark ? const Color(0xFF7EC5F0) : ThimarTheme.info),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_irrigationStatusText(irrCode), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        ),
                      ],
                    ),
                    if (sprayWindows.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'أفضل ساعات الرش: ${sprayWindows.join('  •  ')}',
                        style: TextStyle(fontSize: 12.5, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald, fontWeight: FontWeight.w700),
                      ),
                    ],
                    if (irrWindows.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'أفضل ساعات الري: ${irrWindows.join('  •  ')}',
                        style: TextStyle(fontSize: 12.5, color: isDark ? const Color(0xFF7EC5F0) : ThimarTheme.info, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (tips.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                color: isDark ? const Color(0xFF2B2210) : ThimarTheme.goldSoft,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.lightbulb_rounded, color: isDark ? ThimarTheme.goldLight : ThimarTheme.gold, size: 20),
                          const SizedBox(width: 6),
                          Text(
                            'إرشادات زراعية سريعة',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: isDark ? ThimarTheme.goldLight : const Color(0xFF5D3D07),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...tips.map((t) {
                        final msg = _weatherTipAr[t.toString()] ?? t.toString();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text(
                            '• $msg',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.5,
                              color: isDark ? const Color(0xFFFFEFC7) : const Color(0xFF4F3406),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
            if (daily.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('توقعات الـ 5 أيام القادمة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              ...daily.map((d) {
                final dm = d as Map<String, dynamic>;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: Icon(Icons.cloud_outlined, color: isDark ? const Color(0xFF7EC5F0) : ThimarTheme.info),
                      title: Text((dm['date'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('فرصة مطر ${dm['rain_prob'] ?? 0}%  •  رياح ${dm['wind_max'] ?? '--'} كم/س', style: TextStyle(fontSize: 12, color: _muted(context))),
                      trailing: Text(
                        '${dm['t_max'] ?? '--'}° / ${dm['t_min'] ?? '--'}°',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                        ),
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

  Widget _weatherMini(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _buildCalendarTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rows = _calendarData.where((r) => _seasonFilter == 'الكل' || r['season'] == _seasonFilter).toList();
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Row(
            children: ['الكل', 'الشتوي', 'الصيفي', 'النيلي'].map((s) {
              return Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _filterChip(s, _seasonFilter == s, () => setState(() => _seasonFilter = s)),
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
                          _pill(
                            'الموسم ${r['season']}',
                            r['season'] == 'الشتوي'
                                ? (isDark ? const Color(0xFF7EC5F0) : ThimarTheme.info)
                                : r['season'] == 'الصيفي'
                                    ? (isDark ? ThimarTheme.goldLight : ThimarTheme.gold)
                                    : (isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('الزراعة: ${r['plant']}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                      Text(
                        'الحصاد: ${r['harvest']}',
                        style: TextStyle(fontSize: 13.5, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(r['tip']!, style: TextStyle(fontSize: 12.5, color: _muted(context))),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
                    final jid = (m['id'] as num?)?.toInt() ?? 0;
                    final phone = _extractPhone((m['contact_phone'] ?? '').toString());
                    final me = ThimarApi.instance.currentUser;
                    final canDelete = me != null && (me['role'] == 'admin' || me['id'] == m['user_id']);
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text((m['title'] ?? '').toString(), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800))),
                                if (canDelete)
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: ThimarTheme.danger, size: 20),
                                    onPressed: () async {
                                      if (await ThimarApi.instance.deleteJob(jid)) _loadAll();
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if ((m['job_type'] ?? '').toString().isNotEmpty)
                                  _pill(ThimarTr.jobTypeName(m['job_type'].toString(), isAr: widget.isAr), isDark ? const Color(0xFF9DEBC9) : ThimarTheme.emeraldDeep),
                                if ((m['governorate'] ?? '').toString().isNotEmpty)
                                  _pill(ThimarTr.govName(m['governorate'].toString(), isAr: widget.isAr), isDark ? const Color(0xFF7EC5F0) : ThimarTheme.info),
                                if ((m['daily_wage'] ?? '').toString().isNotEmpty)
                                  _pill(m['daily_wage'].toString(), isDark ? ThimarTheme.goldLight : ThimarTheme.gold),
                                if (m['workers_needed'] != null)
                                  _pill('${widget.isAr ? 'مطلوب' : 'Needed'}: ${m['workers_needed']}', isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
                    final mid = (m['id'] as num?)?.toInt() ?? 0;
                    final phone = _extractPhone((m['contact_phone'] ?? '').toString());
                    final me = ThimarApi.instance.currentUser;
                    final canDelete = me != null && (me['role'] == 'admin' || me['id'] == m['user_id']);
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(child: Text(ThimarTr.cropName((m['crop'] ?? '').toString(), isAr: widget.isAr), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                                if ((m['price_text'] ?? '').toString().isNotEmpty)
                                  Text(
                                    m['price_text'].toString(),
                                    style: TextStyle(
                                      color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                if (canDelete)
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: ThimarTheme.danger, size: 20),
                                    onPressed: () async {
                                      if (await ThimarApi.instance.deleteMarket(mid)) _loadAll();
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if ((m['quantity_text'] ?? '').toString().isNotEmpty)
                                  _pill(m['quantity_text'].toString(), isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                                if ((m['governorate'] ?? '').toString().isNotEmpty)
                                  _pill(ThimarTr.govName(m['governorate'].toString(), isAr: widget.isAr), isDark ? const Color(0xFF7EC5F0) : ThimarTheme.info),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
                          color: e.key.contains('healthy')
                              ? (isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emeraldBright)
                              : (isDark ? ThimarTheme.goldLight : ThimarTheme.gold),
                        ),
                        title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                        children: [
                          if (sym.isNotEmpty)
                            Text(sym, style: const TextStyle(fontSize: 13, height: 1.55))
                          else
                            Text('حالة مدعومة داخل نموذج التشخيص في ثمار.', style: TextStyle(fontSize: 12.5, color: _muted(context))),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? ThimarTheme.emerald
              : (isDark ? ThimarTheme.surfaceDarkElevated : Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? ThimarTheme.emerald
                : (isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : _ink(context),
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
    );
  }
}
