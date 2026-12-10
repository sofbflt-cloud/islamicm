import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_client.dart';
import 'chat_page.dart';
import 'offline_services.dart';

const Color appBlack = Color(0xFF0B0B0C);
const Color appPanel = Color(0xFF171719);
const Color appPanel2 = Color(0xFF222225);
const Color appMuted = Color(0xFF9B9BA2);
const Color appBlue = Color(0xFFECECEC);
const Color appLine = Color(0xFF2A2A2E);
final ValueNotifier<ThemeMode> appThemeMode = ValueNotifier(ThemeMode.dark);
final ValueNotifier<Locale> appLocale = ValueNotifier(const Locale('ar'));

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Start persistent native downloads once, before any page is opened.
  // Library and model transfers both survive route changes and can be restored
  // when the app returns from the background.
  try {
    await LocalShamelaLibrary.instance.initializeBackgroundDownloads();
    await OfflineModelService.instance.initializeBackgroundDownloads();
  } catch (_) {
    // Keep sign-in and online chat available even if background downloads
    // cannot initialize on a particular device. Each service retries on open.
  }
  runApp(const MuslimApp());
}

Future<void>? _googleSignInInitialization;

Future<void> _initializeGoogleSignIn(ApiClient api) async {
  final current = _googleSignInInitialization;
  if (current != null) {
    await current;
    return;
  }

  final pending = () async {
    final config = await api.googleAuthConfig();
    if (config['enabled'] != true) {
      throw const ApiException('تسجيل الدخول باستخدام Google غير مفعّل على الخادم بعد.');
    }
    final clientId = config['server_client_id'];
    if (clientId is! String || !clientId.endsWith('.apps.googleusercontent.com')) {
      throw const ApiException('إعداد Google OAuth على الخادم غير مكتمل.');
    }
    await GoogleSignIn.instance.initialize(serverClientId: clientId);
  }();

  _googleSignInInitialization = pending;
  try {
    await pending;
  } catch (_) {
    _googleSignInInitialization = null;
    rethrow;
  }
}

Future<Map<String, dynamic>> _authenticateWithGoogle(
  ApiClient api, {
  String inviteCode = '',
}) async {
  await _initializeGoogleSignIn(api);
  if (!GoogleSignIn.instance.supportsAuthenticate()) {
    throw const ApiException('تسجيل Google غير مدعوم على هذا الجهاز.');
  }
  GoogleSignInAccount account;
  try {
    account = await GoogleSignIn.instance.authenticate();
  } on GoogleSignInException catch (error) {
    // Credential Manager can retain an old Google account relationship.
    // Recover from its specific re-authentication failure by clearing that
    // Google session once, then retrying the account picker.
    final description = error.description?.toLowerCase() ?? '';
    if (error.code != GoogleSignInExceptionCode.canceled ||
        !description.contains('account reauth failed')) {
      rethrow;
    }
    await GoogleSignIn.instance.signOut();
    account = await GoogleSignIn.instance.authenticate();
  }
  final idToken = account.authentication.idToken;
  if (idToken == null || idToken.isEmpty) {
    throw const ApiException('لم يصل رمز هوية Google. تحقق من إعداد OAuth ثم حاول مجدداً.');
  }
  return api.googleLogin(idToken, inviteCode: inviteCode);
}

class MuslimApp extends StatelessWidget {
  const MuslimApp({super.key});

