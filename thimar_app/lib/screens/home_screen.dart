import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../helpers/location_helper.dart';
import '../helpers/tr_maps.dart';
import '../l10n.dart';
import '../services/api.dart';
import '../theme.dart';
import 'chat_screen.dart';
import 'consult_detail_screen.dart';
import 'services_screen.dart';

class HomeScreen extends StatefulWidget {
  final bool isAr;
  final VoidCallback onToggleLang;
  final void Function(int tabIndex) onNavigate;
  const HomeScreen({
    super.key,
    required this.isAr,
    required this.onToggleLang,
    required this.onNavigate,
  });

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
  Map<String, dynamic>? _liveWeather;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadGpsWeather();
  }

  Future<void> _loadGpsWeather() async {
    try {
      final pos = await LocationHelper.tryGetPosition();
      final w = pos != null
          ? await ThimarApi.instance.getWeatherByCoords(pos.latitude, pos.longitude)
          : await ThimarApi.instance.getWeather('cairo');
      if (mounted) setState(() => _liveWeather = w);
    } catch (_) {}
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
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openServicePage(int sectionIndex, String title) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ServicesScreen(
          initialSection: sectionIndex,
          standalone: true,
          standaloneTitle: title,
          isAr: widget.isAr,
        ),
      ),
    );
  }

  String _notifTitle(String raw) {
    final ar = widget.isAr;
    switch (raw) {
      case 'notif_new_msg':
        return ar ? 'رسالة جديدة في استشارة' : 'New consultation message';
      case 'notif_consult_claimed':
        return ar ? 'استلم مهندس زراعي استشارتك' : 'Engineer claimed your case';
      case 'notif_consult_closed':
      case 'notif_verdict':
        return ar ? 'تم الرد النهائي على استشارتك' : 'Final verdict received';
      case 'notif_claim_request':
      case 'notif_new_request':
        return ar ? 'طلب مراجعة من مهندس زراعي' : 'Engineer requested to review';
      case 'notif_accepted':
        return ar ? 'وافق المزارع على طلبك للاستشارة!' : 'Farmer accepted your claim request!';
      case 'notif_rejected':
        return ar ? 'تم اختيار مهندس آخر للاستشارة' : 'Another engineer was selected';
      case 'notif_engineer_approved':
        return ar ? 'تم اعتماد حسابك كمهندس زراعي' : 'Your engineer account is approved';
      default:
        return raw;
    }
  }

  Future<void> _openNotifications() async {
    final ar = widget.isAr;
    if (ThimarApi.instance.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ar ? 'سجّل دخولك من تبويب «حسابي» لعرض التنبيهات.' : 'Log in from Account tab to see notifications.')),
      );
      return;
    }
    // Always fetch fresh notifications when bell is tapped!
    final nd = await ThimarApi.instance.getNotifications();
    if (!mounted) return;
    setState(() {
      _notifs = (nd['notifications'] as List<dynamic>?) ?? [];
      _unread = (nd['unread_count'] as num?)?.toInt() ?? 0;
    });

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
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
                  Text(ar ? 'التنبيهات' : 'Notifications', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  if (_unread > 0)
                    TextButton(
                      onPressed: () async {
                        await ThimarApi.instance.markNotificationsRead();
                        if (mounted) {
                          setState(() => _unread = 0);
                          Navigator.pop(ctx);
                        }
                      },
                      child: Text(ar ? 'تحديد الكل كمقروء' : 'Mark all read'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_notifs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: Text(ar ? 'لا توجد تنبيهات جديدة حالياً.' : 'No notifications right now.')),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 380),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _notifs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final n = _notifs[i] as Map<String, dynamic>;
                      final nid = (n['id'] as num?)?.toInt();
                      final isRead = n['is_read'] == true || n['is_read'] == 1;
                      final link = (n['link'] ?? '').toString();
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
                          _notifTitle((n['title'] ?? n['message'] ?? '').toString()),
                          style: TextStyle(fontSize: 13.5, fontWeight: isRead ? FontWeight.w600 : FontWeight.w800),
                        ),
                        subtitle: (n['body'] ?? '').toString().isNotEmpty
                            ? Text(n['body'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))
                            : null,
                        onTap: () async {
                          if (!isRead && nid != null) {
                            await ThimarApi.instance.markNotificationsRead(id: nid);
                            if (mounted) {
                              setState(() {
                                _unread = (_unread - 1).clamp(0, 999);
                              });
                            }
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          // Deep-link straight to the consultation if link has `?id=123`
                          final m = RegExp(r'id=(\d+)').firstMatch(link);
                          if (m != null) {
                            final cid = int.tryParse(m.group(1)!);
                            if (cid != null) {
                              final c = await ThimarApi.instance.getConsultationById(cid);
                              if (c != null && mounted) {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ConsultDetailScreen(
                                      initialCase: c,
                                      isAr: ar,
                                      onChanged: _loadData,
                                    ),
                                  ),
                                );
                                return;
                              }
                            }
                          }
                          widget.onNavigate(2);
                        },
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
    final l10n = ThimarL10n(widget.isAr);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ThimarApi.instance.currentUser;
    final role = (user?['role'] ?? '').toString();
    final firstName = (user?['full_name'] ?? user?['username'] ?? '').toString().trim().split(' ').first;
    final muted = isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: ThimarTheme.emeraldDeep,
        toolbarHeight: 64,
        title: Row(
          children: [
            SvgPicture.asset('assets/logo.svg', width: 35, height: 35),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.appName, style: const TextStyle(fontSize: 18.5, fontWeight: FontWeight.w800, height: 1.1)),
                  Text(
                    firstName.isNotEmpty
                        ? (widget.isAr ? 'أهلاً، $firstName' : 'Welcome, $firstName')
                        : l10n.tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // AR / EN language toggle pill (default Arabic)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: widget.onToggleLang,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.language_rounded, size: 15, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      widget.isAr ? 'EN' : 'ع',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: widget.isAr ? 'التنبيهات' : 'Notifications',
                onPressed: _openNotifications,
                icon: const Icon(Icons.notifications_outlined, size: 24),
              ),
              if (_unread > 0)
                Positioned(
                  top: 10,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: ThimarTheme.goldLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _unread > 9 ? '9+' : '$_unread',
                      style: const TextStyle(color: ThimarTheme.emeraldDeep, fontSize: 10, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: ThimarTheme.emerald,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // Executive emerald hero banner
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [ThimarTheme.emeraldDeep, ThimarTheme.emerald, ThimarTheme.emeraldBright],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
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
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.auto_awesome, color: ThimarTheme.goldLight, size: 14),
                        const SizedBox(width: 5),
                        Text(
                          l10n.heroPill,
                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.heroTitle,
                    style: const TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w800, height: 1.3),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.heroSub,
                    style: const TextStyle(color: Colors.white70, fontSize: 13.3, height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          onPressed: () => widget.onNavigate(1),
                          icon: const Icon(Icons.document_scanner_rounded, size: 20),
                          label: Text(l10n.heroScan),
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
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) => const ChatScreen()),
                            );
                          },
                          icon: const Icon(Icons.smart_toy_outlined, size: 19, color: Colors.white),
                          label: Text(l10n.heroAsk, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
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

                  // Auto-GPS Live Weather Mini-Card
                  if (_liveWeather != null) ...[
                    Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _openServicePage(2, widget.isAr ? 'الطقس الحي للرش والري' : 'Live Weather'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1A3344) : ThimarTheme.infoSoft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  _liveWeather!['location_source'] == 'gps' ? Icons.my_location_rounded : Icons.wb_sunny_rounded,
                                  color: isDark ? const Color(0xFF7EC5F0) : ThimarTheme.info,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${ThimarTr.govName((_liveWeather!['gov'] ?? '').toString(), isAr: widget.isAr)} • ${_liveWeather!['temperature_c'] ?? '--'}° م',
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                                    ),
                                    Text(
                                      widget.isAr
                                          ? 'مؤشر الرش: ${_liveWeather!['spray_score'] ?? '--'}/100  •  رطوبة ${_liveWeather!['humidity_pct'] ?? '--'}%'
                                          : 'Spray Score: ${_liveWeather!['spray_score'] ?? '--'}/100  •  RH ${_liveWeather!['humidity_pct'] ?? '--'}%',
                                      style: TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_left_rounded),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Role-specific quick access banner for Engineer / Admin
                  if (role == 'engineer' || role == 'admin') ...[
                    Card(
                      color: isDark ? const Color(0xFF173127) : ThimarTheme.emeraldSoft,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: ThimarTheme.emerald,
                          child: Icon(
                            role == 'admin' ? Icons.admin_panel_settings_rounded : Icons.engineering_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          role == 'admin'
                              ? (widget.isAr ? 'لوحة تحكم الإدارة جاهزة' : 'Admin Dashboard Ready')
                              : (widget.isAr ? 'لوحة المهندس الزراعي جاهزة' : 'Engineer Workbench Ready'),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        subtitle: Text(
                          role == 'admin'
                              ? (widget.isAr ? 'اعتماد المهندسين، الاستشارات والرسائل' : 'Approve engineers, review cases & messages')
                              : (widget.isAr ? 'استلام الاستشارات، الشات، والقرار النهائي' : 'Claim cases, chat & submit verdicts'),
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => widget.onNavigate(4),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 3-step onboarding strip
                  Text(l10n.howItWorks, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _stepPill('1', l10n.step1, Icons.camera_alt_rounded, isDark),
                      const SizedBox(width: 8),
                      _stepPill('2', l10n.step2, Icons.hearing_rounded, isDark),
                      const SizedBox(width: 8),
                      _stepPill('3', l10n.step3, Icons.support_agent_rounded, isDark),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 4 live stats
                  GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.25,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _statCard('$_classes', widget.isAr ? 'حالة ومرض مدعوم' : 'Supported Cases', Icons.biotech_rounded, ThimarTheme.emeraldBright, isDark),
                      _statCard('$_supplies', widget.isAr ? 'سماد وتقاوي ومنفذ' : 'Supplies & Outlets', Icons.storefront_rounded, ThimarTheme.gold, isDark),
                      _statCard('$_jobs', widget.isAr ? 'فرصة عمل زراعية' : 'Farm Jobs', Icons.work_rounded, ThimarTheme.info, isDark),
                      _statCard('$_market', widget.isAr ? 'عرض في السوق' : 'Market Listings', Icons.shopping_bag_rounded, const Color(0xFF7B4B94), isDark),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Services section header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.allServices, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      TextButton(
                        onPressed: () => widget.onNavigate(3),
                        child: Text(l10n.seeAll),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.25,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _serviceTile(
                        title: widget.isAr ? 'تشخيص الورقة' : 'Leaf Diagnosis',
                        sub: widget.isAr ? 'صورة + صوت مصري' : 'AI + audio plan',
                        icon: Icons.camera_alt_rounded,
                        color: ThimarTheme.emerald,
                        bg: ThimarTheme.emeraldSoft,
                        onTap: () => widget.onNavigate(1),
                      ),
                      _serviceTile(
                        title: widget.isAr ? 'مستشار التربة' : 'Soil Advisor',
                        sub: widget.isAr ? 'أنسب 3 محاصيل' : 'Top 3 crops (NPK)',
                        icon: Icons.grass_rounded,
                        color: ThimarTheme.gold,
                        bg: ThimarTheme.goldSoft,
                        onTap: () => _openServicePage(1, widget.isAr ? 'مستشار التربة والمحاصيل' : 'Soil Advisor'),
                      ),
                      _serviceTile(
                        title: widget.isAr ? 'الطقس الحي' : 'Live Weather',
                        sub: widget.isAr ? 'مؤشر الرش والري' : 'Spray & irrigation',
                        icon: Icons.wb_sunny_rounded,
                        color: ThimarTheme.info,
                        bg: ThimarTheme.infoSoft,
                        onTap: () => _openServicePage(2, widget.isAr ? 'الطقس الحي للرش والري' : 'Live Weather'),
                      ),
                      _serviceTile(
                        title: widget.isAr ? 'التقويم الزراعي' : 'Crop Calendar',
                        sub: widget.isAr ? 'مواسم مصر كاملة' : 'Egypt seasons',
                        icon: Icons.calendar_month_rounded,
                        color: const Color(0xFF6B3E8E),
                        bg: const Color(0xFFF3ECF8),
                        onTap: () => _openServicePage(3, widget.isAr ? 'التقويم الزراعي المصري' : 'Crop Calendar'),
                      ),
                      _serviceTile(
                        title: widget.isAr ? 'الأسمدة والتقاوي' : 'Supplies & Outlets',
                        sub: widget.isAr ? 'اتصال مباشر بالمنافذ' : 'Direct phone dial',
                        icon: Icons.storefront_rounded,
                        color: const Color(0xFF1A6B4A),
                        bg: ThimarTheme.emeraldSoft,
                        onTap: () => _openServicePage(0, widget.isAr ? 'الأسمدة والتقاوي والمنافذ' : 'Supplies & Outlets'),
                      ),
                      _serviceTile(
                        title: widget.isAr ? 'السوق والوظائف' : 'Market & Jobs',
                        sub: widget.isAr ? 'بيع مباشر وفرص عمل' : 'Direct farm trade',
                        icon: Icons.handshake_rounded,
                        color: const Color(0xFF9C4B33),
                        bg: ThimarTheme.dangerSoft,
                        onTap: () => widget.onNavigate(3),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Free consultation promo
                  InkWell(
                    onTap: () => widget.onNavigate(4),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF282112) : ThimarTheme.goldSoft,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: ThimarTheme.goldLight.withValues(alpha: 0.75)),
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
                            child: Icon(Icons.support_agent_rounded, color: isDark ? ThimarTheme.goldLight : ThimarTheme.gold, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.freePromoTitle,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                    color: isDark ? ThimarTheme.goldLight : const Color(0xFF5D3D07),
                                  ),
                                ),
                                Text(
                                  l10n.freePromoSub,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.white70 : const Color(0xFF70521B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_left_rounded, color: isDark ? ThimarTheme.goldLight : ThimarTheme.gold),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Center(
                    child: Text(
                      widget.isAr ? 'تم تطوير منصة ثمار بواسطة يوسف بكير' : 'Developed by Youssef Bakir',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: muted,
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

  Widget _stepPill(String num, String text, IconData icon, bool isDark) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 10,
                    backgroundColor: ThimarTheme.emerald,
                    child: Text(num, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 5),
                  Icon(icon, size: 18, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.8, fontWeight: FontWeight.w700),
              ),
            ],
          ),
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
                color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: isDark ? Colors.white : accent, size: 19),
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
                    style: TextStyle(fontSize: 11, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight),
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
                  color: isDark ? color.withValues(alpha: 0.24) : bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: isDark ? Colors.white : color, size: 22),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.2, height: 1.2)),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.2, color: isDark ? ThimarTheme.mutedDark : ThimarTheme.mutedLight),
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
