import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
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
        setState(() => _messages.add({'role': 'model', 'text': 'عذراً يا فندم، تعذر الاتصال بالمساعد حالياً. جرّب مرة تانية.'}));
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
    final chips = ['أفضل وقت للرش؟', 'نصائح ري الطماطم في الصيف', 'إزاي أستخدم مستشار التربة؟'];
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(14),
            itemCount: _messages.length + (_busy ? 1 : 0),
            itemBuilder: (_, i) {
              if (i == _messages.length) {
                return const Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('جاري التفكير...', style: TextStyle(color: ThimarTheme.mutedLight)),
                  ),
                );
              }
              final m = _messages[i];
              final isUser = m['role'] == 'user';
              return Align(
                alignment: isUser ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
                  decoration: BoxDecoration(
                    color: isUser ? ThimarTheme.emerald : Theme.of(context).cardTheme.color,
                    borderRadius: BorderRadius.circular(14),
                    border: isUser ? null : Border.all(color: const Color(0xFFDDE3E0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m['text'] ?? '',
                        style: TextStyle(
                          color: isUser ? Colors.white : null,
                          fontSize: 14.2,
                          height: 1.5,
                        ),
                      ),
                      if (!isUser && i > 0) ...[
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => _toggleListen(i, m['text'] ?? ''),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _playingIdx == i ? Icons.stop_rounded : Icons.volume_up_rounded,
                                size: 17,
                                color: ThimarTheme.emeraldBright,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _playingIdx == i ? 'إيقاف' : 'استمع',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ThimarTheme.emeraldBright),
                              ),
                            ],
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: chips
                .map((c) => Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ActionChip(
                        label: Text(c, style: const TextStyle(fontSize: 12.5)),
                        onPressed: () => _send(c),
                      ),
                    ))
                .toList(),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: const InputDecoration(hintText: 'اكتب سؤالك الزراعي هنا...'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _busy ? null : () => _send(_ctrl.text),
                  icon: const Icon(Icons.send_rounded),
                  style: IconButton.styleFrom(
                    backgroundColor: ThimarTheme.emerald,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(48, 48),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
