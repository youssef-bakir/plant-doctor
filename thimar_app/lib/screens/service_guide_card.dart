import 'package:flutter/material.dart';
import '../theme.dart';

class ServiceGuideCard extends StatefulWidget {
  final String title;
  final List<String> steps;
  const ServiceGuideCard({super.key, required this.title, required this.steps});

  @override
  State<ServiceGuideCard> createState() => _ServiceGuideCardState();
}

class _ServiceGuideCardState extends State<ServiceGuideCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF152A21) : ThimarTheme.emeraldSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ThimarTheme.emeraldBright.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.help_outline_rounded, size: 19, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: isDark ? const Color(0xFF9DEBC9) : ThimarTheme.emeraldDeep,
                      ),
                    ),
                  ),
                  Icon(
                    _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald,
                  ),
                ],
              ),
              if (_open) ...[
                const SizedBox(height: 8),
                ...widget.steps.asMap().entries.map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${e.key + 1}. ${e.value}',
                        style: TextStyle(
                          fontSize: 12.8,
                          height: 1.5,
                          color: isDark ? ThimarTheme.inkDark : ThimarTheme.inkLight,
                        ),
                      ),
                    )),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
