import 'package:flutter/material.dart';
import 'dart:convert';
import '../api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../main.dart';
import 'home.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  void _handleLogin() async {
    if (_emailController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("กรุณากรอกข้อมูลให้ครบ"),
          backgroundColor: Colors.orange));
      return;
    }

    setState(() => _isLoading = true);

    try {
      // ✅ เรียกใช้งาน API Service ที่เราสร้างไว้แทนการเขียน http เอง
      final response = await ApiService.login(
        _emailController.text.trim(),
        _passwordController.text.trim(),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        String? token = data['token'] ?? data['accessToken'];
        Map<String, dynamic>? userData = data['user'];

        if (token != null && userData != null) {
          UserToken.value = token;
          UserToken.userData = userData;

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('user_token', token);
          await prefs.setString('user_data', jsonEncode(userData));

          if (mounted) {
            Navigator.pushReplacement(context,
                MaterialPageRoute(builder: (context) => const HomePage()));
          }
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text("Login ไม่สำเร็จ"), backgroundColor: Colors.red));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("เกิดข้อผิดพลาดในการเชื่อมต่อ"),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openConfigDialog() {
    TextEditingController urlController =
        TextEditingController(text: ApiService.baseUrl);

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text("ตั้งค่า Server URL", style: TextStyle(fontSize: 18.sp)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: urlController,
                decoration: const InputDecoration(
                  labelText: "Base URL",
                  hintText: "https://...",
                  border: OutlineInputBorder(),
                ),
              ),
              SizedBox(height: 10.h),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                urlController.text = 'https://api-dev.vizzeltrack.com';
              },
              child: const Text("Reset"),
            ),
            ElevatedButton(
              onPressed: () async {
                String newUrl = urlController.text.trim();
                setState(() {
                  ApiService.baseUrl = newUrl;
                });

                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('base_url', newUrl);

                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text("เปลี่ยน Server เป็น: $newUrl")),
                );
              },
              child: const Text("บันทึก"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.settings, color: Colors.grey, size: 24.w),
            onPressed: _openConfigDialog,
            tooltip: "ตั้งค่า Server",
          )
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24.w),
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                     'assets/images/vizzel_logo.png',
                    height: 120.h,
                    errorBuilder: (context, error, stackTrace) {
                      return Icon(Icons.inventory_2_outlined,
                          size: 80.w, color: const Color(0xFF007AFF));
                    },
                  ),
                  SizedBox(height: 20.h),
                  Text("Vizzel Track System",
                      style: TextStyle(
                          fontSize: 24.sp,
                          fontWeight: FontWeight.bold,
                          color: Colors.black)),
                  SizedBox(height: 40.h),
                  TextField(
                      controller: _emailController,
                      style: TextStyle(color: Colors.black, fontSize: 16.sp),
                      decoration: InputDecoration(
                          labelText: "Email",
                          labelStyle: TextStyle(fontSize: 14.sp),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r)),
                          prefixIcon: Icon(Icons.email, size: 20.w))),
                  SizedBox(height: 20.h),
                  TextField(
                      controller: _passwordController,
                      obscureText: true,
                      style: TextStyle(color: Colors.black, fontSize: 16.sp),
                      decoration: InputDecoration(
                          labelText: "Password",
                          labelStyle: TextStyle(fontSize: 14.sp),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r)),
                          prefixIcon: Icon(Icons.lock, size: 20.w))),
                  SizedBox(height: 40.h),
                  SizedBox(
                      width: double.infinity,
                      height: 50.h,
                      child: ElevatedButton(
                          onPressed: _isLoading ? null : _handleLogin,
                          style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF007AFF),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10.r))),
                          child: _isLoading
                              ? SizedBox(
                                  width: 20.w,
                                  height: 20.w,
                                  child: const CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2))
                              : Text("เข้าสู่ระบบ",
                                  style: TextStyle(
                                      fontSize: 16.sp,
                                      fontWeight: FontWeight.bold)))),
                  SizedBox(height: 20.h),
                  Text("Server: ${ApiService.baseUrl}",
                      style:
                          TextStyle(color: Colors.grey[400], fontSize: 10.sp)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}