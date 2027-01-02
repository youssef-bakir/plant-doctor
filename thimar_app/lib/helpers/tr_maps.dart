/// Shared Arabic/English translation helpers for governorates, crops, job types, specialties & statuses.
class ThimarTr {
  static const List<Map<String, String>> govList = [
    {'key': 'beheira', 'ar': 'البحيرة', 'en': 'Beheira'},
    {'key': 'cairo', 'ar': 'القاهرة', 'en': 'Cairo'},
    {'key': 'giza', 'ar': 'الجيزة', 'en': 'Giza'},
    {'key': 'alexandria', 'ar': 'الإسكندرية', 'en': 'Alexandria'},
    {'key': 'dakahlia', 'ar': 'الدقهلية', 'en': 'Dakahlia'},
    {'key': 'sharqia', 'ar': 'الشرقية', 'en': 'Sharqia'},
    {'key': 'gharbia', 'ar': 'الغربية', 'en': 'Gharbia'},
    {'key': 'menoufia', 'ar': 'المنوفية', 'en': 'Menoufia'},
    {'key': 'qalyubia', 'ar': 'القليوبية', 'en': 'Qalyubia'},
    {'key': 'kafr_el_sheikh', 'ar': 'كفر الشيخ', 'en': 'Kafr El-Sheikh'},
    {'key': 'damietta', 'ar': 'دمياط', 'en': 'Damietta'},
    {'key': 'ismailia', 'ar': 'الإسماعيلية', 'en': 'Ismailia'},
    {'key': 'suez', 'ar': 'السويس', 'en': 'Suez'},
    {'key': 'port_said', 'ar': 'بورسعيد', 'en': 'Port Said'},
    {'key': 'fayoum', 'ar': 'الفيوم', 'en': 'Fayoum'},
    {'key': 'beni_suef', 'ar': 'بني سويف', 'en': 'Beni Suef'},
    {'key': 'minya', 'ar': 'المنيا', 'en': 'Minya'},
    {'key': 'assiut', 'ar': 'أسيوط', 'en': 'Assiut'},
    {'key': 'sohag', 'ar': 'سوهاج', 'en': 'Sohag'},
    {'key': 'qena', 'ar': 'قنا', 'en': 'Qena'},
    {'key': 'luxor', 'ar': 'الأقصر', 'en': 'Luxor'},
    {'key': 'aswan', 'ar': 'أسوان', 'en': 'Aswan'},
    {'key': 'red_sea', 'ar': 'البحر الأحمر', 'en': 'Red Sea'},
    {'key': 'new_valley', 'ar': 'الوادي الجديد', 'en': 'New Valley'},
    {'key': 'matrouh', 'ar': 'مطروح', 'en': 'Matrouh'},
    {'key': 'north_sinai', 'ar': 'شمال سيناء', 'en': 'North Sinai'},
    {'key': 'south_sinai', 'ar': 'جنوب سيناء', 'en': 'South Sinai'},
  ];

  static const Map<String, String> _cropAr = {
    'tomato': 'طماطم',
    'tomatoes': 'طماطم',
    'potato': 'بطاطس',
    'potatoes': 'بطاطس',
    'wheat': 'قمح',
    'cotton': 'قطن',
    'maize': 'ذرة شامية',
    'corn': 'ذرة شامية',
    'rice': 'أرز',
    'grape': 'عنب',
    'grapes': 'عنب',
    'citrus': 'موالح',
    'orange': 'برتقال',
    'lemon': 'ليمون',
    'mango': 'مانجو',
    'strawberry': 'فراولة',
    'strawberries': 'فراولة',
    'onion': 'بصل',
    'onions': 'بصل',
    'garlic': 'ثوم',
    'beans': 'فاصوليا',
    'broad_bean': 'فول بلدي',
    'cucumber': 'خيار',
    'pepper': 'فلفل',
    'eggplant': 'باذنجان',
    'watermelon': 'بطيخ',
    'cantaloupe': 'كانتالوب',
    'muskmelon': 'شمام',
    'banana': 'موز',
    'apple': 'تفاح',
    'peach': 'خوخ',
    'pomegranate': 'رمان',
    'olive': 'زيتون',
    'date': 'بلح/تمور',
    'dates': 'تمور',
    'sugarcane': 'قصب سكر',
    'clover': 'برسيم',
    'barley': 'شعير',
    'lentil': 'عدس',
    'chickpea': 'حمص',
    'soybean': 'فول صويا',
    'kidneybeans': 'فاصوليا حمراء',
    'pigeonpeas': 'لوبيا هندية',
    'mothbeans': 'لوبيا علفية',
    'mungbean': 'فول مونج',
    'blackgram': 'عدس أسود',
    'papaya': 'بابايا',
    'coconut': 'جوز هند',
    'jute': 'جوت/تيل',
    'coffee': 'بن',
    'general': 'عام',
  };

