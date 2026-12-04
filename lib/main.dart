import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'firebase_options.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/splash_screen.dart';
import 'screens/signin_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/furrent_signup_screen.dart';
import 'screens/pawtner_signup_screen.dart';
import 'screens/furrent_dashboard_screen.dart';
import 'screens/pawtner_dashboard_screen.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/terms_and_conditions_screen.dart';
import 'screens/furrent_search_screen.dart';
import 'screens/reset_password_screen.dart';
import 'screens/furrent_booking_detail_screen.dart';
import 'screens/pawtner_booking_detail_screen.dart';
import 'screens/chat_screen.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// Set when the app is opened from a notification while fully closed.
// The dashboard opens it once it's on screen.
Map<String, dynamic>? pendingNotificationData;

void openPendingNotification() {
  final data = pendingNotificationData;
  if (data == null) return;
  pendingNotificationData = null;
  handleNotificationTap(data);
}

Future<void> _openChatFromNotification(Map<String, dynamic> data) async {
  final conversationId = data['conversation_id']?.toString() ?? '';
  final senderId = data['sender_id']?.toString() ?? '';
  final senderType = data['sender_type']?.toString() ?? '';
  if (conversationId.isEmpty || senderId.isEmpty) return;

  final supabase = Supabase.instance.client;
  if (supabase.auth.currentUser == null) return;

  try {
    final isSenderPawtner = senderType == 'pawtner';
    final sender = await supabase
        .from(isSenderPawtner ? 'pawtners' : 'furrents')
        .select(isSenderPawtner
            ? 'id, business_name, full_name, profile_picture_url'
            : 'id, full_name, profile_picture_url')
        .eq('id', senderId)
        .maybeSingle();

    final navigator = navigatorKey.currentState;
    if (navigator == null) return;

    navigator.push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: conversationId,
          otherUserId: senderId,
          otherUserName: sender?['business_name'] ?? sender?['full_name'] ?? '',
          otherUserAvatar: sender?['profile_picture_url'] ?? '',
          currentUserType: isSenderPawtner ? 'furrent' : 'pawtner',
          isDeletedAccount: sender == null,
        ),
      ),
    );
  } catch (e) {
    debugPrint('Error opening chat notification: $e');
  }
}

