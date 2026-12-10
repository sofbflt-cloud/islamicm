import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';
import 'invite_page.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.encodedImage,
    this.radius = 22,
  });

  final String? encodedImage;
  final double radius;

  @override
  Widget build(BuildContext context) {
    Uint8List? bytes;
    final value = encodedImage?.trim() ?? '';
    if (value.isNotEmpty) {
      try {
        bytes = base64Decode(value);
      } catch (_) {
        bytes = null;
      }
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      backgroundImage: bytes == null ? null : MemoryImage(bytes),
      child: bytes == null
          ? Icon(Icons.person_rounded, size: radius * 1.12)
          : null,
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.api,
    required this.onLogout,
  });

  final ApiClient api;
  final VoidCallback onLogout;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _displayName = TextEditingController();
  final _picker = ImagePicker();

  Map<String, dynamic>? _user;
  String _avatarData = '';
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _displayName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result = await widget.api.me();
      final user = result['user'];
      final preferences = result['preferences'];
      if (!mounted) return;
      setState(() {
        _user = user is Map ? Map<String, dynamic>.from(user) : null;
        if (preferences is Map) {
          _displayName.text =
              preferences['profile_display_name']?.toString() ?? '';
          _avatarData = preferences['profile_avatar_data']?.toString() ?? '';
        }
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  Future<void> _chooseAvatar(ImageSource source) async {
    try {
      final image = await _picker.pickImage(
        source: source,
        imageQuality: 65,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      final encoded = base64Encode(bytes);
      if (encoded.length > 300000) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('الصورة كبيرة. اختر صورة أصغر أو التقط صورة جديدة.'),
            ),
          );
        }
        return;
      }
      if (mounted) setState(() => _avatarData = encoded);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر اختيار الصورة: $error')),
        );
      }
    }
  }

  Future<void> _editAvatar() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('اختيار صورة من المعرض'),
                onTap: () => Navigator.pop(context, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('التقاط صورة بالكاميرا'),
                onTap: () => Navigator.pop(context, 'camera'),
              ),
              if (_avatarData.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded,
                      color: Colors.redAccent),
                  title: const Text(
                    'إزالة الصورة الحالية',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  onTap: () => Navigator.pop(context, 'remove'),
                ),
            ],
          ),
        ),
      ),
    );

    if (choice == 'remove') {
      setState(() => _avatarData = '');
      return;
    }
    if (choice == 'gallery') {
      await _chooseAvatar(ImageSource.gallery);
    } else if (choice == 'camera') {
      await _chooseAvatar(ImageSource.camera);
    }
  }


  Future<void> _save() async {
    final displayName = _displayName.text.trim();
    if (displayName.length > 48) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الاسم يجب ألا يتجاوز 48 حرفاً.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final update = await widget.api.updatePreferences({
        'profile_display_name': displayName,
        'profile_avatar_data': _avatarData,
      });
      final returned = update['preferences'];
      if (returned is! Map ||
          returned['profile_display_name']?.toString() != displayName ||
          returned['profile_avatar_data']?.toString() != _avatarData) {
        throw const ApiException('لم يؤكد الخادم حفظ جميع بيانات الملف الشخصي. احتفظنا بتعديلاتك على الشاشة؛ حاول الحفظ مرة أخرى.');
      }

      final confirmation = await widget.api.me();
      final saved = confirmation['preferences'];
      if (saved is! Map ||
          saved['profile_display_name']?.toString() != displayName ||
          saved['profile_avatar_data']?.toString() != _avatarData) {
        throw const ApiException('لم تظهر التعديلات عند إعادة قراءة الحساب. لم نعرض الحفظ على أنه مكتمل.');
      }

      if (mounted) {
        setState(() {
          final user = confirmation['user'];
          _user = user is Map ? Map<String, dynamic>.from(user) : _user;
          _displayName.text = displayName;
          _avatarData = saved['profile_avatar_data']?.toString() ?? '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ الاسم والصورة والتحقق منهما على الخادم.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        content: const Text('سيتم إنهاء جلسة الدخول على هذا الجهاز.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تسجيل الخروج'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.api.logout();
      widget.onLogout();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  Future<void> _deleteAccount() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الحساب نهائياً؟'),
        content: const Text(
          'سيتم حذف الحساب ومحادثاته وتفضيلاته من الخادم. لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف الحساب'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.api.deleteAccount();
      widget.onLogout();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final username = _user?['username']?.toString() ?? 'مستخدم مسلم';
    final displayName =
        _displayName.text.trim().isEmpty ? username : _displayName.text.trim();
    final email = _user?['email']?.toString() ?? '';

    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('الملف الشخصي')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
                builder: (context, constraints) => Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth > 680 ? 680 : constraints.maxWidth,
                    ),
                    child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: _saving ? null : _editAvatar,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ProfileAvatar(
                              encodedImage: _avatarData,
                              radius: 54,
                            ),
                            PositionedDirectional(
                              bottom: 0,
                              end: 0,
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: Theme.of(context).scaffoldBackgroundColor,
                                    width: 3,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  color: Colors.black,
                                  size: 17,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: Text(
                        displayName,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Center(
                      child: Text(
                        email,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(17),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'تخصيص الملف الشخصي',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 15),
                            TextField(
                              controller: _displayName,
                              onChanged: (_) => setState(() {}),
                              maxLength: 48,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'الاسم الظاهر',
                                hintText: 'اكتب الاسم الذي تريد ظهوره',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                            ),
                            const SizedBox(height: 7),
                            OutlinedButton.icon(
                              onPressed: _saving ? null : _editAvatar,
                              icon: const Icon(Icons.add_a_photo_outlined),
                              label: const Text('تغيير الصورة الشخصية'),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _saving ? null : _save,
                                icon: _saving
                                    ? const SizedBox(
                                        width: 17,
                                        height: 17,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.check_rounded),
                                label: Text(_saving ? 'جارٍ الحفظ…' : 'حفظ التغييرات'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.alternate_email_rounded),
                            title: const Text('اسم الحساب'),
                            subtitle: Text(username),
                          ),
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          ListTile(
                            leading: const Icon(Icons.mail_outline_rounded),
                            title: const Text('البريد الإلكتروني'),
                            subtitle: Text(email),
                          ),
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          ListTile(
                            leading: const Icon(Icons.group_outlined),
                            title: const Text('عدد الدعوات'),
                            trailing: Text(
                              (_user?['referral_count'] ?? 0).toString(),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          ListTile(
                            leading: const Icon(Icons.card_giftcard_outlined),
                            title: const Text('بطاقة دعوة صديق'),
                            trailing: Icon(
                              Directionality.of(context) == TextDirection.rtl
                                  ? Icons.chevron_left_rounded
                                  : Icons.chevron_right_rounded,
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => InvitePage(api: widget.api),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: _logout,
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('تسجيل الخروج'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(52),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: _deleteAccount,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('حذف الحساب نهائياً'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                      ),
                    ),
                  ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class DeveloperIdentityPage extends StatelessWidget {
  const DeveloperIdentityPage({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح الرابط على هذا الجهاز.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final links = <_DeveloperLink>[
      _DeveloperLink(
        title: 'Telegram',
        subtitle: 'قناة المطور',
        icon: FontAwesomeIcons.telegram,
        uri: Uri.parse('https://t.me/quran_maa'),
      ),
      _DeveloperLink(
        title: 'Instagram',
        subtitle: '@mohaa_raaa',
        icon: FontAwesomeIcons.instagram,
        uri: Uri.parse('https://www.instagram.com/mohaa_raaa/'),
      ),
      _DeveloperLink(
        title: 'TikTok',
        subtitle: '@moha_maaa',
        icon: FontAwesomeIcons.tiktok,
        uri: Uri.parse('https://www.tiktok.com/@moha_maaa'),
      ),
      _DeveloperLink(
        title: 'البريد الإلكتروني',
        subtitle: 'mouhamed.support@gmail.com',
        icon: FontAwesomeIcons.envelope,
        uri: Uri.parse('mailto:mouhamed.support@gmail.com'),
      ),
    ];

    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('هوية المطوّر')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 10),
            const Center(
              child: CircleAvatar(
                radius: 43,
                backgroundColor: Color(0xFF222225),
                child: Icon(Icons.code_rounded, size: 40, color: Colors.white),
              ),
            ),
            const SizedBox(height: 15),
            Text(
              'محمد',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 5),
            Text(
              '@mouhamed_ma',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 24),
            Text(
              'روابط التواصل',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            ...links.map(
              (link) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF252529),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: FaIcon(link.icon, size: 20, color: Colors.white),
                  ),
                  title: Text(
                    link.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(link.subtitle),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                  onTap: () => _open(context, link.uri),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'شكراً لاستخدامك تطبيق مسلم.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF9B9BA2)),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeveloperLink {
  const _DeveloperLink({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.uri,
  });

  final String title;
  final String subtitle;
  final FaIconData icon;
  final Uri uri;
}
