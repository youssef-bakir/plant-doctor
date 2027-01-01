class ThimarL10n {
  final bool isAr;
  const ThimarL10n(this.isAr);

  String t(String ar, String en) => isAr ? ar : en;

  String get appName => isAr ? 'ثِمَار' : 'Thimar';
  String get tagline => isAr ? 'المنصة الرقمية للزراعة في مصر' : 'Egypt’s Digital Agriculture Platform';

  // Bottom navigation
  String get navHome => isAr ? 'الرئيسية' : 'Home';
  String get navDiagnose => isAr ? 'تشخيص' : 'Scan';
  String get navAssistant => isAr ? 'المساعد' : 'Assistant';
  String get navServices => isAr ? 'الخدمات' : 'Services';
  String get navAccount => isAr ? 'حسابي' : 'Account';
  String get navEngineer => isAr ? 'المهندس' : 'Engineer';
  String get navAdmin => isAr ? 'الإدارة' : 'Admin';

  // Home
  String get heroPill => isAr ? 'ذكاء اصطناعي + مهندسون معتمدون' : 'AI Diagnosis + Certified Engineers';
  String get heroTitle => isAr ? 'تشخيص أدق. قرار أسرع.\nمحصول أكبر.' : 'Sharper Diagnosis. Faster Action.\nBigger Harvest.';
  String get heroSub => isAr
      ? 'صوّر ورقة النبات وخد خطة علاج ورعاية كاملة ومسموعة بصوت مصري طبيعي خلال ثوانٍ.'
      : 'Snap a leaf photo and get a complete care and treatment plan read aloud in seconds.';
  String get heroScan => isAr ? 'افحص ورقة الآن' : 'Scan a Leaf';
  String get heroAsk => isAr ? 'اسأل ثمار' : 'Ask Thimar';
  String get howItWorks => isAr ? 'كيف تبدأ في 3 خطوات؟' : 'Start in 3 Easy Steps';
  String get step1 => isAr ? 'صوّر الورقة' : 'Snap Leaf';
  String get step2 => isAr ? 'اعرف الحل' : 'Get Plan';
  String get step3 => isAr ? 'استشر مهندس' : 'Ask Engineer';
  String get allServices => isAr ? 'خدمات ثمار' : 'Thimar Services';
  String get seeAll => isAr ? 'عرض الكل (7)' : 'View All (7)';
  String get freePromoTitle => isAr ? 'استشارة مهندس زراعي مجانية مؤقتاً' : 'Free Engineer Consultations (Limited Time)';
  String get freePromoSub => isAr
      ? 'ارسل صورتك لمهندس معتمد وتابع الرد في محادثة مباشرة.'
      : 'Send your leaf photo to a certified agronomist and chat directly.';

  // Services Hub
  String get servicesHubTitle => isAr ? 'جميع خدمات ثمار' : 'All Thimar Services';
  String get servicesHubSub => isAr
      ? 'اختر أي خدمة لفتح صفحتها الكاملة مع شرح مبسط لطريقة الاستخدام.'
      : 'Tap any service to open its dedicated page with a quick usage guide.';
  String get howToUse => isAr ? 'كيف تستخدم هذه الخدمة؟' : 'How to use this service?';
  String get openService => isAr ? 'افتح الخدمة' : 'Open';
}
