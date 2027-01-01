import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/api.dart';
import '../theme.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final AudioPlayer _player = AudioPlayer();
  final List<Map<String, String>> _messages = [
    {
      'role': 'model',
      'text': 'أهلاً بحضرتك يا فندم في مساعد ثمار الذكي! اسألني عن الري، التسميد، الطقس، مواعيد الزراعة في مصر، أو أي خدمة في المنصة.',
    }
  ];
  bool _busy = false;
  int? _playingIdx;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingIdx = null);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    _player.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _busy) return;
    _ctrl.clear();
    setState(() {
      _messages.add({'role': 'user', 'text': text});
      _busy = true;
    });
    _scrollToEnd();
    try {
      final hist = _messages.length > 1 ? _messages.sublist(1, _messages.length - 1) : <Map<String, String>>[];
      final reply = await ThimarApi.instance.chat(text, hist);
      if (!mounted) return;
      setState(() => _messages.add({'role': 'model', 'text': reply}));
    } catch (_) {
      if (mounted) {
        setState(() => _messages.add({
              'role': 'model',
              'text': 'عذراً يا فندم، تعذر الاتصال بالمساعد حالياً. جرّب مرة تانية.',
            }));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _scrollToEnd();
      }
    }
  }

  Future<void> _toggleListen(int idx, String text) async {
    if (_playingIdx == idx) {
      await _player.stop();
      setState(() => _playingIdx = null);
      return;
    }
    setState(() => _playingIdx = idx);
    try {
      await _player.play(UrlSource(ThimarApi.instance.ttsUrl(text)));
    } catch (_) {
      if (mounted) setState(() => _playingIdx = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chips = ['أفضل وقت للرش؟', 'ري الطماطم في الصيف', 'مواعيد زراعة القمح', 'إزاي أستخدم مستشار التربة؟'];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            SvgPicture.asset('assets/logo.svg', width: 32, height: 32),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('مساعد ثمار الذكي', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.1)),
                Row(
                  children: [
                    Icon(Icons.circle, color: Color(0xFF69E6A6), size: 8),
                    SizedBox(width: 4),
                    Text('متصل الآن • مستشار زراعي', style: TextStyle(fontSize: 11, color: Colors.white70)),
                  ],
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'محادثة جديدة',
            onPressed: () async {
              await _player.stop();
              setState(() {
                _playingIdx = null;
                _messages.removeRange(1, _messages.length);
              });
            },
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              itemCount: _messages.length + (_busy ? 1 : 0),
              itemBuilder: (_, i) {
                if (i == _messages.length) {
                  return Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark ? ThimarTheme.surfaceDark : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text('جاري تحضير الإجابة...', style: TextStyle(fontSize: 13, color: ThimarTheme.mutedLight)),
                        ],
                      ),
                    ),
                  );
                }
                final m = _messages[i];
                final isUser = m['role'] == 'user';
                return Align(
                  alignment: isUser ? Alignment.centerLeft : Alignment.centerRight,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
                    decoration: BoxDecoration(
                      color: isUser
                          ? ThimarTheme.emerald
                          : isDark
                              ? ThimarTheme.surfaceDark
                              : Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(16),
                        topRight: const Radius.circular(16),
                        bottomLeft: Radius.circular(isUser ? 4 : 16),
                        bottomRight: Radius.circular(isUser ? 16 : 4),
                      ),
                      border: isUser ? null : Border.all(color: isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m['text'] ?? '',
                          style: TextStyle(
                            color: isUser ? Colors.white : null,
                            fontSize: 14,
                            height: 1.55,
                          ),
                        ),
                        if (!isUser && i > 0) ...[
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () => _toggleListen(i, m['text'] ?? ''),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF173127) : ThimarTheme.emeraldSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _playingIdx == i ? Icons.stop_rounded : Icons.volume_up_rounded,
                                    size: 15,
                                    color: ThimarTheme.emeraldBright,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _playingIdx == i ? 'إيقاف' : 'استمع',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: ThimarTheme.emeraldBright,
                                    ),
                                  ),
                                ],
                              ),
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: chips
                  .map((c) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _send(c),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                            decoration: BoxDecoration(
                              color: isDark ? ThimarTheme.surfaceDarkElevated : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.auto_awesome, size: 14, color: isDark ? ThimarTheme.goldLight : ThimarTheme.emerald),
                                const SizedBox(width: 5),
                                Text(
                                  c,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ))
                  .toList(),
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: isDark ? ThimarTheme.surfaceDark : Colors.white,
                border: Border(top: BorderSide(color: isDark ? ThimarTheme.borderDark : ThimarTheme.borderLight)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: const InputDecoration(
                        hintText: 'اكتب سؤالك الزراعي هنا...',
                        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _busy ? null : () => _send(_ctrl.text),
                    icon: const Icon(Icons.send_rounded, size: 21),
                    style: IconButton.styleFrom(
                      backgroundColor: ThimarTheme.emerald,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
