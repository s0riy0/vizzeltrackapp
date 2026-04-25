import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'api_service.dart';
import 'pages/login.dart';
import 'pages/home.dart';

class UserToken {
  static String? value;
  static Map<String, dynamic>? userData;

  static String getOrgId() {
    if (userData == null) return "";
    var val = userData!['organizationID'] ??
        userData!['org_id'] ??
        userData!['organization_id'] ??
        userData!['orgId'];
    return val?.toString() ?? "";
  }
}

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      debugPrint("🔴 [UI Crash]: ${details.exception}");
    };

    runApp(const MyApp());
  }, (error, stackTrace) {
    debugPrint("🔴 [Async Crash]: $error");
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Vizzel Track',
          theme: ThemeData(
            primaryColor: const Color(0xFF007AFF),
            scaffoldBackgroundColor: const Color(0xFFF5F7FA),
            useMaterial3: true,
            textTheme: Typography.englishLike2018
                .apply(fontSizeFactor: 1.sp, bodyColor: Colors.black),
          ),
          home: const SplashScreen(),
        );
      },
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  static const _channel = MethodChannel('com.example.assetcouting/uhf');

  Future<void> _checkLoginStatus() async {
    await Future.delayed(const Duration(seconds: 1));
    final prefs = await SharedPreferences.getInstance();

    final savedBaseUrl = prefs.getString('base_url');
    if (savedBaseUrl != null && savedBaseUrl.isNotEmpty) {
      ApiService.baseUrl = savedBaseUrl;
    }

    // ปิดแอปที่ขัดแย้ง RFID/Scanner อัตโนมัติ (ทำงานใน background ไม่รอผล)
    _autoDisableConflictingApps();

    // ตรวจสอบ login และ navigate ต่อ
    final token = prefs.getString('user_token');
    final userDataString = prefs.getString('user_data');

    if (token != null && token.isNotEmpty && userDataString != null) {
      UserToken.value = token;
      UserToken.userData = jsonDecode(userDataString);
      if (mounted) {
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (context) => const HomePage()));
      }
    } else {
      if (mounted) {
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (context) => const LoginPage()));
      }
    }
  }

  // ปิดแอปที่ขัดแย้งเงียบๆ ไม่แสดง UI ไม่บล็อก flow หลัก
  Future<void> _autoDisableConflictingApps() async {
    try {
      await _channel
          .invokeMethod('autoDisableConflictingApps')
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // ไม่มี permission หรือ platform ไม่รองรับ — ข้ามต่อได้เลย
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: const Color(0xFF007AFF)),
        ));
  }
}

