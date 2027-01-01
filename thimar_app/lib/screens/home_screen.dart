import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/api.dart';
import '../theme.dart';

class HomeScreen extends StatefulWidget {
  final void Function(int tabIndex) onNavigate;
  const HomeScreen({super.key, required this.onNavigate});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int? _classes;
  int _supplies = 32;
  int _jobs = 14;
  int _market = 9;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ThimarApi.instance.getHealth(),
        ThimarApi.instance.getSupplies(),
        ThimarApi.instance.getJobs(),
        ThimarApi.instance.getMarket(),
      ]);
      if (!mounted) return;
      final h = results[0] as Map<String, dynamic>?;
      setState(() {
        _classes = (h?['num_classes'] as num?)?.toInt() ?? 90;
        _supplies = (results[1] as List).length;
        _jobs = (results[2] as List).length;
        _market = (results[3] as List).length;
      });
    } catch (_) {
      // keep defaults offline
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RefreshIndicator(
      onRefresh: _loadStats,
      color: ThimarTheme.emerald,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          // Sleek emerald hero card with crisp vector Thimar logo
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [ThimarTheme.emeraldDeep, ThimarTheme.emeraldBright],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: ThimarTheme.emeraldDeep.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SvgPicture.asset('assets/logo.svg', width: 46, height: 46),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ثِمَار',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'المنصة الرقمية للزراعة في مصر',
                            style: TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'تشخيص أدق. قرار أسرع. محصول أكبر.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'صوّر ورقة النبات بكاميرا موبايلك وخد تشخيص وخطة رعاية مسموعة بصوت مصري طبيعي خلال ثوانٍ.',
                  style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.5),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => widget.onNavigate(1),
                    icon: const Icon(Icons.document_scanner_rounded),
                    label: const Text('افحص ورقة نبات الآن'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ThimarTheme.goldLight,
                      foregroundColor: ThimarTheme.emeraldDeep,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Live stats row
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.1,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _statCard('${_classes ?? 90}', 'حالة ومرض مدعوم', Icons.biotech_rounded, isDark),
              _statCard('$_supplies', 'منفذ وسماد وتقاوي', Icons.storefront_rounded, isDark),
              _statCard('$_jobs', 'فرصة عمل زراعية', Icons.work_rounded, isDark),
              _statCard('$_market', 'إعلان بالسوق المباشر', Icons.shopping_bag_rounded, isDark),
            ],
          ),
          const SizedBox(height: 20),

          const Text(
            'وصول سريع للخدمات',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          _actionTile(
            icon: Icons.camera_alt_rounded,
            title: 'تشخيص الورقة والصوت المصري',
            sub: 'صوّر الورقة مباشرة واستمع لخطة الرعاية والعلاج كاملة',
            onTap: () => widget.onNavigate(1),
          ),
          const SizedBox(height: 10),
          _actionTile(
            icon: Icons.smart_toy_rounded,
            title: 'مساعد ثمار الذكي',
            sub: 'اسأل في الري والتسميد والطقس ومواعيد الزراعة في مصر',
            onTap: () => widget.onNavigate(2),
          ),
          const SizedBox(height: 10),
          _actionTile(
            icon: Icons.grid_view_rounded,
            title: 'الأسمدة والتقاوي والسوق والوظائف',
            sub: 'مديريات الزراعة بأرقام الاتصال المباشر + الطقس الحي',
            onTap: () => widget.onNavigate(3),
          ),
          const SizedBox(height: 10),
          _actionTile(
            icon: Icons.support_agent_rounded,
            title: 'استشارات المهندسين وحسابي',
            sub: 'مجانية لفترة محدودة — تابع حالاتك مع مهندسين معتمدين',
            onTap: () => widget.onNavigate(4),
          ),
          if (_loading) ...[
            const SizedBox(height: 12),
            const Center(child: LinearProgressIndicator(minHeight: 2)),
          ],
        ],
      ),
    );
  }

  Widget _statCard(String val, String label, IconData icon, bool isDark) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF162D23) : ThimarTheme.emeraldSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: ThimarTheme.emeraldBright, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(val, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white60 : ThimarTheme.mutedLight,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String sub,
    required VoidCallback onTap,
  }) {
    return Card(
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: ThimarTheme.emeraldSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: ThimarTheme.emerald),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 12.5)),
        trailing: const Icon(Icons.chevron_left_rounded),
      ),
    );
  }
}
