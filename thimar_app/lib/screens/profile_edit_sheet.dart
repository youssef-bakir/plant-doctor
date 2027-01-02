import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../helpers/tr_maps.dart';
import '../services/api.dart';
import '../theme.dart';

class ProfileEditScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  final bool isAr;
  final VoidCallback onUpdated;
  const ProfileEditScreen({
    super.key,
    required this.user,
    required this.isAr,
    required this.onUpdated,
  });

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final _picker = ImagePicker();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _bioCtrl;
  final _oldPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  late String _gov;
  late String _spec;
  bool _savingProfile = false;
  bool _savingPass = false;
  bool _uploadingAvatar = false;

  bool get _isEngineer => widget.user['role'] == 'engineer';

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: (widget.user['full_name'] ?? '').toString());
    _phoneCtrl = TextEditingController(text: (widget.user['phone'] ?? '').toString());
    _bioCtrl = TextEditingController(text: (widget.user['bio'] ?? '').toString());
    _gov = (widget.user['governorate'] ?? '').toString();
    _spec = (widget.user['specialty'] ?? 'general').toString();
    if (_spec.isEmpty) _spec = 'general';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _bioCtrl.dispose();
    _oldPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final xf = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 640, imageQuality: 86);
    if (xf == null) return;
    setState(() => _uploadingAvatar = true);
    try {
      final res = await ThimarApi.instance.uploadAvatar(File(xf.path));
      if (!mounted) return;
      if (res['ok'] == true) {
        widget.onUpdated();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isAr ? 'تم تحديث الصورة الشخصية بنجاح!' : 'Avatar updated!')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isAr ? 'تعذر رفع الصورة (${res['error']}).' : 'Upload failed.')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _savingProfile = true);
    try {
      final res = await ThimarApi.instance.updateProfile(
        fullName: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        governorate: _gov,
        bio: _isEngineer ? _bioCtrl.text.trim() : null,
        specialty: _isEngineer ? _spec : null,
      );
      if (!mounted) return;
      if (res['ok'] == true) {
        widget.onUpdated();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isAr ? 'تم حفظ بيانات الحساب بنجاح!' : 'Profile saved!')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isAr ? 'تعذر حفظ التعديلات.' : 'Could not save profile.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _changePassword() async {
    final oldP = _oldPassCtrl.text;
    final newP = _newPassCtrl.text;
    final conf = _confirmPassCtrl.text;
    if (oldP.isEmpty || newP.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'أدخل كلمة المرور الحالية والجديدة (6 أحرف على الأقل).' : 'Enter old password and new password (min 6 chars).')),
      );
      return;
    }
    if (newP != conf) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isAr ? 'كلمتا المرور غير متطابقتين.' : 'Passwords do not match.')),
      );
      return;
    }
    setState(() => _savingPass = true);
    try {
      final res = await ThimarApi.instance.changePassword(oldP, newP);
      if (!mounted) return;
      if (res['ok'] == true) {
        _oldPassCtrl.clear();
        _newPassCtrl.clear();
        _confirmPassCtrl.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isAr ? 'تم تغيير كلمة المرور بنجاح!' : 'Password changed!')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isAr ? 'كلمة المرور الحالية غير صحيحة.' : 'Current password is incorrect.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingPass = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isAr;
    final currentAvatar = (ThimarApi.instance.currentUser?['avatar_file'] ?? '').toString();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: Text(ar ? 'تعديل الملف الشخصي والأمان' : 'Edit Profile & Security')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Avatar uploader
          Center(
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: isDark ? ThimarTheme.surfaceDarkElevated : ThimarTheme.emeraldSoft,
                  backgroundImage: currentAvatar.isNotEmpty
                      ? NetworkImage(
                          ThimarApi.instance.avatarUrl(currentAvatar),
                          headers: ThimarApi.instance.authHeaders,
                        )
                      : null,
                  child: currentAvatar.isEmpty
                      ? Icon(Icons.person_rounded, size: 46, color: isDark ? const Color(0xFF7BE0B5) : ThimarTheme.emerald)
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  child: Material(
                    color: ThimarTheme.emerald,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _uploadingAvatar ? null : _pickAvatar,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: _uploadingAvatar
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.camera_alt_rounded, size: 17, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(ar ? 'البيانات الشخصية' : 'Personal Info', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  TextField(controller: _nameCtrl, decoration: InputDecoration(labelText: ar ? 'الاسم الكامل' : 'Full Name')),
                  const SizedBox(height: 10),
                  TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: ar ? 'رقم الهاتف' : 'Phone')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: ThimarTr.govList.any((g) => g['key'] == _gov) ? _gov : '',
                    dropdownColor: isDark ? ThimarTheme.surfaceDarkElevated : Colors.white,
                    decoration: InputDecoration(labelText: ar ? 'المحافظة' : 'Governorate'),
                    items: [
                      DropdownMenuItem(value: '', child: Text(ar ? 'اختر المحافظة' : 'Select governorate')),
                      ...ThimarTr.govList.map((g) => DropdownMenuItem(value: g['key'], child: Text(ar ? g['ar']! : g['en']!))),
                    ],
                    onChanged: (v) => setState(() => _gov = v ?? ''),
                  ),
                  if (_isEngineer) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: ThimarTr.specialties.any((s) => s['key'] == _spec) ? _spec : 'general',
                      dropdownColor: isDark ? ThimarTheme.surfaceDarkElevated : Colors.white,
                      decoration: InputDecoration(labelText: ar ? 'التخصص الزراعي' : 'Specialty'),
                      items: ThimarTr.specialties
                          .map((s) => DropdownMenuItem(value: s['key'], child: Text(ar ? s['ar']! : s['key']!)))
                          .toList(),
                      onChanged: (v) => setState(() => _spec = v ?? 'general'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _bioCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(labelText: ar ? 'نبذة عن خبرتك (تظهر للمزارعين)' : 'Bio (shown to farmers)'),
                    ),
                  ],
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: _savingProfile ? null : _saveProfile,
                    icon: _savingProfile
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.save_rounded),
                    label: Text(ar ? 'حفظ التعديلات' : 'Save Changes'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(ar ? 'تغيير كلمة المرور' : 'Change Password', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _oldPassCtrl,
                    obscureText: true,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: ar ? 'كلمة المرور الحالية' : 'Current Password'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _newPassCtrl,
                    obscureText: true,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: ar ? 'كلمة المرور الجديدة' : 'New Password'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _confirmPassCtrl,
                    obscureText: true,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: ar ? 'تأكيد كلمة المرور الجديدة' : 'Confirm New Password'),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _savingPass ? null : _changePassword,
                    icon: const Icon(Icons.lock_reset_rounded),
                    label: Text(ar ? 'تحديث كلمة المرور' : 'Update Password'),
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
