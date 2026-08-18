import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';
import 'auth_service.dart';
import 'profile_page.dart';
import 'chat.dart' as chat;
import 'files.dart';
import 'notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ============================================================
  // FIREBASE
  // ============================================================

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // ============================================================
  // ONESIGNAL
  // ============================================================

  try {
    await NotificationsService.instance.initialize();
  } catch (e) {
    debugPrint('OneSignal initialization error: $e');
  }

  // ============================================================
  // RUN APP
  // ============================================================

  runApp(
    const TonyApp(),
  );
}

// ============================================================================
// TONY APP
// ============================================================================

class TonyApp extends StatelessWidget {
  const TonyApp({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,

      title: 'Tony App',

      locale: const Locale(
        'ar',
        'EG',
      ),

      supportedLocales: const [
        Locale(
          'ar',
          'EG',
        ),
        Locale(
          'en',
          'US',
        ),
      ],

      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      theme: ThemeData(
        brightness: Brightness.dark,

        scaffoldBackgroundColor:
            const Color(0xFF080C14),

        useMaterial3: true,

        colorScheme:
            ColorScheme.fromSeed(
          seedColor:
              Colors.blueAccent,
          brightness:
              Brightness.dark,
        ),

        navigationBarTheme:
            const NavigationBarThemeData(
          backgroundColor:
              Color(0xFF101722),

          indicatorColor:
              Color(0xFF294B78),
        ),
      ),

      home: const AuthGate(),
    );
  }
}

// ============================================================================
// AUTH GATE
// ============================================================================

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
  });

  @override
  State<AuthGate> createState() =>
      _AuthGateState();
}