  static const Map<String, String> _jobTypeAr = {
    'general': 'عام / متعدد المهام',
    'engineer': 'مهندس زراعي',
    'agronomist': 'مهندس زراعي',
    'worker': 'عمالة زراعية',
    'labor': 'عمالة زراعية',
    'harvest': 'حصاد وجمع',
    'planting': 'زراعة وشتل',
    'spraying': 'رش ومكافحة',
    'irrigation': 'ري وتشغيل',
    'driver': 'سائق معدات/جرار',
    'supervisor': 'مشرف مزرعة',
    'technician': 'فني صيانة/ري',
    'greenhouse': 'صوب زراعية',
    'nursery': 'مشاتل',
    'packing': 'فرز وتعبئة',
    'seasonal': 'عمالة موسمية',
    'permanent': 'تعيين دائم',
  };

  static const Map<String, String> _specAr = {
    '': 'غير محدد',
    'plant_pathology': 'أمراض النبات',
    'pests': 'آفات وحشرات',
    'crops': 'محاصيل حقلية',
    'soil': 'تربة وتسميد',
    'irrigation': 'ري وصرف',
    'general': 'استشارات عامة',
  };

  static String govName(String raw, {bool isAr = true}) {
    final k = raw.trim().toLowerCase().replaceAll(' ', '_').replaceAll('-', '_');
    for (final g in govList) {
      if (g['key'] == k || g['en']!.toLowerCase() == raw.trim().toLowerCase()) {
        return isAr ? g['ar']! : g['en']!;
      }
    }
    return raw;
  }

  static String cropName(String raw, {bool isAr = true}) {
    final k = raw.trim().toLowerCase().replaceAll(' ', '_');
    if (isAr && _cropAr.containsKey(k)) return _cropAr[k]!;
    return raw;
  }

  static String jobTypeName(String raw, {bool isAr = true}) {
    final k = raw.trim().toLowerCase().replaceAll(' ', '_');
    if (isAr && _jobTypeAr.containsKey(k)) return _jobTypeAr[k]!;
    return raw;
  }

  static String specName(String raw, {bool isAr = true}) {
    if (!isAr) return raw.isEmpty ? 'General' : raw.replaceAll('_', ' ');
    return _specAr[raw] ?? raw;
  }

  static List<Map<String, String>> get jobTypes => const [
        {'key': 'general', 'ar': 'عام / متعدد المهام'},
        {'key': 'engineer', 'ar': 'مهندس زراعي'},
        {'key': 'harvest', 'ar': 'حصاد وجمع'},
        {'key': 'planting', 'ar': 'زراعة وشتل'},
        {'key': 'spraying', 'ar': 'رش ومكافحة'},
        {'key': 'irrigation', 'ar': 'ري وتشغيل'},
        {'key': 'driver', 'ar': 'سائق معدات/جرار'},
        {'key': 'supervisor', 'ar': 'مشرف مزرعة'},
        {'key': 'packing', 'ar': 'فرز وتعبئة'},
      ];

  static List<Map<String, String>> get specialties => const [
        {'key': 'general', 'ar': 'استشارات عامة'},
        {'key': 'plant_pathology', 'ar': 'أمراض النبات'},
        {'key': 'pests', 'ar': 'آفات وحشرات'},
        {'key': 'crops', 'ar': 'محاصيل حقلية'},
        {'key': 'soil', 'ar': 'تربة وتسميد'},
        {'key': 'irrigation', 'ar': 'ري وصرف'},
      ];
}