Future<void> handleNotificationTap(Map<String, dynamic> data) async {
  if (data['type'] == 'chat') {
    await _openChatFromNotification(data);
    return;
  }

  final bookingId = data['booking_id']?.toString() ?? '';
  final userType = data['user_type']?.toString() ?? '';
  if (bookingId.isEmpty) return;

  final supabase = Supabase.instance.client;
  if (supabase.auth.currentUser == null) return;

  try {
    final isPawtner = userType == 'pawtner';
    final booking = await supabase
        .from('bookings')
        .select(isPawtner
            ? '*, pets(*), furrents(*), services(*)'
            : '*, pets(*), furrents(*), services(*), pawtners(*)')
        .eq('id', bookingId)
        .maybeSingle();

    if (booking == null) return;

    final navigator = navigatorKey.currentState;
    if (navigator == null) return;

    navigator.push(
      MaterialPageRoute(
        builder: (_) => isPawtner
            ? PawtnerBookingDetailsScreen(booking: booking)
            : FurrentBookingDetailsScreen(booking: booking),
      ),
    );
  } catch (e) {
    debugPrint('Error opening notification: $e');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  runZonedGuarded(() async {
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
    };

    ErrorWidget.builder = (details) {
      return Material(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'ERROR:\n${details.exception}',
              style: const TextStyle(color: Colors.red, fontSize: 14),
            ),
          ),
        ),
      );
    };

    String? errorMessage;

    try {
      await Supabase.initialize(
        url: 'https://lyjxzdcapqdvwxyamcbz.supabase.co',
        anonKey:
            'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imx5anh6ZGNhcHFkdnd4eWFtY2J6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjE4ODk3OTgsImV4cCI6MjA3NzQ2NTc5OH0.3Gik4uMpKD5rztuFkFsLX6MeDqsRQp0rC02F4Ug4EmY',
      ).timeout(const Duration(seconds: 8));
    } catch (e) {
      errorMessage = 'Supabase failed: $e';
    }

    if (errorMessage == null) {
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        ).timeout(const Duration(seconds: 8));
      } catch (e) {
        errorMessage = 'Firebase failed: $e';
      }
    }

    if (errorMessage != null) {
      runApp(MaterialApp(
        home: Scaffold(
            body:
                Center(child: Text(errorMessage, textAlign: TextAlign.center))),
      ));
      return;
    }

    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'high_importance_channel',
      'High Importance Notifications',
      description: 'Used for chat message notifications',
      importance: Importance.max,
      playSound: true,
    );

    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    await flutterLocalNotificationsPlugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          final data = Map<String, dynamic>.from(jsonDecode(payload) as Map);
          handleNotificationTap(data);
        } catch (e) {
          debugPrint('Error reading notification payload: $e');
        }
      },
    );

    try {
      final initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null && initialMessage.data.isNotEmpty) {
        pendingNotificationData =
            Map<String, dynamic>.from(initialMessage.data);
      } else {
        final launchDetails = await flutterLocalNotificationsPlugin
            .getNotificationAppLaunchDetails();
        final payload = launchDetails?.notificationResponse?.payload;
        if ((launchDetails?.didNotificationLaunchApp ?? false) &&
            payload != null &&
            payload.isNotEmpty) {
          pendingNotificationData =
              Map<String, dynamic>.from(jsonDecode(payload) as Map);
        }
      }
    } catch (e) {
      debugPrint('Error reading launch notification: $e');
    }

    runApp(const MyApp());
  }, (error, stack) {
    if (error is AuthException &&
        error.message.toLowerCase().contains('refresh token')) {
      debugPrint('Ignoring stale refresh token error: $error');
      return;
    }

    runApp(MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'FATAL ERROR:\n$error',
              style: const TextStyle(color: Colors.red, fontSize: 14),
            ),
          ),
        ),
      ),
    ));
  });
}

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint("Background message: ${message.messageId}");
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final FirebaseMessaging messaging = FirebaseMessaging.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clearNotifications();
    _initFCM();
    _initAuthListener();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _clearNotifications();
    }
  }

  Future<void> _clearNotifications() async {
    try {
      await flutterLocalNotificationsPlugin.cancelAll();
    } catch (e) {
      debugPrint('Error clearing notifications: $e');
    }
  }

  void _initAuthListener() {
    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final event = data.event;
      if (event == AuthChangeEvent.passwordRecovery) {
        navigatorKey.currentState?.pushReplacement(
          MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
        );
      }
      if (event == AuthChangeEvent.signedIn) {
        _saveFcmToken();
      }
    });
  }

  Future<void> _saveFcmToken() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;
      final token = await messaging.getToken();
      if (token == null) return;
      await Supabase.instance.client
          .from('furrents')
          .update({'fcm_token': token}).eq('id', userId);
      await Supabase.instance.client
          .from('pawtners')
          .update({'fcm_token': token}).eq('id', userId);
    } catch (e) {
      debugPrint('Error saving FCM token: $e');
    }
  }

  Future<void> _initFCM() async {
    final List<String> log = [];
    try {
      log.add('Step 1: requesting permission...');
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      log.add('Step 2: permission = ${settings.authorizationStatus}');

      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        if (message.data.isEmpty) return;
        handleNotificationTap(Map<String, dynamic>.from(message.data));
      });

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final notification = message.notification;

        if (notification != null) {
          flutterLocalNotificationsPlugin.show(
            notification.hashCode,
            notification.title,
            notification.body,
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'high_importance_channel',
                'High Importance Notifications',
                importance: Importance.max,
                priority: Priority.high,
                playSound: true,
              ),
            ),
            payload: jsonEncode(message.data),
          );
        }
      });

      if (Platform.isIOS) {
        log.add('Step 3: waiting for APNS token...');
        String? apnsToken = await messaging.getAPNSToken();
        int attempts = 0;
        while (apnsToken == null && attempts < 10) {
          await Future.delayed(const Duration(seconds: 1));
          apnsToken = await messaging.getAPNSToken();
          attempts++;
          log.add('  attempt $attempts: apnsToken = $apnsToken');
        }
        log.add('Step 4: final apnsToken = $apnsToken');
        if (apnsToken == null) {
          throw Exception('APNS_NEVER_ARRIVED. Log: ${log.join(" | ")}');
        }
      }

      log.add('Step 5: calling getToken()...');
      String? token = await messaging.getToken();
      log.add('Step 6: FCM token = $token');
      if (token != null) {
        final userId = Supabase.instance.client.auth.currentUser?.id;
        if (userId != null) {
          await Supabase.instance.client
              .from('furrents')
              .update({'fcm_token': token}).eq('id', userId);

          await Supabase.instance.client
              .from('pawtners')
              .update({'fcm_token': token}).eq('id', userId);
        }
      }
    } catch (e) {
      debugPrint('FCM_INIT_FAILED: $e | Log: ${log.join(" | ")}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'henlo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF6E4B3A),
        scaffoldBackgroundColor: const Color(0xFFF8F8F8),
      ),
      home: const SplashScreen(),
      routes: {
        '/sign_in': (_) => const SignInScreen(),
        '/onboarding': (_) => const OnboardingScreen(),
        '/furrent_signup': (_) => const FurrentSignUpScreen(),
        '/pawtner_signup': (_) => const PawtnerSignUpScreen(),
        '/furrent_dashboard': (_) => const FurrentDashboardScreen(),
        '/pawtner_dashboard': (_) => const PawtnerDashboardScreen(),
        '/forgot_password': (_) => const ForgotPasswordScreen(),
        '/terms': (_) => const TermsAndConditionsScreen(),
        '/search': (_) => const FurrentSearchScreen(),
        '/reset_password': (_) => const ResetPasswordScreen(),
      },
      onUnknownRoute: (settings) => MaterialPageRoute(
        builder: (_) => const SplashScreen(),
      ),
    );
  }
}
