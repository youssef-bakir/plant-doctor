import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ThimarApi {
  ThimarApi._();
  static final ThimarApi instance = ThimarApi._();

  static const String baseUrl = 'https://youssef-bakir-thimar.hf.space';
  String? _cookie;
  Map<String, dynamic> labels = {};
  Map<String, dynamic>? currentUser;

  Map<String, String> _headers({bool json = false}) {
    final h = <String, String>{
      'X-Requested-With': 'fetch',
      'User-Agent': 'Thimar-Android/2.1',
    };
    if (json) h['Content-Type'] = 'application/json';
    if (_cookie != null && _cookie!.isNotEmpty) {
      h['Cookie'] = _cookie!;
    }
    return h;
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _cookie = prefs.getString('thimar_cookie');
    await Future.wait([loadLabels(), refreshMe()]);
  }

  Future<void> _saveCookieFrom(http.Response resp) async {
    final raw = resp.headers['set-cookie'];
    if (raw == null || raw.isEmpty) return;
    final parts = raw.split(',');
    final found = <String>[];
    for (final p in parts) {
      final seg = p.trim().split(';').first.trim();
      if (seg.contains('=')) found.add(seg);
    }
    if (found.isNotEmpty) {
      _cookie = found.join('; ');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('thimar_cookie', _cookie!);
    }
  }

  Future<void> clearSession() async {
    _cookie = null;
    currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('thimar_cookie');
  }

  Future<void> loadLabels() async {
    try {
      final r = await http
          .get(Uri.parse('$baseUrl/api/labels'), headers: _headers())
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 200) {
        final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        labels = (d['labels'] as Map<String, dynamic>?) ?? {};
      }
    } catch (_) {}
  }

  String displayLabel(String code) {
    if (code.isEmpty || code == 'unknown') return 'غير معروف';
    final e = labels[code];
    if (e is Map && (e['ar']?.toString().isNotEmpty ?? false)) {
      return e['ar'].toString();
    }
    return code.replaceAll('___', ' — ').replaceAll('_', ' ');
  }

  Future<Map<String, dynamic>?> getHealth() async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/health'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    if (r.statusCode == 200) {
      return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    }
    return null;
  }

  Future<Map<String, dynamic>> diagnose(File file) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/diagnose'));
    req.headers.addAll(_headers());
    req.files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await req.send().timeout(const Duration(seconds: 60));
    final body = await streamed.stream.bytesToString();
    return jsonDecode(body) as Map<String, dynamic>;
  }

  String ttsUrl(String text) {
    final clean = text.trim();
    final clipped = clean.length > 1200 ? clean.substring(0, 1200) : clean;
    return '$baseUrl/api/tts?lang=ar&text=${Uri.encodeQueryComponent(clipped)}';
  }

  Future<String> chat(String message, List<Map<String, String>> history, {Map<String, dynamic>? context}) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/chat'),
          headers: _headers(json: true),
          body: jsonEncode({
            'message': message,
            'lang': 'ar',
            'page': context != null ? '/diagnose.html' : '/',
            'history': history,
            if (context != null) 'context': context,
          }),
        )
        .timeout(const Duration(seconds: 35));
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (r.statusCode == 200 && d['reply'] != null) {
      return d['reply'].toString();
    }
    throw Exception(d['error_code'] ?? 'CHAT_ERROR');
  }

  /// Backend expects {N, P, K, temperature, humidity, ph, rainfall}
  /// and returns {winner_model, top3: [{crop, probability, checks: [...]}]}.
  Future<Map<String, dynamic>> recommendSoil({
    required double n,
    required double p,
    required double k,
    required double temperature,
    required double humidity,
    required double ph,
    required double rainfall,
  }) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/soil/recommend'),
          headers: _headers(json: true),
          body: jsonEncode({
            'N': n,
            'P': p,
            'K': k,
            'temperature': temperature,
            'humidity': humidity,
            'ph': ph,
            'rainfall': rainfall,
          }),
        )
        .timeout(const Duration(seconds: 30));
    final raw = utf8.decode(r.bodyBytes);
    final d = jsonDecode(raw) as Map<String, dynamic>;
    if (r.statusCode != 200) {
      throw Exception(d['error_code'] ?? 'SOIL_HTTP_${r.statusCode}');
    }
    return d;
  }

  Future<List<dynamic>> getSupplies() async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/supplies'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return (d['items'] as List<dynamic>?) ?? [];
    }
    return [];
  }

  Future<List<dynamic>> getJobs() async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/jobs'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return (d['jobs'] as List<dynamic>?) ?? [];
    }
    return [];
  }

  Future<List<dynamic>> getMarket() async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/market'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return (d['listings'] as List<dynamic>?) ?? [];
    }
    return [];
  }

  /// Fetch weather using exact GPS coordinates (auto default).
  Future<Map<String, dynamic>> getWeatherByCoords(
    double lat,
    double lon, {
    String crop = 'general',
    String soil = 'loamy',
  }) async {
    final uri = Uri.parse(
      '$baseUrl/api/weather?lat=${lat.toStringAsFixed(4)}&lon=${lon.toStringAsFixed(4)}'
      '&crop=${Uri.encodeQueryComponent(crop)}'
      '&soil=${Uri.encodeQueryComponent(soil)}',
    );
    final r = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 25));
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (r.statusCode != 200) {
      throw Exception(d['error_code'] ?? 'WEATHER_HTTP_${r.statusCode}');
    }
    return d;
  }

  /// Create a job posting (requires login).
  Future<Map<String, dynamic>> createJob({
    required String title,
    required String governorate,
    required String jobType,
    required int workersNeeded,
    required String dailyWage,
    required String contactPhone,
    required String notes,
  }) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/jobs'),
          headers: _headers(json: true),
          body: jsonEncode({
            'title': title,
            'governorate': governorate,
            'job_type': jobType,
            'workers_needed': workersNeeded,
            'daily_wage': dailyWage,
            'contact_phone': contactPhone,
            'notes': notes,
          }),
        )
        .timeout(const Duration(seconds: 20));
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    return {'ok': r.statusCode == 200 || r.statusCode == 201, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  Future<bool> deleteJob(int jid) async {
    final r = await http
        .delete(Uri.parse('$baseUrl/api/jobs/$jid'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return r.statusCode == 200;
  }

  /// Create a direct market listing (requires login).
  Future<Map<String, dynamic>> createMarket({
    required String crop,
    required String quantityText,
    required String priceText,
    required String governorate,
    required String contactPhone,
    required String notes,
  }) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/market'),
          headers: _headers(json: true),
          body: jsonEncode({
            'crop': crop,
            'quantity_text': quantityText,
            'price_text': priceText,
            'governorate': governorate,
            'contact_phone': contactPhone,
            'notes': notes,
          }),
        )
        .timeout(const Duration(seconds: 20));
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    return {'ok': r.statusCode == 200 || r.statusCode == 201, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  Future<bool> deleteMarket(int mid) async {
    final r = await http
        .delete(Uri.parse('$baseUrl/api/market/$mid'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return r.statusCode == 200;
  }

  /// Profile, Avatar & Password APIs
  Future<Map<String, dynamic>> updateProfile({
    required String fullName,
    required String phone,
    String? governorate,
    String? bio,
    String? specialty,
  }) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/auth/profile'),
          headers: _headers(json: true),
          body: jsonEncode({
            'full_name': fullName,
            'phone': phone,
            if (governorate != null) 'governorate': governorate,
            if (bio != null) 'bio': bio,
            if (specialty != null) 'specialty': specialty,
          }),
        )
        .timeout(const Duration(seconds: 20));
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    if (r.statusCode == 200) {
      await refreshMe();
      return {'ok': true};
    }
    return {'ok': false, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  Future<Map<String, dynamic>> changePassword(String oldPassword, String newPassword) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/auth/password'),
          headers: _headers(json: true),
          body: jsonEncode({'old_password': oldPassword, 'new_password': newPassword}),
        )
        .timeout(const Duration(seconds: 20));
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    return {'ok': r.statusCode == 200, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  Future<Map<String, dynamic>> uploadAvatar(File file) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/auth/avatar'));
    req.headers.addAll(_headers());
    req.files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await req.send().timeout(const Duration(seconds: 30));
    final body = await streamed.stream.bytesToString();
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}
    if (streamed.statusCode == 200 && d['user'] != null) {
      currentUser = d['user'] as Map<String, dynamic>;
      return {'ok': true};
    }
    return {'ok': false, 'error': d['error_code'] ?? 'HTTP_${streamed.statusCode}'};
  }

  String avatarUrl(String fname) => '$baseUrl/api/auth/avatar/$fname';
  String chatImageUrl(int cid, String fname) => '$baseUrl/api/consults/$cid/chat-image/$fname';

  /// Consultation Requests (Farmer accepts Engineer before verdict/chat!)
  Future<List<dynamic>> getConsultRequests(int cid) async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/consults/$cid/requests'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return (d['requests'] as List<dynamic>?) ?? [];
    }
    return [];
  }

  Future<Map<String, dynamic>> acceptConsultRequest(int cid, int reqId) async {
    final r = await http
        .post(Uri.parse('$baseUrl/api/consults/$cid/accept-request/$reqId'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    return {'ok': r.statusCode == 200, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  Future<Map<String, dynamic>> rateConsult(int cid, int rating, String note) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/consults/$cid/rate'),
          headers: _headers(json: true),
          body: jsonEncode({'rating': rating, 'rating_note': note}),
        )
        .timeout(const Duration(seconds: 20));
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    return {'ok': r.statusCode == 200, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  /// Send message with optional photo attachment.
  Future<Map<String, dynamic>> sendConsultMessageWithImage(int cid, String text, File? image) async {
    if (image == null) return sendConsultMessage(cid, text);
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/consults/$cid/messages'));
    req.headers.addAll(_headers());
    req.fields['text'] = text;
    req.files.add(await http.MultipartFile.fromPath('files', image.path));
    final streamed = await req.send().timeout(const Duration(seconds: 30));
    final body = await streamed.stream.bytesToString();
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}
    return {'ok': streamed.statusCode == 200 || streamed.statusCode == 201, 'error': d['error_code'] ?? 'HTTP_${streamed.statusCode}'};
  }

  /// Backend requires English governorate keys (e.g. "beheira", "cairo", "giza").
  Future<Map<String, dynamic>> getWeather(
    String govKey, {
    String crop = 'general',
    String soil = 'loamy',
  }) async {
    final uri = Uri.parse(
      '$baseUrl/api/weather?gov=${Uri.encodeQueryComponent(govKey)}'
      '&crop=${Uri.encodeQueryComponent(crop)}'
      '&soil=${Uri.encodeQueryComponent(soil)}',
    );
    final r = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 25));
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (r.statusCode != 200) {
      throw Exception(d['error_code'] ?? 'WEATHER_HTTP_${r.statusCode}');
    }
    return d;
  }

  Future<Map<String, dynamic>?> refreshMe() async {
    try {
      final r = await http
          .get(Uri.parse('$baseUrl/api/auth/me'), headers: _headers())
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        currentUser = d['user'] as Map<String, dynamic>?;
      } else {
        currentUser = null;
      }
    } catch (_) {}
    return currentUser;
  }

  Future<Map<String, dynamic>> login(String username, String password) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/auth/login'),
          headers: _headers(json: true),
          body: jsonEncode({'username': username, 'password': password}),
        )
        .timeout(const Duration(seconds: 20));
    await _saveCookieFrom(r);
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (r.statusCode == 200 && d['user'] != null) {
      currentUser = d['user'] as Map<String, dynamic>;
      return {'ok': true, 'user': currentUser};
    }
    return {'ok': false, 'error': d['error_code'] ?? 'INVALID_CREDENTIALS'};
  }

  /// Register a new Engineer account with required ID card image (multipart/form-data).
  Future<Map<String, dynamic>> registerEngineer({
    required String username,
    required String password,
    required String fullName,
    required String phone,
    required String credentialNote,
    required File idCardFile,
  }) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/auth/register'));
    req.headers.addAll(_headers());
    req.fields['username'] = username;
    req.fields['password'] = password;
    req.fields['full_name'] = fullName;
    req.fields['phone'] = phone;
    req.fields['language'] = 'ar';
    req.fields['role'] = 'engineer';
    req.fields['credential_note'] = credentialNote;
    req.files.add(await http.MultipartFile.fromPath('id_card', idCardFile.path));
    final streamed = await req.send().timeout(const Duration(seconds: 30));
    final resp = await http.Response.fromStream(streamed);
    await _saveCookieFrom(resp);
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    if ((resp.statusCode == 200 || resp.statusCode == 201) && d['user'] != null) {
      currentUser = d['user'] as Map<String, dynamic>;
      return {'ok': true, 'user': currentUser};
    }
    return {'ok': false, 'error': d['error_code'] ?? 'REGISTER_FAILED'};
  }

  /// Fetch a single consultation record (used when tapping notifications).
  Future<Map<String, dynamic>?> getConsultationById(int cid) async {
    try {
      final r = await http
          .get(Uri.parse('$baseUrl/api/consults/$cid'), headers: _headers())
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        return d['consultation'] as Map<String, dynamic>?;
      }
    } catch (_) {}
    return null;
  }

  String engineerIdCardUrl(int uid) => '$baseUrl/api/admin/engineers/$uid/id-card';

  /// Support / Complaint Tickets
  Future<List<dynamic>> getMyTickets() async {
    try {
      final r = await http
          .get(Uri.parse('$baseUrl/api/tickets'), headers: _headers())
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        return (d['tickets'] as List<dynamic>?) ?? [];
      }
    } catch (_) {}
    return [];
  }

  Future<bool> createTicket({
    required String category,
    required String subject,
    required String description,
  }) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/tickets'),
          headers: _headers(json: true),
          body: jsonEncode({
            'category': category,
            'subject': subject,
            'description': description,
          }),
        )
        .timeout(const Duration(seconds: 20));
    return r.statusCode == 200 || r.statusCode == 201;
  }

  Future<List<dynamic>> getAdminTickets() async {
    try {
      final r = await http
          .get(Uri.parse('$baseUrl/api/admin/tickets'), headers: _headers())
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        return (d['tickets'] as List<dynamic>?) ?? [];
      }
    } catch (_) {}
    return [];
  }

  Future<bool> resolveAdminTicket(int tid, String status, String adminNote) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/admin/tickets/$tid'),
          headers: _headers(json: true),
          body: jsonEncode({'status': status, 'admin_note': adminNote}),
        )
        .timeout(const Duration(seconds: 15));
    return r.statusCode == 200;
  }

  Future<Map<String, dynamic>> register({
    required String username,
    required String password,
    required String fullName,
    String phone = '',
  }) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/auth/register'),
          headers: _headers(json: true),
          body: jsonEncode({
            'username': username,
            'password': password,
            'full_name': fullName,
            'phone': phone,
            'language': 'ar',
            'role': 'farmer',
          }),
        )
        .timeout(const Duration(seconds: 20));
    await _saveCookieFrom(r);
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if ((r.statusCode == 200 || r.statusCode == 201) && d['user'] != null) {
      currentUser = d['user'] as Map<String, dynamic>;
      return {'ok': true, 'user': currentUser};
    }
    return {'ok': false, 'error': d['error_code'] ?? 'REGISTER_FAILED'};
  }

  Future<void> logout() async {
    try {
      await http
          .post(Uri.parse('$baseUrl/api/auth/logout'), headers: _headers())
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
    await clearSession();
  }

  /// Backend returns {notifications: [...], unread_count: N}.
  Future<Map<String, dynamic>> getNotifications() async {
    try {
      final r = await http
          .get(Uri.parse('$baseUrl/api/notifications'), headers: _headers())
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        return {
          'notifications': (d['notifications'] as List<dynamic>?) ?? [],
          'unread_count': (d['unread_count'] as num?)?.toInt() ?? 0,
        };
      }
    } catch (_) {}
    return {'notifications': [], 'unread_count': 0};
  }

  Future<void> markNotificationsRead({int? id}) async {
    try {
      await http
          .post(
            Uri.parse('$baseUrl/api/notifications/read'),
            headers: _headers(json: true),
            body: jsonEncode({'id': id}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  Future<List<dynamic>> getConsults() async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/consults'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return (d['consultations'] as List<dynamic>?) ?? [];
    }
    return [];
  }

  Future<bool> submitConsult(File file, Map<String, dynamic> aiRes, String note) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/consults'));
    req.headers.addAll(_headers());
    req.fields['consent'] = 'true';
    req.fields['farmer_note'] = note;
    req.fields['ai_result_json'] = jsonEncode(aiRes);
    req.files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await req.send().timeout(const Duration(seconds: 30));
    return streamed.statusCode == 200 || streamed.statusCode == 201;
  }

  Future<bool> deleteConsult(int id) async {
    final r = await http
        .delete(Uri.parse('$baseUrl/api/consults/$id'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return r.statusCode == 200;
  }

  /// Backend returns {messages: [{id, sender_id, sender_username, sender_role, text, images, created_at}]}.
  Future<List<dynamic>> getConsultMessages(int cid) async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/consults/$cid/messages'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return (d['messages'] as List<dynamic>?) ?? [];
    }
    throw Exception('MSG_LOAD_${r.statusCode}');
  }

  /// Backend expects JSON {"text": "..."} (NOT "body").
  Future<Map<String, dynamic>> sendConsultMessage(int cid, String text) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/consults/$cid/messages'),
          headers: _headers(json: true),
          body: jsonEncode({'text': text}),
        )
        .timeout(const Duration(seconds: 20));
    final raw = utf8.decode(r.bodyBytes);
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {}
    if (r.statusCode == 200 || r.statusCode == 201) {
      return {'ok': true, 'data': d};
    }
    return {'ok': false, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  Future<bool> postContact({
    required String name,
    required String email,
    required String subject,
    required String message,
  }) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/contact'),
          headers: _headers(json: true),
          body: jsonEncode({
            'name': name,
            'email': email,
            'subject': subject,
            'message': message,
          }),
        )
        .timeout(const Duration(seconds: 20));
    return r.statusCode == 200 || r.statusCode == 201;
  }

  // --- Engineer APIs ---
  Future<Map<String, dynamic>> claimConsult(int cid) async {
    final r = await http
        .post(Uri.parse('$baseUrl/api/consults/$cid/claim'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    return {'ok': r.statusCode == 200, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  Future<Map<String, dynamic>> requestClaimConsult(int cid, String message) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/consults/$cid/request-claim'),
          headers: _headers(json: true),
          body: jsonEncode({'message': message}),
        )
        .timeout(const Duration(seconds: 15));
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    return {'ok': r.statusCode == 200 || r.statusCode == 201, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  Future<Map<String, dynamic>> submitVerdict(int cid, String verdictLabel, String verdictNote) async {
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/consults/$cid/verdict'),
          headers: _headers(json: true),
          body: jsonEncode({
            'verdict_label': verdictLabel,
            'verdict_note': verdictNote,
          }),
        )
        .timeout(const Duration(seconds: 20));
    Map<String, dynamic> d = {};
    try {
      d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    return {'ok': r.statusCode == 200, 'error': d['error_code'] ?? 'HTTP_${r.statusCode}'};
  }

  // --- Admin APIs ---
  Future<Map<String, dynamic>> getAdminDashboard() async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/admin/dashboard'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (r.statusCode != 200) throw Exception(d['error_code'] ?? 'ADMIN_${r.statusCode}');
    return d;
  }

  Future<bool> decideEngineer(int uid, {required bool approve, String reason = ''}) async {
    final action = approve ? 'approve' : 'reject';
    final r = await http
        .post(
          Uri.parse('$baseUrl/api/admin/engineers/$uid/$action'),
          headers: _headers(json: true),
          body: jsonEncode({'reason': reason}),
        )
        .timeout(const Duration(seconds: 15));
    return r.statusCode == 200;
  }

  Future<List<dynamic>> getAdminConsults() async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/admin/consults'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return (d['consultations'] as List<dynamic>?) ?? [];
    }
    return [];
  }

  Future<bool> deleteAdminConsult(int cid) async {
    final r = await http
        .delete(Uri.parse('$baseUrl/api/admin/consults/$cid'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return r.statusCode == 200;
  }

  Future<List<dynamic>> getAdminContacts() async {
    final r = await http
        .get(Uri.parse('$baseUrl/api/admin/contact-messages'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return (d['messages'] as List<dynamic>?) ?? [];
    }
    return [];
  }

  Future<bool> deleteAdminContact(int mid) async {
    final r = await http
        .delete(Uri.parse('$baseUrl/api/admin/contact-messages/$mid'), headers: _headers())
        .timeout(const Duration(seconds: 15));
    return r.statusCode == 200;
  }

  String consultImageUrl(int id) => '$baseUrl/api/consults/$id/image';
  Map<String, String> get authHeaders => _headers();
}
