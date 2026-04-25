import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../api_service.dart';

import 'login.dart';
import '../main.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const _uhfChannel =
      MethodChannel('com.example.assetcouting/uhf');
  static const _keyCaptureChannel =
      MethodChannel('com.example.assetcouting/key_capture');

  bool _canSwitchOrg = false;
  bool _isLoadingSwitch = false;

  int? _rfidKeyId;
  int? _barcodeKeyId;

  @override
  void initState() {
    super.initState();
    _loadHardwareKeys(); 
    _checkOrgSelectionPermission(); 
  }

  Future<void> _loadHardwareKeys() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _rfidKeyId = prefs.getInt('rfid_trigger_key');
      _barcodeKeyId = prefs.getInt('barcode_trigger_key');
    });
  }

  Future<void> _setupHardwareKey(String keyPrefName, String title) async {
    // ValueNotifier ใช้อัปเดต dialog จากภายนอก StatefulBuilder
    final detectedKey = ValueNotifier<int?>(null);

    // เปิดโหมดจับปุ่มใน MainActivity
    try {
      await _uhfChannel.invokeMethod('startKeyCapture');
    } catch (_) {}

    // รับ keyCode จาก native เมื่อผู้ใช้กดปุ่ม
    _keyCaptureChannel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onKeyCaptured') {
        detectedKey.value = call.arguments as int?;
      }
    });

    await showDialog(
      context: context,
      builder: (ctx) {
        return ValueListenableBuilder<int?>(
          valueListenable: detectedKey,
          builder: (ctx, keyId, _) {
            return AlertDialog(
              title: Text("ตั้งค่า $title"),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "กรุณากดปุ่มที่ด้ามจับหรือข้างเครื่อง\nเพื่อบันทึกการจดจำปุ่ม",
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: keyId != null
                          ? Colors.blue.shade50
                          : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: keyId != null ? Colors.blue : Colors.grey,
                        width: 2,
                      ),
                    ),
                    child: Text(
                      keyId != null ? "Key ID: $keyId" : "รอการกดปุ่ม...",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: keyId != null ? Colors.blue : Colors.grey,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text("ยกเลิก",
                      style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  onPressed: keyId != null
                      ? () async {
                          final prefs =
                              await SharedPreferences.getInstance();
                          await prefs.setInt(keyPrefName, keyId);
                          _loadHardwareKeys();
                          if (mounted) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('บันทึกปุ่ม $title สำเร็จ'),
                                backgroundColor: Colors.green,
                              ),
                            );
                          }
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF007AFF),
                      foregroundColor: Colors.white),
                  child: const Text("บันทึก"),
                ),
              ],
            );
          },
        );
      },
    );

    // ปิดโหมดจับปุ่ม + ล้าง handler
    try {
      await _uhfChannel.invokeMethod('stopKeyCapture');
    } catch (_) {}
    _keyCaptureChannel.setMethodCallHandler(null);
    detectedKey.dispose();
  }

  Future<void> _checkOrgSelectionPermission() async {
    try {
      // ✅ ใช้ ApiService แทนการเขียน http เอง
      final response = await ApiService.checkOrgSelectionPermission();
      if (response.statusCode == 200) {
        setState(() => _canSwitchOrg = true);
      } else {
        setState(() => _canSwitchOrg = false);
      }
    } catch (e) {
      setState(() => _canSwitchOrg = false);
    }
  }

  Future<void> _showOrganizationSelector() async {
    setState(() => _isLoadingSwitch = true);
    
    try {
      // ✅ ใช้ ApiService แทน
      final response = await ApiService.getSelectableOrgs();

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<dynamic> orgList = [];
        
        if (data is Map && data.containsKey('data')) {
           orgList = data['data'];
        } else if (data is List) {
           orgList = data;
        }

        if (mounted) {
          setState(() => _isLoadingSwitch = false);
          _buildOrgBottomSheet(orgList);
        }
      } else {
        if (mounted) {
          setState(() => _isLoadingSwitch = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('ดึงข้อมูลองค์กรไม่สำเร็จ'), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingSwitch = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('เกิดข้อผิดพลาดในการเชื่อมต่อเครือข่าย'), backgroundColor: Colors.red));
      }
    }
  }

  void _buildOrgBottomSheet(List<dynamic> orgList) {
    if (orgList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ไม่พบองค์กรที่สามารถเลือกได้')));
      return;
    }

    String currentOrgId = UserToken.getOrgId();

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext context) {
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("เลือกองค์กรที่ต้องการเข้าใช้งาน", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: orgList.length,
                  itemBuilder: (context, index) {
                    final org = orgList[index];
                    final orgId = org['id']?.toString() ?? org['organizationID']?.toString();
                    final orgName = org['name'] ?? org['organizationName'] ?? 'Unknown Org';
                    
                    bool isCurrent = orgId == currentOrgId;

                    return ListTile(
                      leading: Icon(
                        isCurrent ? Icons.business : Icons.business_outlined,
                        color: isCurrent ? const Color(0xFF007AFF) : Colors.grey,
                      ),
                      title: Text(
                        orgName,
                        style: TextStyle(
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                          color: isCurrent ? const Color(0xFF007AFF) : Colors.black,
                        ),
                      ),
                      trailing: isCurrent
                          ? const Icon(Icons.check_circle, color: Color(0xFF007AFF))
                          : null,
                      onTap: () {
                        Navigator.pop(context);
                        if (!isCurrent && orgId != null) {
                          _switchOrganization(int.parse(orgId), orgName);
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _switchOrganization(int newOrgId, String orgName) async {
    setState(() => _isLoadingSwitch = true);
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext c) => const Center(child: CircularProgressIndicator()),
    );

    try {
      // ✅ ใช้ ApiService โยนแค่ไอดีองค์กรเข้าไป
      final response = await ApiService.switchOrganization(newOrgId);

      Navigator.pop(context); 
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        
        String? newToken = data['accessToken'] ?? data['token'];
        String? newRefreshToken = data['refreshToken'];
        Map<String, dynamic>? newUserData = data['user'];

        if (newToken != null && newUserData != null) {
          UserToken.value = newToken;
          UserToken.userData = newUserData;

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('user_token', newToken);
          await prefs.setString('user_data', jsonEncode(newUserData));
          if (newRefreshToken != null) {
            await prefs.setString('refresh_token', newRefreshToken);
          }

          if (mounted) {
            setState(() => _isLoadingSwitch = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('สลับไปยัง "$orgName" สำเร็จ!'), backgroundColor: Colors.green),
            );
            
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const LoginPage()),
              (route) => false,
            );
          }
        }
      } else {
        if (mounted) {
          setState(() => _isLoadingSwitch = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('เปลี่ยนองค์กรไม่สำเร็จ'), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      Navigator.pop(context);
      if (mounted) {
        setState(() => _isLoadingSwitch = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('เกิดข้อผิดพลาดในการเชื่อมต่อเครือข่าย'), backgroundColor: Colors.red));
      }
    }
  }

  void _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_token');
    await prefs.remove('user_data');
    
    UserToken.value = null;
    UserToken.userData = null;

    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginPage()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    String userName = UserToken.userData?['username'] ?? UserToken.userData?['name'] ?? "Unknown User";
    String userEmail = UserToken.userData?['email'] ?? "No Email";
    String orgIdDisplay = UserToken.getOrgId();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text("โปรไฟล์ของฉัน"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Center(
              child: CircleAvatar(
                radius: 45,
                backgroundColor: Color(0xFF007AFF),
                child: Icon(Icons.person, size: 50, color: Colors.white),
              ),
            ),
            const SizedBox(height: 15),
            Text(userName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 5),
            Text(userEmail, style: const TextStyle(color: Colors.grey, fontSize: 16)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text("Organization ID: $orgIdDisplay",
                  style: const TextStyle(color: Color(0xFF007AFF), fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 30),

            if (_canSwitchOrg)
              Card(
                elevation: 0,
                color: Colors.white,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
                child: ListTile(
                  leading: const Icon(Icons.swap_horiz, color: Color(0xFF007AFF)),
                  title: const Text("สลับองค์กร (Switch Organization)", style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text("เฉพาะ Super Admin", style: TextStyle(fontSize: 12)),
                  trailing: _isLoadingSwitch
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
                  onTap: _isLoadingSwitch ? null : _showOrganizationSelector,
                ),
              ),

            Card(
              elevation: 0,
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
              child: ListTile(
                leading: const Icon(Icons.nfc, color: Colors.green),
                title: const Text("ตั้งค่าปุ่มสแกน RFID", style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(_rfidKeyId != null ? "รหัสปุ่มปัจจุบัน: $_rfidKeyId" : "ยังไม่ได้ตั้งค่า", 
                               style: TextStyle(color: _rfidKeyId != null ? Colors.green : Colors.red, fontSize: 12)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
                onTap: () => _setupHardwareKey('rfid_trigger_key', 'ปุ่มสแกน RFID'),
              ),
            ),

            Card(
              elevation: 0,
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
              child: ListTile(
                leading: const Icon(Icons.qr_code_scanner, color: Colors.orange),
                title: const Text("ตั้งค่าปุ่มสแกน Barcode", style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(_barcodeKeyId != null ? "รหัสปุ่มปัจจุบัน: $_barcodeKeyId" : "ยังไม่ได้ตั้งค่า", 
                               style: TextStyle(color: _barcodeKeyId != null ? Colors.orange : Colors.red, fontSize: 12)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
                onTap: () => _setupHardwareKey('barcode_trigger_key', 'ปุ่มสแกน Barcode'),
              ),
            ),

            Card(
              elevation: 0,
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 30),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
              child: const ListTile(
                leading: Icon(Icons.info_outline, color: Colors.grey),
                title: Text("เวอร์ชันแอปพลิเคชัน"),
                trailing: Text("1.0.2", style: TextStyle(color: Colors.grey)),
              ),
            ),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _logout,
                icon: const Icon(Icons.logout, color: Colors.red),
                label: const Text("ออกจากระบบ", style: TextStyle(fontSize: 16, color: Colors.red, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.red),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}