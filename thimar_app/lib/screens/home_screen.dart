import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/api.dart';
import '../theme.dart';

class HomeScreen extends StatefulWidget {
  final void Function(int tabIndex, {int serviceIndex}) onNavigate;
  const HomeScreen({super.key, required this.onNavigate});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _classes = 90;
  int _supplies = 32;
  int _jobs = 14;
  int _market = 9;
  int _unread = 0;
  bool _loading = true;
  List<dynamic> _notifs = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ThimarApi.instance.getHealth(),
        ThimarApi.instance.getSupplies(),
        ThimarApi.instance.getJobs(),
        ThimarApi.instance.getMarket(),
        if (ThimarApi.instance.currentUser != null) ThimarApi.instance.getNotifications(),
      ]);
      if (!mounted) return;
      final h = results[0] as Map<String, dynamic>?;
      setState(() {
        _classes = (h?['num_classes'] as num?)?.toInt() ?? 90;
        _supplies = (results[1] as List).length;
        _jobs = (results[2] as List).length;
        _market = (results[3] as List).length;
        if (results.length > 4) {
          final nd = results[4] as Map<String, dynamic>;
          _notifs = (nd['notifications'] as List<dynamic>?) ?? [];
          _unread = (nd['unread_count'] as num?)?.toInt() ?? 0;
        } else {
          _notifs = [];
          _unread = 0;
        }
      });
    } catch (_) {
      // Keep graceful defaults when offline.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _notifTitleAr(String raw) {
    switch (raw) {
      case 'notif_new_msg':
        return 'رسالة جديدة في استشارة';
      case 'notif_consult_claimed':
        return 'استلم مهندس زراعي استشارتك';
      case 'notif_consult_closed':
        return 'تم الرد النهائي على استشارتك';
      case 'notif_claim_request':
        return 'طلب مراجعة من مهندس زراعي';
      case 'notif_engineer_approved':
        return 'تم اعتماد حسابك كمهندس زراعي';
      default:
        return raw;
    }
  }

  Future<void> _openNotifications() async {
    if (ThimarApi.instance.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل دخولك من تبويب «حسابي» لعرض التنبيهات.')),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('التنبيهات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  if (_unread > 0)
                    TextButton(
                      onPressed: () async {
                        await ThimarApi.instance.markNotificationsRead();
                        if (mounted) {
                          setState(() => _unread = 0);
                          Navigator.pop(ctx);
                        }
                      },
                      child: const Text('تحديد الكل كمقروء'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_notifs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: Text('لا توجد تنبيهات جديدة حالياً.')),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _notifs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final n = _notifs[i] as Map<String, dynamic>;
                      final isRead = n['is_read'] == true || n['is_read'] == 1;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        leading: CircleAvatar(
                          backgroundColor: isRead ? ThimarTheme.emeraldSoft : ThimarTheme.goldSoft,
                          child: Icon(
                            isRead ? Icons.notifications_none : Icons.notifications_active,
                            color: isRead ? ThimarTheme.emerald : ThimarTheme.gold,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          _notifTitleAr((n['title'] ?? n['message'] ?? 'تنبيه').toString()),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: isRead ? FontWeight.w600 : FontWeight.w800,
                          ),
                        ),
                        subtitle: n['body'] != null ? Text(n['body'].toString(), style: const TextStyle(fontSize: 12)) : null,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ThimarApi.instance.currentUser;
    final firstName = (user?['full_name'] ?? user?['username'] ?? '').toString().trim().split(' ').first;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: ThimarTheme.emeraldDeep,
        toolbarHeight: 62,
        title: Row(
          children: [
            SvgPicture.asset('assets/logo.svg', width: 34, height: 34),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ثِمَار', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.1)),
                Text(
                  firstName.isNotEmpty ? 'أهلاً، $firstName' : 'منصتك الزراعية الذكية',
                  style: const TextStyle(fontSize: 11.5, color: Colors.white70, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  tooltip: 'التنبيهات',
                  onPressed: _openNotifications,
                  icon: const Icon(Icons.notifications_outlined, size: 25),
                ),
                if (_unread > 0)
                  Positioned(
                    top: 9,
                    right: 9,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: ThimarTheme.goldLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _unread > 9 ? '9+' : '$_unread',
                        style: const TextStyle(
                          color: ThimarTheme.emeraldDeep,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: ThimarTheme.emerald,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // Curved emerald hero banner
            Container(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 22),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [ThimarTheme.emeraldDeep, ThimarTheme.emerald, ThimarTheme.emeraldBright],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome, color: ThimarTheme.goldLight, size: 15),
                        SizedBox(width: 5),
                        Text(
                          'ذكاء اصطناعي + استشارة مهندسين معتمدين',
                          style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'تشخيص أدق. قرار أسرع.\nمحصول أكبر.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      height: 1.32,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'صوّر ورقة النبات وخد خطة علاج ورعاية كاملة ومسموعة بصوت مصري طبيعي في ثوانٍ.',
                    style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          onPressed: () => widget.onNavigate(1),
                          icon: const Icon(Icons.document_scanner_rounded, size: 20),
                          label: const Text('افحص ورقة الآن'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ThimarTheme.goldLight,
                            foregroundColor: ThimarTheme.emeraldDeep,
                            minimumSize: const Size(0, 48),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: OutlinedButton.icon(
                          onPressed: () => widget.onNavigate(2),
                          icon: const Icon(Icons.smart_toy_outlined, size: 19, color: Colors.white),
                          label: const Text('اسأل ثمار', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white.withValues(alpha: 0.12),
                            foregroundColor: Colors.white,
                            side: BorderSide(color: Colors.white.withValues(alpha: 0.6)),
                            minimumSize: const Size(0, 48),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: LinearProgressIndicator(minHeight: 2.5, borderRadius: BorderRadius.all(Radius.circular(4))),
                    ),

                  // 4 live stat tiles
                  GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.25,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _statCard('$_classes', 'مرض وحالة مدعومة', Icons.biotech_rounded, ThimarTheme.emeraldBright, isDark),
                      _statCard('$_supplies', 'سماد وتقاوي ومنفذ', Icons.storefront_rounded, ThimarTheme.gold, isDark),
                      _statCard('$_jobs', 'فرصة عمل زراعية', Icons.work_rounded, ThimarTheme.info, isDark),
                      _statCard('$_market', 'عرض في السوق', Icons.shopping_bag_rounded, const Color(0xFF7B4B94), isDark),
                    ],
                  ),

                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('جميع خدمات المنصة', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800)),
                      TextButton(
                        onPressed: () => widget.onNavigate(3, serviceIndex: 0),
                        child: const Text('عرض الكل'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Complete 2x3 Super-App Services Grid
                  GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.25,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _serviceTile(
                        title: 'تشخيص النبات',
                        sub: 'صورة + صوت مصري',
                        icon: Icons.camera_alt_rounded,
                        color: ThimarTheme.emerald,
                        bg: ThimarTheme.emeraldSoft,
                        onTap: () => widget.onNavigate(1),
                      ),
                      _serviceTile(
                        title: 'مستشار التربة',
                        sub: 'تحليل NPK والحموضة',
                        icon: Icons.grass_rounded,
                        color: const Color(0xFF8A5A12),
                        bg: ThimarTheme.goldSoft,
                        onTap: () => widget.onNavigate(3, serviceIndex: 1),
                      ),
                      _serviceTile(
                        title: 'الطقس الحي',
                        sub: 'توقعات وتوصيات رش',
                        icon: Icons.wb_sunny_rounded,
                        color: ThimarTheme.info,
                        bg: ThimarTheme.infoSoft,
                        onTap: () => widget.onNavigate(3, serviceIndex: 2),
                      ),
                      _serviceTile(
                        title: 'التقويم الزراعي',
                        sub: 'مواسم الزراعة بمصر',
                        icon: Icons.calendar_month_rounded,
                        color: const Color(0xFF6B3E8E),
                        bg: const Color(0xFFF3ECF8),
                        onTap: () => widget.onNavigate(3, serviceIndex: 3),
                      ),
                      _serviceTile(
                        title: 'الأسمدة والتقاوي',
                        sub: 'منافذ بأرقام مباشرة',
                        icon: Icons.local_shipping_rounded,
                        color: const Color(0xFF1A6B4A),
                        bg: ThimarTheme.emeraldSoft,
                        onTap: () => widget.onNavigate(3, serviceIndex: 0),
                      ),
                      _serviceTile(
                        title: 'السوق والوظائف',
                        sub: 'بيع مباشر وفرص عمل',
                        icon: Icons.handshake_rounded,
                        color: const Color(0xFF9C4B33),
                        bg: ThimarTheme.dangerSoft,
                        onTap: () => widget.onNavigate(3, serviceIndex: 4),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),
                  // Promo banner for free engineer consultation
                  InkWell(
                    onTap: () => widget.onNavigate(4),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF282112) : ThimarTheme.goldSoft,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: ThimarTheme.goldLight.withValues(alpha: 0.7)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: ThimarTheme.goldLight.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.support_agent_rounded, color: ThimarTheme.gold, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'استشارة مهندس زراعي مجانية مؤقتاً',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                    color: isDark ? ThimarTheme.goldLight : const Color(0xFF5D3D07),
                                  ),
                                ),
                                Text(
                                  'ارسل صورتك لمهندس معتمد وتابع الرد في محادثة مباشرة.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.white70 : const Color(0xFF70521B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_left_rounded, color: ThimarTheme.gold),
                        ],
                      ),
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

  Widget _statCard(String val, String label, IconData icon, Color accent, bool isDark) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.2 : 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: accent, size: 19),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(val, style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, height: 1.1)),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : ThimarTheme.mutedLight),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _serviceTile({
    required String title,
    required String sub,
    required IconData icon,
    required Color color,
    required Color bg,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isDark ? color.withValues(alpha: 0.22) : bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: isDark ? Colors.white : color, size: 22),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, height: 1.2)),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white60 : ThimarTheme.mutedLight),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