class _AuthGateState
    extends State<AuthGate> {

  User? _lastUser;

  bool _syncing = false;

  // ============================================================
  // SYNC USER WITH ONESIGNAL
  // ============================================================

  Future<void> _syncUser(
    User user,
  ) async {
    if (_syncing) {
      return;
    }

    if (_lastUser?.uid == user.uid) {
      return;
    }

    _syncing = true;

    try {
      debugPrint(
        '========================================',
      );

      debugPrint(
        'AUTH USER DETECTED',
      );

      debugPrint(
        'UID: ${user.uid}',
      );

      await NotificationsService
          .instance
          .syncCurrentUser();

      await NotificationsService
          .instance
          .savePushData();

      debugPrint(
        'USER SYNC COMPLETED',
      );

      debugPrint(
        '========================================',
      );

      _lastUser = user;
    } catch (e) {
      debugPrint(
        'Notification sync error: $e',
      );
    } finally {
      _syncing = false;
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) {
    return StreamBuilder<User?>(
      stream:
          AuthService.instance
              .authStateChanges,

      builder: (
        BuildContext context,
        AsyncSnapshot<User?> snapshot,
      ) {

        // ======================================================
        // WAITING
        // ======================================================

        if (snapshot.connectionState ==
            ConnectionState.waiting) {
          return const SplashPage();
        }

        // ======================================================
        // NOT LOGGED IN
        // ======================================================

        if (!snapshot.hasData ||
            snapshot.data == null) {

          _lastUser = null;

          return const LoginPage();
        }

        // ======================================================
        // LOGGED IN
        // ======================================================

        final User user =
            snapshot.data!;

        WidgetsBinding.instance
            .addPostFrameCallback(
          (_) {
            if (mounted) {
              _syncUser(user);
            }
          },
        );

        return const ServerHomePage();
      },
    );
  }
}

// ============================================================================
// SPLASH
// ============================================================================

class SplashPage
    extends StatelessWidget {

  const SplashPage({
    super.key,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return const Scaffold(
      backgroundColor:
          Color(0xFF080C14),

      body: Center(
        child: Column(
          mainAxisAlignment:
              MainAxisAlignment.center,

          children: [

            Icon(
              Icons.church_rounded,
              color: Colors.white,
              size: 65,
            ),

            SizedBox(
              height: 20,
            ),

            Text(
              'Tony App',
              style: TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight:
                    FontWeight.w900,
              ),
            ),

            SizedBox(
              height: 8,
            ),

            Text(
              'خدمة الخدام',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 13,
              ),
            ),

            SizedBox(
              height: 25,
            ),

            CircularProgressIndicator(
              color:
                  Colors.blueAccent,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// LOGIN PAGE
// ============================================================================

class LoginPage
    extends StatefulWidget {

  const LoginPage({
    super.key,
  });

  @override
  State<LoginPage> createState() =>
      _LoginPageState();
}

class _LoginPageState
    extends State<LoginPage> {

  bool _loading = false;

  // ============================================================
  // GOOGLE LOGIN
  // ============================================================

  Future<void> _loginWithGoogle() async {

    if (_loading) {
      return;
    }

    setState(() {
      _loading = true;
    });

    try {

      final UserCredential credential =
          await AuthService.instance
              .signInWithGoogle();

      // ========================================================
      // CHECK NEW USER
      // ========================================================

      final bool isNewUser =
          credential
              .additionalUserInfo
              ?.isNewUser ??
          false;

      debugPrint(
        '========================================',
      );

      debugPrint(
        'GOOGLE LOGIN COMPLETED',
      );

      debugPrint(
        'UID: ${credential.user?.uid}',
      );

      debugPrint(
        'IS NEW USER: $isNewUser',
      );

      debugPrint(
        '========================================',
      );

      // ========================================================
      // SYNC ONESIGNAL
      // ========================================================

      try {
        await NotificationsService
            .instance
            .syncCurrentUser();

        await NotificationsService
            .instance
            .savePushData();
      } catch (e) {
        debugPrint(
          'OneSignal sync error: $e',
        );
      }

      // ========================================================
      // NEW USER
      // ========================================================

      if (isNewUser) {

        debugPrint(
          'NEW USER CREATED',
        );

        // الإرسال الحقيقي للإشعارات
        // يتم من السيرفر / Cloud Function.
      }

    } catch (e) {

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
          .hideCurrentSnackBar();

      ScaffoldMessenger.of(context)
          .showSnackBar(
        SnackBar(
          content: Text(
            e.toString(),
            textDirection:
                TextDirection.rtl,
          ),

          behavior:
              SnackBarBehavior.floating,

          duration:
              const Duration(
            seconds: 8,
          ),
        ),
      );

    } finally {

      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    return Directionality(
      textDirection:
          TextDirection.rtl,

      child: Scaffold(
        backgroundColor:
            const Color(0xFF080C14),

        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding:
                  const EdgeInsets.all(24),

              child: Column(
                children: [

                  Container(
                    width: 95,
                    height: 95,

                    decoration:
                        BoxDecoration(
                      shape:
                          BoxShape.circle,

                      color:
                          const Color(
                        0xFF111B2B,
                      ),

                      border:
                          Border.all(
                        color: Colors
                            .blueAccent
                            .withValues(
                          alpha: 0.5,
                        ),

                        width: 2,
                      ),

                      boxShadow: [
                        BoxShadow(
                          color: Colors
                              .blueAccent
                              .withValues(
                            alpha: 0.18,
                          ),

                          blurRadius: 35,

                          spreadRadius: 5,
                        ),
                      ],
                    ),

                    child: const Icon(
                      Icons
                          .church_rounded,

                      size: 50,

                      color:
                          Colors.white,
                    ),
                  ),

                  const SizedBox(
                    height: 22,
                  ),

                  const Text(
                    'Tony App',

                    style:
                        TextStyle(
                      color:
                          Colors.white,

                      fontSize: 27,

                      fontWeight:
                          FontWeight.w900,
                    ),
                  ),

                  const SizedBox(
                    height: 6,
                  ),

                  const Text(
                    'خدمة الخدام',

                    style:
                        TextStyle(
                      color:
                          Colors.white54,

                      fontSize: 13,
                    ),
                  ),

                  const SizedBox(
                    height: 40,
                  ),

                  Container(
                    width:
                        double.infinity,

                    padding:
                        const EdgeInsets
                            .all(22),

                    decoration:
                        BoxDecoration(
                      color:
                          const Color(
                        0xFF101722,
                      ),

                      borderRadius:
                          BorderRadius
                              .circular(
                        25,
                      ),

                      border:
                          Border.all(
                        color:
                            Colors.white
                                .withValues(
                          alpha: 0.06,
                        ),
                      ),
                    ),

                    child: Column(
                      children: [

                        const Text(
                          'تسجيل الدخول',

                          style:
                              TextStyle(
                            color:
                                Colors.white,

                            fontSize:
                                23,

                            fontWeight:
                                FontWeight
                                    .w900,
                          ),
                        ),

                        const SizedBox(
                          height: 8,
                        ),

                        const Text(
                          'سجل الدخول باستخدام حساب Google',

                          textAlign:
                              TextAlign
                                  .center,

                          style:
                              TextStyle(
                            color:
                                Colors.white54,

                            fontSize:
                                13,
                          ),
                        ),

                        const SizedBox(
                          height: 25,
                        ),

                        SizedBox(
                          width:
                              double.infinity,

                          height: 55,

                          child:
                              ElevatedButton.icon(
                            onPressed:
                                _loading
                                    ? null
                                    : _loginWithGoogle,

                            icon: _loading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,

                                    child:
                                        CircularProgressIndicator(
                                      strokeWidth:
                                          2,

                                      color:
                                          Colors.black54,
                                    ),
                                  )
                                : const Icon(
                                    Icons
                                        .login_rounded,
                                  ),

                            label:
                                Text(
                              _loading
                                  ? 'جاري تسجيل الدخول...'
                                  : 'تسجيل الدخول باستخدام Google',

                              style:
                                  const TextStyle(
                                fontSize:
                                    14,

                                fontWeight:
                                    FontWeight
                                        .w800,
                              ),
                            ),

                            style:
                                ElevatedButton
                                    .styleFrom(
                              backgroundColor:
                                  Colors.white,

                              foregroundColor:
                                  Colors.black87,

                              disabledBackgroundColor:
                                  Colors.white70,

                              elevation:
                                  0,

                              shape:
                                  RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius
                                        .circular(
                                  15,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(
                    height: 25,
                  ),

                  const Text(
                    'تسجيل الدخول آمن باستخدام Firebase',

                    style:
                        TextStyle(
                      color:
                          Colors.white24,

                      fontSize: 11,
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

// ============================================================================
// HOME
// ============================================================================

class ServerHomePage
    extends StatefulWidget {

  const ServerHomePage({
    super.key,
  });

  @override
  State<ServerHomePage>
      createState() =>
          _ServerHomePageState();
}

class _ServerHomePageState
    extends State<ServerHomePage> {

  int _currentIndex = 0;

  late final List<Widget>
      _pages = [

    const ProfilePage(),

    // مهم:
    // استخدمنا alias لأن chat.dart
    // عنده اسم FilesPage أيضًا.
    chat.ChatPage(),

    const FilesPage(),

    const NotificationsPage(),
  ];

  @override
  Widget build(
    BuildContext context,
  ) {
    return Directionality(
      textDirection:
          TextDirection.rtl,

      child: Scaffold(
        backgroundColor:
            const Color(0xFF080C14),

        body: IndexedStack(
          index:
              _currentIndex,

          children:
              _pages,
        ),

        bottomNavigationBar:
            NavigationBar(

          backgroundColor:
              const Color(
            0xFF101722,
          ),

          indicatorColor:
              const Color(
            0xFF294B78,
          ),

          selectedIndex:
              _currentIndex,

          onDestinationSelected:
              (int index) {

            if (_currentIndex ==
                index) {
              return;
            }

            setState(() {
              _currentIndex =
                  index;
            });
          },

          destinations: const [

            NavigationDestination(
              icon: Icon(
                Icons
                    .person_outline_rounded,
                color:
                    Colors.white70,
              ),

              selectedIcon:
                  Icon(
                Icons
                    .person_rounded,
                color:
                    Colors.white,
              ),

              label:
                  'البروفايل',
            ),

            NavigationDestination(
              icon: Icon(
                Icons
                    .chat_bubble_outline_rounded,
                color:
                    Colors.white70,
              ),

              selectedIcon:
                  Icon(
                Icons
                    .chat_bubble_rounded,
                color:
                    Colors.white,
              ),

              label:
                  'الشات',
            ),

            NavigationDestination(
              icon: Icon(
                Icons
                    .folder_outlined,
                color:
                    Colors.white70,
              ),

              selectedIcon:
                  Icon(
                Icons
                    .folder_rounded,
                color:
                    Colors.white,
              ),

              label:
                  'الملفات',
            ),

            NavigationDestination(
              icon: Icon(
                Icons
                    .notifications_none_rounded,
                color:
                    Colors.white70,
              ),

              selectedIcon:
                  Icon(
                Icons
                    .notifications_rounded,
                color:
                    Colors.white,
              ),

              label:
                  'الإشعارات',
            ),
          ],
        ),
      ),
    );
  }
}