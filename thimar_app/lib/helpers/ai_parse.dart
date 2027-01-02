import 'dart:convert';

/// Reads the AI diagnosis dictionary from a consultation record returned by the backend.
/// Backend `app/db.py:_format_consult` pops `ai_result_json` and sends `ai_result`.
/// This helper supports both keys safely.
Map<String, dynamic> extractAiResult(Map<String, dynamic> consult) {
  final direct = consult['ai_result'];
  if (direct is Map<String, dynamic> && direct.isNotEmpty) return direct;
  if (direct is Map && direct.isNotEmpty) {
    return direct.map((k, v) => MapEntry(k.toString(), v));
  }
  final raw = consult['ai_result_json'];
  if (raw is Map<String, dynamic> && raw.isNotEmpty) return raw;
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
  }
  return {};
}

/// Extracts top candidate entries regardless of backend field name (`top3`, `top_k`, `candidates`).
List<Map<String, dynamic>> extractAiTopK(Map<String, dynamic> ai) {
  final raw = ai['top3'] ?? ai['top_k'] ?? ai['top5'] ?? ai['candidates'];
  if (raw is List) {
    return raw.whereType<Map>().map((m) => m.map((k, v) => MapEntry(k.toString(), v))).toList();
  }
  return [];
}

/// Resolves the best predicted label string from an AI result map.
String extractPredictedLabel(Map<String, dynamic> ai) {
  final direct = (ai['predicted_label'] ?? ai['label'] ?? ai['top1_label'] ?? '').toString().trim();
  if (direct.isNotEmpty) return direct;
  final top = extractAiTopK(ai);
  if (top.isNotEmpty) {
    return (top.first['label'] ?? top.first['class'] ?? top.first['name'] ?? '').toString().trim();
  }
  return '';
}

/// Resolves confidence in [0.0, 1.0].
double extractConfidence(Map<String, dynamic> ai) {
  final c = ai['confidence'] ?? ai['top1_prob'] ?? ai['probability'];
  if (c is num) {
    final v = c.toDouble();
    return (v > 1.0 ? v / 100.0 : v).clamp(0.0, 1.0);
  }
  final top = extractAiTopK(ai);
  if (top.isNotEmpty) {
    final p = top.first['prob'] ?? top.first['probability'] ?? top.first['confidence'];
    if (p is num) {
      final v = p.toDouble();
      return (v > 1.0 ? v / 100.0 : v).clamp(0.0, 1.0);
    }
  }
  return 0.0;
}