  ThemeData _theme() {
    const foreground = Color(0xFFF4F4F5);
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'sans-serif',
      visualDensity: VisualDensity.standard,
    );
    final colors = base.colorScheme.copyWith(
      primary: Colors.white,
      onPrimary: appBlack,
      secondary: const Color(0xFFD6D6D8),
      onSecondary: appBlack,
      surface: appPanel,
      onSurface: foreground,
      outline: appLine,
      surfaceContainerHighest: appPanel2,
    );
    final textTheme = base.textTheme.apply(
      fontFamily: 'sans-serif',
      bodyColor: foreground,
      displayColor: foreground,
    ).copyWith(
      displayLarge: base.textTheme.displayLarge?.copyWith(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.8),
      displayMedium: base.textTheme.displayMedium?.copyWith(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.6),
      headlineLarge: base.textTheme.headlineLarge?.copyWith(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.4),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(fontSize: 22, fontWeight: FontWeight.w800),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
      titleLarge: base.textTheme.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
      titleMedium: base.textTheme.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 1.7),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w500, height: 1.6),
      bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 13, fontWeight: FontWeight.w500, height: 1.5),
      labelLarge: base.textTheme.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
    );
    return base.copyWith(
      colorScheme: colors,
      scaffoldBackgroundColor: appBlack,
      canvasColor: appBlack,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: appBlack,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 18,
        toolbarHeight: 58,
        titleTextStyle: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.2),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: appPanel,
        hintStyle: const TextStyle(color: appMuted, fontWeight: FontWeight.w600, fontSize: 15),
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: appLine, width: .7)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0xFF77777D), width: 1)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      cardTheme: CardThemeData(
        color: appPanel,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: appLine, width: .65),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: Colors.white,
        linearTrackColor: appPanel2,
        circularTrackColor: appPanel2,
        refreshBackgroundColor: appPanel,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: appPanel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(color: foreground, fontSize: 20, fontWeight: FontWeight.w800),
        contentTextStyle: const TextStyle(color: appMuted, fontSize: 15, height: 1.6),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: appPanel,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: appPanel2,
        selectedColor: const Color(0xFF303034),
        side: const BorderSide(color: appLine, width: .7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        labelStyle: const TextStyle(color: foreground, fontWeight: FontWeight.w600, fontSize: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: appBlack,
          disabledBackgroundColor: const Color(0xFF424247),
          disabledForegroundColor: const Color(0xFFB8B8BC),
          minimumSize: const Size(50, 50),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: appLine),
          minimumSize: const Size(46, 46),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: foreground,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 3),
        minVerticalPadding: 10,
        titleTextStyle: TextStyle(color: foreground, fontSize: 15, fontWeight: FontWeight.w700),
        subtitleTextStyle: TextStyle(color: appMuted, fontSize: 13, fontWeight: FontWeight.w500, height: 1.45),
      ),
      dividerColor: appLine,
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: Colors.white,
        selectionColor: Color(0x55FFFFFF),
        selectionHandleColor: Colors.white,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: appPanel2,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: appThemeMode,
        builder: (context, mode, _) => ValueListenableBuilder<Locale>(
          valueListenable: appLocale,
          builder: (context, locale, _) => MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'مسلم | م',
            locale: locale,
            supportedLocales: const [
              Locale('ar'),
              Locale('en'),
              Locale('fr'),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: _theme(),
            darkTheme: _theme(),
            themeMode: mode,
            home: const AuthGate(),
          ),
        ),
      );
}

class MuslimMark extends StatelessWidget {
  const MuslimMark({super.key, this.size = 54, this.compact = false});
  final double size;
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark ? appPanel2 : const Color(0xFFE9EEF7),
          borderRadius: BorderRadius.circular(size * .31),
          border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.7)),
        ),
        alignment: Alignment.center,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * .31),
          child: Image.asset(
            'assets/muslim_icon.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.high,
          ),
        ),
      );
}

