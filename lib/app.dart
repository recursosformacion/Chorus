import 'package:material_ui/material_ui.dart';
import 'core/network/chorus_api.dart';
import 'core/storage/local_database.dart';
import 'core/storage/session_store.dart';
import 'features/auth/login_screen.dart';
import 'features/concerts/concert_flow.dart';
import 'features/home/home_screen.dart';

class ChorusApp extends StatefulWidget { const ChorusApp({super.key}); @override State<ChorusApp> createState()=>_ChorusAppState(); }
class _ChorusAppState extends State<ChorusApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final SessionStore _session = const SessionStore();
  late final LocalDatabase _db = LocalDatabase();
  late final ChorusApi _api = ChorusApi(sessionStore: _session);
  bool _ready = false;
  bool _signedIn = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final token = await _session.readAccessToken();
    final userKey = await _session.readUserKey();
    if (token != null && token.isNotEmpty && userKey != null) {
      _db.setOwner(userKey);
      _signedIn = true;
      try {
        await _api.get('/api/v1/auth/me');
      } on ChorusApiException catch (e) {
        if (e.statusCode == 401) {
          await _session.clear();
          _signedIn = false;
        }
      } catch (_) {
        /* Error de red: mantener el acceso offline del usuario autenticado previamente. */
      }
    }
    if (mounted) setState(() => _ready = true);
  }

  void _onLogin(String userKey) {
    _db.setOwner(userKey);
    setState(() => _signedIn = true);
  }

  Future<void> _logout() async {
    try {
      await _api.post('/api/v1/auth/native/logout', const {});
    } catch (_) {}
    await _db.clearOwnerData();
    await _session.clear();
    if (mounted) setState(() => _signedIn = false);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigatorKey,
    title: 'Chorus',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF24594D)),
      scaffoldBackgroundColor: const Color(0xFFF6F7F5),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF6F7F5),
        surfaceTintColor: Colors.transparent,
      ),
    ),
    home: !_ready
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : _signedIn
        ? HomeScreen(
            api: _api,
            database: _db,
            onLogout: _logout,
            onPrepareConcerts: () => _navigatorKey.currentState?.push(
              MaterialPageRoute<void>(
                builder: (_) => ConcertFlow(api: _api, database: _db),
              ),
            ),
          )
        : LoginScreen(api: _api, onLogin: _onLogin),
  );
}
