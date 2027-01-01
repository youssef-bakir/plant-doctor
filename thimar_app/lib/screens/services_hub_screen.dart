import 'package:flutter/material.dart';
import '../l10n.dart';
import '../theme.dart';
import 'services_screen.dart';

class ServicesHubScreen extends StatelessWidget {
  final bool isAr;
  final void Function(int tabIndex) onSwitchTab;
  const ServicesHubScreen({super.key, required this.isAr, required this.onSwitchTab});

  void _openService(BuildContext context, int sectionIndex, String title) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ServicesScreen(
          initialSection: sectionIndex,
          standalone: true,
          standaloneTitle: title,
          isAr: isAr,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = ThimarL10n(isAr);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight;

    final services = [
      {
        'title': l10n.t('تشخيص أمراض النبات بالذكاء الاصطناعي', 'AI Plant Disease Diagnosis'),
        'desc': l10n.t('صوّر ورقة النبات واحصل على تشخيص وخطة رعاية مسموعة بصوت مصري طبيعي.', 'Snap a leaf photo to get diagnosis and an audio care plan.'),
        'how': l10n.t('افتح الكاميرا ← صوّر الورقة بوضوح ← اسمع الخطة أو ابعتها لمهندس.', 'Camera → clear leaf photo → listen or ask an engineer.'),
        'icon': Icons.document_scanner_rounded,
        'color': ThimarTheme.emerald,
        'bg': ThimarTheme.emeraldSoft,
        'tab': 1,
      },
      {
        'title': l10n.t('مستشار التربة والمحاصيل', 'Soil & Crop Advisor'),
        'desc': l10n.t('أدخل خصائص التربة والمناخ (NPK و pH والحرارة) واقترح أنسب 3 محاصيل.', 'Enter NPK, pH, and climate values to get the top 3 suitable crops.'),
        'how': l10n.t('اختر نموذجاً جاهزاً أو حرّك المؤشرات ← اضغط «اقترح أنسب 3 محاصيل».', 'Pick a preset or adjust sliders → tap Recommend.'),
        'icon': Icons.grass_rounded,
        'color': ThimarTheme.gold,
        'bg': ThimarTheme.goldSoft,
        'section': 1,
      },
      {
        'title': l10n.t('الطقس الحي للرش والري', 'Live Weather for Spray & Irrigation'),
        'desc': l10n.t('توقعات 5 أيام لكل الـ 27 محافظة مع مؤشر الرش وأفضل ساعات الري.', '5-day forecast for all 27 Egyptian governorates with spray score.'),
        'how': l10n.t('اختر محافظتك ومحصولك ونوع التربة ← راجع مؤشر الرش والنصائح.', 'Pick governorate, crop & soil → check spray score & tips.'),
        'icon': Icons.wb_sunny_rounded,
        'color': ThimarTheme.info,
        'bg': ThimarTheme.infoSoft,
        'section': 2,
      },
      {
        'title': l10n.t('الأسمدة والتقاوي والمنافذ المعتمدة', 'Supplies, Seeds & Official Outlets'),
        'desc': l10n.t('دليل الأسمدة والتقاوي ومديريات الزراعة مع أرقام الاتصال المباشر.', 'Directory of seeds, fertilizers, and outlets with one-tap calling.'),
        'how': l10n.t('ابحث باسم الصنف أو المحافظة ← فلتر ← اضغط اتصال مباشر.', 'Search by item or governorate → filter → tap to call.'),
        'icon': Icons.storefront_rounded,
        'color': const Color(0xFF1A6B4A),
        'bg': ThimarTheme.emeraldSoft,
        'section': 0,
      },
      {
        'title': l10n.t('التقويم الزراعي المصري', 'Egyptian Crop Calendar'),
        'desc': l10n.t('مواعيد الزراعة والحصاد للمحاصيل الشتوية والصيفية والنيلية مع نصائح مهمة.', 'Planting & harvest windows for Winter, Summer, and Nili crops.'),
        'how': l10n.t('اختر الموسم (الشتوي/الصيفي/النيلي) ← راجع مواعيد كل محصول.', 'Filter by season → inspect crop dates & tips.'),
        'icon': Icons.calendar_month_rounded,
        'color': const Color(0xFF6B3E8E),
        'bg': const Color(0xFFF3ECF8),
        'section': 3,
      },
      {
        'title': l10n.t('فرص العمل الزراعية', 'Agricultural Jobs'),
        'desc': l10n.t('وظائف للمهندسين الزراعيين والعمالة اليومية مع الأجر والتواصل المباشر.', 'Jobs for agronomists and farm workers with wage and direct phone.'),
        'how': l10n.t('تصفّح الوظائف المتاحة ← اضغط «تواصل هاتفياً» للتقديم مباشرة.', 'Browse open roles → tap Call to apply directly.'),
        'icon': Icons.work_rounded,
        'color': const Color(0xFF0E6E8A),
        'bg': const Color(0xFFE4F3F7),
        'section': 4,
      },
      {
        'title': l10n.t('السوق الزراعي المباشر', 'Direct Farm Market'),
        'desc': l10n.t('عروض بيع المحاصيل مباشرة من المزارع مع السعر والكمية ورقم البائع.', 'Direct crop listings with prices, quantities, and seller phone.'),
        'how': l10n.t('راجع المحصول والكمية والسعر ← اضغط «اتصال بالبائع».', 'Review crop, qty & price → tap Call Seller.'),
        'icon': Icons.shopping_bag_rounded,
        'color': const Color(0xFF9C4B33),
        'bg': ThimarTheme.dangerSoft,
        'section': 5,
      },
      {
        'title': l10n.t('دليل الأمراض والمحاصيل المدعومة', 'Supported Diseases Encyclopedia'),
        'desc': l10n.t('تصفّح أكثر من 90 مرض وحالة نباتية مدعومة وابحث في أعراضها فوراً.', 'Search 90+ supported plant diseases and read key symptoms.'),
        'how': l10n.t('اكتب اسم المحصول أو المرض في البحث ← اضغط على الحالة لعرض الأعراض.', 'Search crop or disease → expand for symptoms.'),
        'icon': Icons.menu_book_rounded,
        'color': const Color(0xFF3E6B48),
        'bg': ThimarTheme.emeraldSoft,
        'section': 6,
      },
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.servicesHubTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [ThimarTheme.emeraldDeep, ThimarTheme.emeraldBright],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t('كل أدواتك الزراعية في مكان واحد', 'All Your Farm Tools in One Place'),
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.servicesHubSub,
                  style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ...services.map((s) {
            final color = s['color'] as Color;
            final bg = s['bg'] as Color;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    if (s.containsKey('tab')) {
                      onSwitchTab(s['tab'] as int);
                    } else {
                      _openService(context, s['section'] as int, s['title'] as String);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: isDark ? color.withValues(alpha: 0.24) : bg,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(s['icon'] as IconData, color: isDark ? Colors.white : color, size: 25),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s['title'] as String, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, height: 1.25)),
                                  const SizedBox(height: 4),
                                  Text(s['desc'] as String, style: TextStyle(fontSize: 12.8, height: 1.45, color: muted)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.bgLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.tips_and_updates_outlined, size: 15, color: isDark ? ThimarTheme.goldLight : ThimarTheme.emerald),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  s['how'] as String,
                                  style: TextStyle(
                                    fontSize: 11.8,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: isAr ? Alignment.centerLeft : Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                l10n.openService,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Icon(
                                isAr ? Icons.arrow_back_ios_new_rounded : Icons.arrow_forward_ios_rounded,
                                size: 14,
                                color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                              ),
                            ],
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
      ),
    );
  }
}