class BrandHeading extends StatelessWidget {
  const BrandHeading({super.key, this.subtitle = 'مساعدك الإسلامي الذكي'});
  final String subtitle;
  @override
  Widget build(BuildContext context) => Column(
        children: [
          const MuslimMark(size: 76),
          const SizedBox(height: 14),
          Text('مسلم | م', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -.6)),
          const SizedBox(height: 5),
          Text(subtitle, style: const TextStyle(color: appMuted, fontWeight: FontWeight.w600)),
        ],
      );
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final ApiClient api = ApiClient();
  bool checking = true;
  bool signedIn = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      if (await api.token != null) {
        final me = await api.me();
        final prefs = me['preferences'];
        if (prefs is Map && prefs['theme'] is String) _applyTheme(prefs['theme'] as String);
        signedIn = true;
      }
    } catch (_) {
      await api.clearToken();
    }
    if (mounted) setState(() => checking = false);
  }

  void _applyTheme(String value) {
    // The product ships with one deliberate monochrome appearance.
    appThemeMode.value = ThemeMode.dark;
  }

  void _signedIn() {
    if (mounted) setState(() => signedIn = true);
  }

  void _signedOut() {
    if (mounted) setState(() => signedIn = false);
  }

  @override
  Widget build(BuildContext context) {
    if (checking) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return signedIn
        ? ChatPage(api: api, onLogout: _signedOut, onThemeChanged: _applyTheme)
        : LoginPage(api: api, onSignedIn: _signedIn);
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.api, required this.onSignedIn});
  final ApiClient api;
  final VoidCallback onSignedIn;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _googleLogin() async {
    setState(() { _busy = true; _error = null; });
    try {
      await _authenticateWithGoogle(widget.api);
      widget.onSignedIn();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    if (_identifier.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'أدخل اسم المستخدم أو البريد وكلمة المرور.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await widget.api.login(_identifier.text.trim(), _password.text);
      widget.onSignedIn();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: Directionality.of(context),
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(25, 30, 25, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 24),
                      const BrandHeading(subtitle: 'رفيقك في المعرفة والبحث الإسلامي'),
                      const SizedBox(height: 66),
                      Text('مرحباً بعودتك', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      const Text('سجّل الدخول للعودة إلى محادثاتك ومكتبتك.', style: TextStyle(color: appMuted)),
                      const SizedBox(height: 26),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _googleLogin,
                        icon: const Icon(Icons.account_circle_outlined),
                        label: Text(_busy ? 'جارٍ الاتصال بـ Google…' : 'المتابعة باستخدام Google'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          side: BorderSide(color: Theme.of(context).dividerColor),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(children: [
                        Expanded(child: Divider(color: Theme.of(context).dividerColor)),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('أو بالبريد وكلمة المرور', style: TextStyle(color: appMuted, fontSize: 12)),
                        ),
                        Expanded(child: Divider(color: Theme.of(context).dividerColor)),
                      ]),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _identifier,
                        textDirection: TextDirection.ltr,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'البريد الإلكتروني أو اسم المستخدم', prefixIcon: Icon(Icons.person_outline)),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _password,
                        obscureText: !_showPassword,
                        onSubmitted: (_) => _login(),
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(onPressed: () => setState(() => _showPassword = !_showPassword), icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility)),
                        ),
                      ),
                      if (_error != null) _ErrorBanner(_error!),
                      if (_error != null && _error!.contains('تأكيد البريد'))
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () async {
                              try {
                                await widget.api.resendCode(_identifier.text.trim());
                                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم طلب إرسال رمز تحقق جديد.')));
                              } catch (error) {
                                if (mounted) setState(() => _error = error.toString());
                              }
                            },
                            icon: const Icon(Icons.mark_email_read_outlined),
                            label: const Text('إعادة إرسال رمز التحقق'),
                          ),
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ForgotPage(api: widget.api))),
                          child: const Text('نسيت كلمة المرور؟'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      PrimaryButton(label: _busy ? 'جارٍ تسجيل الدخول…' : 'تسجيل الدخول', busy: _busy, onPressed: _busy ? null : _login),
                      const SizedBox(height: 16),
                      Center(
                        child: TextButton(
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RegisterPage(api: widget.api, onSignedIn: widget.onSignedIn))),
                          child: const Text('إنشاء حساب جديد', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        ),
                      ),
                      const SizedBox(height: 52),
                      const LegalFooter(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, required this.api, required this.onSignedIn});
  final ApiClient api;
  final VoidCallback onSignedIn;
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _invite = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _invite.dispose();
    super.dispose();
  }

  Future<void> _registerWithGoogle() async {
    setState(() { _busy = true; _error = null; });
    try {
      await _authenticateWithGoogle(widget.api, inviteCode: _invite.text.trim());
      widget.onSignedIn();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: Directionality.of(context),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('إنشاء حساب'),
            leading: IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BrandHeading(subtitle: 'أنشئ حسابك باستخدام حساب Google'),
                    const SizedBox(height: 28),
                    const Text(
                      'لن تحتاج إلى كلمة مرور جديدة أو رمز تحقق عبر البريد. اختر حساب Google وسيتم إنشاء حساب مسلم وتسجيل دخولك تلقائياً.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: appMuted, height: 1.7),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _invite,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'رمز دعوة (اختياري)',
                        prefixIcon: Icon(Icons.card_giftcard_outlined),
                      ),
                    ),
                    if (_error != null) _ErrorBanner(_error!),
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _registerWithGoogle,
                      icon: const Icon(Icons.account_circle_outlined),
                      label: Text(_busy ? 'جارٍ إنشاء الحساب…' : 'إنشاء حساب باستخدام Google'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                        side: BorderSide(color: Theme.of(context).dividerColor),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const LegalFooter(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class VerifyPage extends StatefulWidget {
  const VerifyPage({super.key, required this.api, required this.email, required this.onVerified});
  final ApiClient api;
  final String email;
  final VoidCallback onVerified;
  @override
  State<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends State<VerifyPage> {
  final _code = TextEditingController();
  bool _busy = false;
  bool _resending = false;
  String? _error;

  @override
  void dispose() { _code.dispose(); super.dispose(); }

  Future<void> _verify() async {
    if (!RegExp(r'^\d{6}$').hasMatch(_code.text.trim())) { setState(() => _error = 'أدخل رمز التحقق المكوّن من 6 أرقام.'); return; }
    setState(() { _busy = true; _error = null; });
    try { await widget.api.verify(widget.email, _code.text.trim());
      widget.onVerified();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst); }
    catch (error) { if (mounted) setState(() => _error = error.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _resend() async {
    setState(() { _resending = true; _error = null; });
    try { await widget.api.resendCode(widget.email); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم طلب إرسال رمز جديد.'))); }
    catch (error) { if (mounted) setState(() => _error = error.toString()); }
    finally { if (mounted) setState(() => _resending = false); }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: Directionality.of(context),
        child: Scaffold(
          appBar: AppBar(title: const Text('تأكيد البريد')),
          body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.mark_email_read_outlined, size: 68), const SizedBox(height: 22),
            Text('تحقق من بريدك الإلكتروني', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 10), Text('أرسلنا رمزاً من 6 أرقام إلى ${widget.email}', textAlign: TextAlign.center, style: const TextStyle(color: appMuted)),
            const SizedBox(height: 28), TextField(controller: _code, textDirection: TextDirection.ltr, keyboardType: TextInputType.number, maxLength: 6, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 10), decoration: const InputDecoration(hintText: '••••••', counterText: '')),
            if (_error != null) _ErrorBanner(_error!), const SizedBox(height: 16),
            PrimaryButton(label: _busy ? 'جارٍ التحقق…' : 'تأكيد الحساب', busy: _busy, onPressed: _busy ? null : _verify),
            TextButton(onPressed: _resending ? null : _resend, child: Text(_resending ? 'جارٍ إعادة الإرسال…' : 'إعادة إرسال الرمز')),
          ]))))),
      );
}

class ForgotPage extends StatefulWidget {
  const ForgotPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<ForgotPage> createState() => _ForgotPageState();
}

class _ForgotPageState extends State<ForgotPage> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;
  @override
  void dispose() { _email.dispose(); _code.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _send() async {
    setState(() { _busy = true; _error = null; });
    try { await widget.api.forgot(_email.text.trim()); if (mounted) setState(() => _sent = true); }
    catch (error) { if (mounted) setState(() => _error = error.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _reset() async {
    if (_password.text.length < 10 || !_password.text.contains(RegExp(r'\d'))) { setState(() => _error = 'كلمة المرور الجديدة يجب أن تتكون من 10 أحرف على الأقل وتتضمن رقماً.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      await widget.api.resetPassword(_email.text.trim(), _code.text.trim(), _password.text);
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. سجل الدخول الآن.'))); Navigator.pop(context); }
    } catch (error) { if (mounted) setState(() => _error = error.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: Scaffold(appBar: AppBar(title: const Text('استعادة كلمة المرور')), body: ListView(padding: const EdgeInsets.all(22), children: [
    const SizedBox(height: 20), const Icon(Icons.lock_reset_outlined, size: 64), const SizedBox(height: 24),
    const Text('استعادة الحساب', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
    const SizedBox(height: 20), TextField(controller: _email, textDirection: TextDirection.ltr, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني')),
    if (_sent) ...[const SizedBox(height: 12), TextField(controller: _code, textDirection: TextDirection.ltr, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'رمز التحقق')), TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'))],
    if (_error != null) _ErrorBanner(_error!), const SizedBox(height: 18),
    PrimaryButton(label: _busy ? 'جارٍ التنفيذ…' : (_sent ? 'تغيير كلمة المرور' : 'إرسال رمز الاستعادة'), busy: _busy, onPressed: _busy ? null : (_sent ? _reset : _send)),
  ])));
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 54,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)), textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          child: busy ? const SizedBox(width: 21, height: 21, child: CircularProgressIndicator(strokeWidth: 2)) : Text(label),
        ),
      );
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Container(margin: const EdgeInsets.only(top: 13), padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: Colors.redAccent.withOpacity(.10), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.redAccent.withOpacity(.25))), child: Text(message, style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600)));
}

class LegalFooter extends StatelessWidget {
  const LegalFooter({super.key});
  @override
  Widget build(BuildContext context) => Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
    TextButton(onPressed: () => openLegal(context, '/terms', 'شروط الاستخدام'), child: const Text('شروط الاستخدام', style: TextStyle(color: appMuted, fontSize: 12))),
    const Text('•', style: TextStyle(color: appMuted)),
    TextButton(onPressed: () => openLegal(context, '/privacy', 'سياسة الخصوصية'), child: const Text('سياسة الخصوصية', style: TextStyle(color: appMuted, fontSize: 12))),
  ]);
}

Future<void> openLegal(BuildContext context, String path, String title) async {
  final api = ApiClient();
  final url = Uri.parse('${api.baseUrl}$path');
  await Navigator.push(context, MaterialPageRoute(builder: (_) => LegalWebFallbackPage(url: url, title: title)));
}

class LegalWebFallbackPage extends StatelessWidget {
  const LegalWebFallbackPage({super.key, required this.url, required this.title});
  final Uri url;
  final String title;
  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: Scaffold(appBar: AppBar(title: Text(title)), body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.privacy_tip_outlined, size: 54), const SizedBox(height: 14), const Text('افتح الصفحة القانونية من متصفحك لعرض النص الكامل.', textAlign: TextAlign.center), const SizedBox(height: 16), SelectableText(url.toString(), textAlign: TextAlign.center), const SizedBox(height: 10), FilledButton.icon(onPressed: () async { await launchExternal(url); }, icon: const Icon(Icons.open_in_new), label: const Text('فتح الصفحة'))])))));
}

Future<void> launchExternal(Uri uri) async {
  // The app uses a system browser for its hosted privacy and terms documents.
  // url_launcher is imported by chat_page.dart and re-exported there.
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}
