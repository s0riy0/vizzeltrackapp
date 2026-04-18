import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http; // ใช้ชั่วคราวสำหรับ _fetchUsers
import 'api_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'register_page.dart';
import 'checking_full_system.dart';
import 'profile_Page.dart';
import 'login.dart';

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

  Future<void> _checkLoginStatus() async {
    await Future.delayed(const Duration(seconds: 1));
    final prefs = await SharedPreferences.getInstance();

    final savedBaseUrl = prefs.getString('base_url');
    if (savedBaseUrl != null && savedBaseUrl.isNotEmpty) {
      ApiService.baseUrl = savedBaseUrl;
    }

    final token = prefs.getString('user_token');
    final userDataString = prefs.getString('user_data');

    if (token != null && token.isNotEmpty && userDataString != null) {
      setState(() {
        UserToken.value = token;
        UserToken.userData = jsonDecode(userDataString);
      });
      if (mounted) {
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (context) => const HomePage()));
      }
    } else {
      if (mounted) {
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (context) => const LoginPage()));
      }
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

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;

  final List<Widget> _pages = [
    const HomeTab(),
    const RegisterPage(),
    const CheckingJobListScreen(),
    const CheckingJobListScreen(),
    const ProfilePage(),
  ];

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _selectedIndex == 0
          ? AppBar(
              title: Image.asset(
                'assets/images/vizzel_logo.png',
                height: 50.h,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  return Text("Vizzel Track",
                      style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                          fontSize: 18.sp));
                },
              ),
              centerTitle: true,
              automaticallyImplyLeading: false,
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              elevation: 0,
            )
          : null,
      body: _pages[_selectedIndex],
      bottomNavigationBar: Container(
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 85.h,
            child: Stack(
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.none,
              children: [
                Container(
                  height: 60.h,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                          color: Colors.grey.withOpacity(0.2),
                          blurRadius: 10.r,
                          offset: Offset(0, -5.h)),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildTabItem(icon: Icons.home, label: "Home", index: 0),
                      _buildTabItem(
                          icon: Icons.app_registration,
                          label: "Register",
                          index: 1),
                      SizedBox(width: 60.w),
                      _buildTabItem(
                          icon: Icons.fact_check_outlined,
                          label: "Checking",
                          index: 3),
                      _buildTabItem(
                          icon: Icons.person_outline,
                          label: "Profile",
                          index: 4),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 20.h,
                  child: GestureDetector(
                    onTap: () => _onItemTapped(2),
                    child: Container(
                      width: 65.w,
                      height: 65.w,
                      decoration: BoxDecoration(
                        color: const Color(0xFF007AFF),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                              color: const Color(0xFF007AFF).withOpacity(0.4),
                              blurRadius: 10.r,
                              offset: Offset(0, 4.h)),
                        ],
                        border: Border.all(color: Colors.white, width: 4.w),
                      ),
                      child: Icon(Icons.qr_code_scanner,
                          color: Colors.white, size: 32.w),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabItem(
      {required IconData icon, required String label, required int index}) {
    final isSelected = _selectedIndex == index;
    return InkWell(
      onTap: () => _onItemTapped(index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon,
              color: isSelected ? const Color(0xFF007AFF) : Colors.grey,
              size: 24.w),
          Text(label,
              style: TextStyle(
                  color: isSelected ? const Color(0xFF007AFF) : Colors.grey,
                  fontSize: 12.sp))
        ],
      ),
    );
  }
}

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> with WidgetsBindingObserver {
  int _selectedTab = 0;
  bool _isLoading = true;
  List<dynamic> _registeredAssets = [];
  List<dynamic> _unregisteredAssets = [];
  final TextEditingController _searchController = TextEditingController();

  static const platform = MethodChannel('com.example.assetcouting/uhf');
  static const eventChannel =
      EventChannel('com.example.assetcouting/uhf_event');
  StreamSubscription? _uhfSubscription;
  bool _isCameraOpen = false;

  int? _rfidKeyId;
  int? _barcodeKeyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSavedKeys();
    HardwareKeyboard.instance.addHandler(_onKey);
    _initUHF();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    _fetchAssets();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      debugPrint("🔄 App Resumed: Re-initializing UHF in Home");
      _loadSavedKeys();
      _initUHF();
    } else if (state == AppLifecycleState.paused) {
      debugPrint("💤 App Paused: Stopping UHF in Home");
      try {
        platform.invokeMethod('stopScan');
        platform.invokeMethod('close');
      } catch (e) {
        debugPrint("Error pausing UHF: $e");
      }
    }
  }

  Future<void> _loadSavedKeys() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _rfidKeyId = prefs.getInt('rfid_trigger_key');
        _barcodeKeyId = prefs.getInt('barcode_trigger_key');
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _uhfSubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _initUHF() async {
    try {
      _uhfSubscription?.cancel();
      _uhfSubscription = eventChannel
          .receiveBroadcastStream()
          .listen(_onUHFEvent, onError: (error) {
        debugPrint("🔴 UHF Stream Error: $error");
      });
      await platform.invokeMethod('initUHF');
    } catch (e) {
      debugPrint('Error Init UHF: $e');
    }
  }

  void _onUHFEvent(Object? event) {
    if (!mounted || _isCameraOpen) return;
    if (event is String) {
      String raw = event.replaceAll(" ", "").toUpperCase();
      while (raw.isNotEmpty) {
        if (raw.length < 4) break;
        try {
          int lenByte = int.parse(raw.substring(0, 2), radix: 16);
          int totalCharLen = (lenByte + 1) * 2;
          if (raw.length < totalCharLen) break;
          String packet = raw.substring(0, totalCharLen);
          raw = raw.substring(totalCharLen);
          if (packet.length >= 14) {
            int epcLen = int.parse(packet.substring(12, 14), radix: 16);
            int epcStartIndex = 14;
            int epcEndIndex = 14 + (epcLen * 2);
            if (epcEndIndex <= packet.length) {
              String epcHex = packet.substring(epcStartIndex, epcEndIndex);
              _processScannedTag(epcHex);
            }
          }
        } catch (_) {
          break;
        }
      }
    }
  }

  void _processScannedTag(String codeInput) {
    if (_isCameraOpen) return;
    String rfidAscii = "";
    try {
      List<int> bytes = [];
      for (int i = 0; i < codeInput.length; i += 2) {
        bytes.add(int.parse(codeInput.substring(i, i + 2), radix: 16));
      }
      rfidAscii = utf8.decode(bytes, allowMalformed: true).trim();
    } catch (e) {
      debugPrint('Error Decoding: $e');
    }

    String scanResult =
        (rfidAscii.isNotEmpty && RegExp(r'^[a-zA-Z0-9]+$').hasMatch(rfidAscii))
            ? rfidAscii
            : codeInput;

    scanResult = scanResult.trim();

    setState(() {
      _searchController.text = scanResult;
    });

    try {
      platform.invokeMethod('beep');
    } catch (e) {
      debugPrint('Beep Error: $e');
    }

    _fetchAssets();
  }

  bool _onKey(KeyEvent event) {
    if (ModalRoute.of(context)?.isCurrent != true) return false;

    bool isRfidTrigger =
        (_rfidKeyId != null && event.logicalKey.keyId == _rfidKeyId) ||
            event.logicalKey.keyLabel == "Scan" ||
            event.logicalKey.keyId == 49 ||
            event.logicalKey.keyId == 135;

    bool isBarcodeTrigger =
        (_barcodeKeyId != null && event.logicalKey.keyId == _barcodeKeyId);

    if (isRfidTrigger) {
      if (event is KeyDownEvent) {
        try {
          platform.invokeMethod('startScan');
        } catch (e) {
          debugPrint('Error: $e');
        }
      } else if (event is KeyUpEvent) {
        try {
          platform.invokeMethod('stopScan');
        } catch (e) {
          debugPrint('Error: $e');
        }
      }
      return true;
    }

    if (isBarcodeTrigger) {
      return false;
    }

    return false;
  }

  Future<void> _fetchAssets() async {
    String orgId = UserToken.getOrgId();
    if (orgId.isEmpty || orgId == "0") {
      try {
        final response = await ApiService.getMe();
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          setState(() {
            UserToken.userData = data;
          });
          orgId = UserToken.getOrgId();
        }
      } catch (e) {
        debugPrint('Error: $e');
      }
    }

    if (orgId.isEmpty || orgId == "0") {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() => _isLoading = true);

    String searchText = _searchController.text.trim();

    try {
      final responses = await Future.wait([
        ApiService.getAssetsByOrg(orgId, 1, 10000,
            hasRfid: true, search: searchText),
        ApiService.getAssetsByOrg(orgId, 1, 10000,
            hasRfid: false, search: searchText),
      ]);

      List<dynamic> allAssets = [];

      void mergeData(http.Response res) {
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is List) {
            allAssets.addAll(data);
          } else if (data['data'] != null && data['data'] is List) {
            allAssets.addAll(data['data']);
          }
        }
      }

      mergeData(responses[0]);
      mergeData(responses[1]);

      List<dynamic> finalRegistered = [];
      List<dynamic> finalUnregistered = [];
      Set<String> processedIds = {};

      for (var item in allAssets) {
        String id = item['id'].toString();
        if (processedIds.contains(id)) continue;
        processedIds.add(id);

        var rawRfid = item['rfidNum'] ?? item['rfid'] ?? item['rfid_code'];
        String rfid = (rawRfid ?? "").toString().trim().toUpperCase();

        bool isReal =
            rfid.isNotEmpty && rfid != "-" && !rfid.startsWith("RFID-");

        if (isReal) {
          finalRegistered.add(item);
        } else {
          finalUnregistered.add(item);
        }
      }

      setState(() {
        _registeredAssets = finalRegistered;
        _unregisteredAssets = finalUnregistered;
      });
    } catch (e) {
      debugPrint("Error fetching assets");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        _searchController.clear();
        await _fetchAssets();
      },
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.all(16.w),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                style: TextStyle(fontSize: 14.sp, color: Colors.black),
                onSubmitted: (_) => _fetchAssets(),
                decoration: InputDecoration(
                  hintText: "พิมพ์ค้นหา หรือ สแกน...",
                  hintStyle: TextStyle(fontSize: 14.sp),
                  prefixIcon: Icon(Icons.search, size: 20.w),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_searchController.text.isNotEmpty)
                        IconButton(
                          icon:
                              Icon(Icons.clear, size: 20.w, color: Colors.grey),
                          onPressed: () {
                            _searchController.clear();
                            _fetchAssets();
                          },
                        ),
                      IconButton(
                        icon: Icon(Icons.qr_code_scanner,
                            size: 24.w, color: const Color(0xFF007AFF)),
                        onPressed: () async {
                          _isCameraOpen = true;
                          final scannedCode = await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const CameraScannerScreen()),
                          );
                          _isCameraOpen = false;

                          if (scannedCode != null && scannedCode is String) {
                            setState(() {
                              _searchController.text = scannedCode;
                            });
                            _fetchAssets();
                          }
                        },
                      ),
                      SizedBox(width: 8.w),
                    ],
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30.r),
                      borderSide: BorderSide.none),
                  contentPadding:
                      EdgeInsets.symmetric(vertical: 0.h, horizontal: 16.w),
                ),
              ),
            ),
            Row(
              children: [
                _buildTabButton(
                    "ลงทะเบียนแล้ว (${_registeredAssets.length})", 0),
                _buildTabButton(
                    "ยังไม่ลงทะเบียน (${_unregisteredAssets.length})", 1),
              ],
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _buildAssetList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton(String title, int index) {
    bool isSelected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 12.h),
          decoration: BoxDecoration(
              color: isSelected ? const Color(0xFF007AFF) : Colors.white,
              border: Border(
                  bottom: BorderSide(
                      color: isSelected
                          ? const Color(0xFF007AFF)
                          : Colors.grey.shade300,
                      width: 3.h))),
          child: Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: isSelected ? Colors.white : Colors.grey,
                  fontSize: 13.sp,
                  fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  Widget _buildAssetList() {
    final list = _selectedTab == 0 ? _registeredAssets : _unregisteredAssets;
    if (list.isEmpty) {
      return Center(
          child: Text("ไม่พบข้อมูล",
              style: TextStyle(color: Colors.grey, fontSize: 14.sp)));
    }

    return ListView.separated(
      padding: EdgeInsets.all(16.w),
      itemCount: list.length,
      separatorBuilder: (c, i) => SizedBox(height: 10.h),
      itemBuilder: (context, index) {
        final item = list[index];
        var rawRfid = item['rfidNum'] ?? item['rfid'] ?? item['rfid_code'];
        String rfidDisplay =
            _selectedTab == 0 ? (rawRfid?.toString() ?? "-") : "-";

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12.r),
            boxShadow: [
              BoxShadow(
                  color: Colors.grey.withOpacity(0.1),
                  blurRadius: 4.r,
                  offset: Offset(0, 2.h))
            ],
          ),
          child: ListTile(
            onTap: () {
              Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) =>
                              AssetDetailPage(assetId: item['id'].toString())))
                  .then((_) => _fetchAssets());
            },
            leading: CircleAvatar(
              backgroundColor: _selectedTab == 0
                  ? Colors.green.shade100
                  : Colors.grey.shade200,
              radius: 20.r,
              child: Icon(Icons.inventory,
                  color: _selectedTab == 0 ? Colors.green : Colors.grey,
                  size: 20.w),
            ),
            title: Text(item['assetName'] ?? item['name'] ?? "Unknown",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15.sp,
                    color: Colors.black)),
            subtitle: Text(
                "ID: ${item['assetNumber'] ?? '-'} | Tag Number: $rfidDisplay",
                style: TextStyle(fontSize: 12.sp, color: Colors.grey[700])),
            trailing:
                Icon(Icons.arrow_forward_ios, size: 16.w, color: Colors.grey),
          ),
        );
      },
    );
  }
}

class AssetDetailPage extends StatefulWidget {
  final String assetId;
  const AssetDetailPage({super.key, required this.assetId});

  @override
  State<AssetDetailPage> createState() => _AssetDetailPageState();
}

class _AssetDetailPageState extends State<AssetDetailPage> {
  Map<String, dynamic> _assetData = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchDetail();
  }

  Future<void> _fetchDetail() async {
    try {
      final data = await ApiService.getAssetDetail(widget.assetId);
      if (data != null) {
        setState(() {
          _assetData = data;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    String imgUrl = "";
    if (_assetData['images'] != null &&
        (_assetData['images'] as List).isNotEmpty) {
      var first = (_assetData['images'] as List)[0];
      if (first is Map) {
        imgUrl = first['image'] ?? "";
      } else if (first is String) {
        imgUrl = first;
      }
    }
    if (imgUrl.isEmpty) {
      imgUrl = _assetData['image'] ?? _assetData['asset_image'] ?? "";
    }

    imgUrl = imgUrl.replaceAll('\\', '/').replaceAll('backend/', '');

    if (imgUrl.isNotEmpty && !imgUrl.startsWith('http')) {
      try {
        String origin = Uri.parse(ApiService.baseUrl).origin;
        if (!imgUrl.startsWith('/')) imgUrl = '/$imgUrl';
        imgUrl = "$origin$imgUrl";
      } catch (e) {
        debugPrint("URL Parse Error: $e");
      }
    }

    String holderName = "-";

    if (_assetData['users'] != null &&
        _assetData['users'] is List &&
        (_assetData['users'] as List).isNotEmpty) {
      var u = _assetData['users'][0];
      String fName = u['name']?.toString() ?? "";
      String sName = u['surname']?.toString() ?? "";
      String fullName = "$fName $sName".trim();

      holderName = fullName.isNotEmpty
          ? fullName
          : (u['username']?.toString() ?? u['email']?.toString() ?? "-");
    } else if (_assetData['user'] != null && _assetData['user'] is Map) {
      var u = _assetData['user'];
      String fName = u['name']?.toString() ?? "";
      String sName = u['surname']?.toString() ?? "";
      String fullName = "$fName $sName".trim();

      holderName = fullName.isNotEmpty
          ? fullName
          : (u['username']?.toString() ?? u['email']?.toString() ?? "-");
    }

    if (holderName == "-" || holderName == "null") {
      holderName = "-";
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text("รายละเอียดครุภัณฑ์", style: TextStyle(fontSize: 18.sp)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 250.h,
              width: double.infinity,
              color: Colors.grey[200],
              child: imgUrl.isNotEmpty
                  ? Image.network(
                      imgUrl,
                      headers: {
                        "Authorization": "Bearer ${UserToken.value}",
                        "Accept": "application/json",
                      },
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) {
                        return Icon(Icons.broken_image,
                            size: 50.w, color: Colors.grey);
                      },
                    )
                  : Icon(Icons.image, size: 80.w, color: Colors.grey),
            ),
            Padding(
              padding: EdgeInsets.all(20.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_assetData['assetName'] ?? "Unknown",
                      style: TextStyle(
                          fontSize: 22.sp,
                          fontWeight: FontWeight.bold,
                          color: Colors.black)),
                  SizedBox(height: 15.h),
                  _detailRow(
                      Icons.qr_code, "รหัสครุภัณฑ์", _assetData['assetNumber']),
                  _detailRow(Icons.nfc, "Tag Number", _assetData['rfidNum']),
                  _detailRow(Icons.info_outline, "สถานะ",
                      _assetData['assetStatusName'] ?? "ไม่ระบุสถานะ"),
                  Divider(height: 30.h),
                  _detailRow(Icons.location_on, "ตึก",
                      "${_assetData['buildingName'] ?? '-'} "),
                  _detailRow(Icons.location_on, "ห้อง",
                      "${_assetData['roomName'] ?? '-'} "),
                  _detailRow(Icons.person, "ผู้ถือครอง", holderName),
                  SizedBox(height: 20.h),
                  Text("รายละเอียดเพิ่มเติม:",
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16.sp,
                          color: Colors.black)),
                  SizedBox(height: 5.h),
                  Text(_assetData['assetDetail'] ?? "-",
                      style:
                          TextStyle(fontSize: 14.sp, color: Colors.grey[800])),
                  SizedBox(height: 80.h),
                ],
              ),
            )
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) => AssetEditPage(
                      assetId: widget.assetId,
                      initialData: _assetData))).then((val) {
            if (val != null) {
              if (val is Map && val['holderName'] != null) {
                setState(() {
                  _assetData['user'] = {'name': val['holderName']};
                  _assetData['users'] = [
                    {'name': val['holderName']}
                  ];
                });
              }
              _fetchDetail();
            }
          });
        },
        label: Text("แก้ไขข้อมูล", style: TextStyle(fontSize: 14.sp)),
        icon: Icon(Icons.edit, size: 20.w),
        backgroundColor: const Color(0xFF007AFF),
        foregroundColor: Colors.white,
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String? value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8.h),
      child: Row(
        children: [
          Icon(icon, size: 20.w, color: Colors.grey),
          SizedBox(width: 10.w),
          Text("$label: ",
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14.sp,
                  color: Colors.black)),
          Expanded(
              child: Text(value ?? "-",
                  style: TextStyle(fontSize: 14.sp, color: Colors.black))),
        ],
      ),
    );
  }
}

class AssetEditPage extends StatefulWidget {
  final String assetId;
  final Map<String, dynamic> initialData;
  const AssetEditPage(
      {super.key, required this.assetId, required this.initialData});

  @override
  State<AssetEditPage> createState() => _AssetEditPageState();
}

class _AssetEditPageState extends State<AssetEditPage>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _rfidController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();

  final FocusNode _hiddenFocusNode = FocusNode();
  final TextEditingController _hiddenController = TextEditingController();
  final FocusNode _nameFocusNode = FocusNode();
  bool _isTypingName = false;

  List<Map<String, dynamic>> _userList = [];
  List<Building> _buildingList = [];
  List<Room> _roomList = [];
  List<dynamic> _allAssetsCheck = [];

  List<Map<String, dynamic>> _statusList = [];
  String? _selectedStatusId;
  bool _isStatusLocked = false;

  String? _selectedUserId;
  String? _selectedBuildingId;
  String? _selectedRoomId;

  File? _imageFile;
  String? _currentImageUrl;

  bool _isCameraOpen = false;
  String _scanErrorMsg = "";

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initData();
    _loadAssetsForCheck();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {}

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rfidController.dispose();
    _nameController.dispose();
    _hiddenFocusNode.dispose();
    _hiddenController.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadAssetsForCheck() async {
    String orgId = UserToken.getOrgId();
    if (orgId.isEmpty) return;

    try {
      final response = await ApiService.getAssetsByOrg(orgId, 1, 10000);
      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json is Map && json.containsKey('data')) {
          setState(() => _allAssetsCheck = json['data']);
        } else if (json is List) {
          setState(() => _allAssetsCheck = json);
        }
      }
    } catch (e) {
      debugPrint("Error loading assets for check");
    }
  }

  void _initData() {
    _rfidController.text = widget.initialData['rfidNum'] ?? "";
    _nameController.text = widget.initialData['assetName'] ?? "";

    _isStatusLocked = widget.initialData['statusIsLocked'] ?? false;
    var statusId = widget.initialData['assetStatusID'] ??
        widget.initialData['assetStatusId'];
    if (statusId != null) {
      _selectedStatusId = statusId.toString();
    }

    String img = "";
    if (widget.initialData['images'] != null &&
        (widget.initialData['images'] as List).isNotEmpty) {
      var first = (widget.initialData['images'] as List)[0];
      if (first is Map) {
        img = first['image'] ?? "";
      } else if (first is String) {
        img = first;
      }
    }
    if (img.isEmpty) {
      img = widget.initialData['image'] ??
          widget.initialData['asset_image'] ??
          "";
    }

    img = img.replaceAll('\\', '/');
    img = img.replaceAll('backend/', '');

    if (img.isNotEmpty && !img.startsWith('http')) {
      try {
        String origin = Uri.parse(ApiService.baseUrl).origin;
        if (!img.startsWith('/')) img = '/$img';
        _currentImageUrl = "$origin$img";
      } catch (e) {}
    }

    var uId = widget.initialData['userId'] ??
        widget.initialData['user_id'] ??
        widget.initialData['userID'];
    if (uId != null) {
      _selectedUserId = uId.toString();
    } else {
      if (widget.initialData['users'] != null &&
          (widget.initialData['users'] as List).isNotEmpty) {
        _selectedUserId = widget.initialData['users'][0]['id']?.toString();
      } else if (widget.initialData['user'] != null &&
          widget.initialData['user'] is Map) {
        _selectedUserId = widget.initialData['user']['id']?.toString();
      }
    }

    var bId = widget.initialData['buildingId'] ??
        widget.initialData['buildingID'] ??
        widget.initialData['building_id'];
    if (bId != null) {
      _selectedBuildingId = bId.toString();
      _fetchRooms(_selectedBuildingId!);
    }

    var rId = widget.initialData['roomId'] ??
        widget.initialData['roomID'] ??
        widget.initialData['room_id'];
    if (rId != null) {
      _selectedRoomId = rId.toString();
    }

    _fetchUsers();
    _fetchBuildings();
    _fetchStatuses();
  }

  Future<void> _fetchStatuses() async {
    String orgId = UserToken.getOrgId();
    try {
      final statuses = await ApiService.getAllStatuses(orgId);
      final cleanList = <Map<String, dynamic>>[];
      for (var e in statuses) {
        bool isLocked = e['isLocked'] == true ||
            e['isLocked'] == 1 ||
            e['isLocked'] == 'true';
        if (!isLocked || e['id'].toString() == _selectedStatusId) {
          cleanList.add({
            "id": e['id'].toString(),
            "name": e['name']?.toString() ?? "ไม่ระบุ"
          });
        }
      }
      setState(() => _statusList = cleanList);
    } catch (e) {
      debugPrint("❌ Status Exception: $e");
    }
  }

  Future<void> _fetchUsers() async {
    String orgId = UserToken.getOrgId();
    // ✅ ไม่ต้องใช้ Uri.parse และ http.get เองแล้ว เรียก ApiService ได้เลย
    try {
      final response = await ApiService.getUsers(orgId);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<dynamic> list = (data is List) ? data : (data['data'] ?? []);
        final unique = <String>{};
        final cleanList = <Map<String, dynamic>>[];

        for (var e in list) {
          var userObj = e['user'] ?? e;
          String uId = (userObj['id'] ?? e['id'])?.toString() ?? "";

          if (uId.isNotEmpty && unique.add(uId)) {
            cleanList.add({
              "id": uId,
              "name": userObj['name'] != null
                  ? "${userObj['name']} ${userObj['surname'] ?? ''}".trim()
                  : (userObj['username']?.toString() ??
                      userObj['email']?.toString() ??
                      "ไม่ระบุชื่อ")
            });
          }
        }
        if (mounted) {
          setState(() => _userList = cleanList);
        }
      }
    } catch (e) {
      debugPrint("❌ Users Exception: $e");
    }
  }

  Future<void> _fetchBuildings() async {
    String orgId = UserToken.getOrgId();
    try {
      final list = await ApiService.getBuildings(orgId);
      setState(() {
        _buildingList = list;
      });
    } catch (e) {
      debugPrint("❌ Buildings Exception: $e");
    }
  }

  Future<void> _fetchRooms(String buildingId) async {
    try {
      final list = await ApiService.getRooms(buildingId);
      setState(() {
        _roomList = list;
      });
    } catch (e) {
      debugPrint('Error: $e');
    }
  }

  Future<void> _pickImage() async {
    if (await Permission.camera.request().isGranted) {
      final cameras = await availableCameras();
      if (cameras.isNotEmpty) {
        _isCameraOpen = true;

        final XFile? photo = await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => CustomCameraScreen(camera: cameras.first)));

        _isCameraOpen = false;

        if (photo != null) {
          setState(() {
            _imageFile = File(photo.path);
          });
        }
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text("ไม่พบกล้อง")));
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("กรุณาอนุญาตให้ใช้กล้อง")));
    }
  }

  Future<void> _saveData() async {
    if (!_formKey.currentState!.validate()) return;

    if (_scanErrorMsg.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("กรุณาเปลี่ยน RFID ที่ซ้ำก่อนบันทึก")));
      return;
    }

    bool infoUpdated = false;
    try {
      var res = await ApiService.updateAssetMaster(
        widget.assetId,
        rfidNum: _rfidController.text.isNotEmpty
            ? _rfidController.text.trim()
            : null,
        assetName: _nameController.text.isNotEmpty
            ? _nameController.text.trim()
            : null,
        userId: _selectedUserId,
        assetStatusId: (_selectedStatusId != null && !_isStatusLocked)
            ? _selectedStatusId
            : null,
        imageFile: _imageFile,
      );
      infoUpdated = (res.statusCode == 200 || res.statusCode == 201);
    } catch (e) {
      _showError(
          "เกิดข้อผิดพลาด", "ไม่สามารถบันทึกข้อมูลได้ กรุณาลองใหม่อีกครั้ง");
      return;
    }

    bool roomMoved = true;
    String oldRoomId = widget.initialData['roomId']?.toString() ?? "";
    if (_selectedRoomId != null && _selectedRoomId != oldRoomId) {
      roomMoved =
          await ApiService.moveAssetRoom(widget.assetId, _selectedRoomId!);
    }

    if (infoUpdated && roomMoved) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("บันทึกข้อมูลสำเร็จ"),
            backgroundColor: Colors.green));

        String? newHolderName;
        if (_selectedUserId != null) {
          try {
            newHolderName = _userList.firstWhere(
                (e) => e['id'].toString() == _selectedUserId)['name'];
          } catch (_) {}
        }

        Navigator.pop(context, {
          "updated": true,
          "holderName": newHolderName,
        });
      }
    }
  }

  void _showError(String title, String content) {
    if (!mounted) return;
    showDialog(
        context: context,
        builder: (c) => AlertDialog(
                title: Text(title, style: TextStyle(fontSize: 16.sp)),
                content: SingleChildScrollView(
                    child: Text(content, style: TextStyle(fontSize: 14.sp))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: Text("ปิด", style: TextStyle(fontSize: 14.sp)))
                ]));
  }

  String? _getValidValue(String? val, List<dynamic> list) {
    if (val == null) return null;
    if (list.isEmpty) return null;

    if (list.first is Building) {
      return list.any((e) => (e as Building).id == val) ? val : null;
    } else if (list.first is Room) {
      return list.any((e) => (e as Room).id == val) ? val : null;
    } else {
      return list.any((e) => e['id'] == val) ? val : null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        if (_isTypingName) {
          setState(() => _isTypingName = false);
          SystemChannels.textInput.invokeMethod('TextInput.hide');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text("แก้ไขข้อมูลครุภัณฑ์", style: TextStyle(fontSize: 18.sp)),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
        body: Stack(
          children: [
            SingleChildScrollView(
              padding: EdgeInsets.all(20.w),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: _pickImage,
                        child: Container(
                          height: 150.w,
                          width: 150.w,
                          decoration: BoxDecoration(
                              color: Colors.grey[200],
                              borderRadius: BorderRadius.circular(10.r),
                              border: Border.all(color: Colors.grey.shade400)),
                          child: _imageFile != null
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(10.r),
                                  child: Image.file(_imageFile!,
                                      fit: BoxFit.cover))
                              : (_currentImageUrl != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(10.r),
                                      child: Image.network(_currentImageUrl!,
                                          headers: {
                                            "Authorization":
                                                "Bearer ${UserToken.value}",
                                            "Accept": "application/json",
                                          },
                                          fit: BoxFit.cover,
                                          errorBuilder: (c, e, s) => Icon(
                                              Icons.broken_image,
                                              size: 40.w)))
                                  : Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                          Icon(Icons.camera_alt,
                                              size: 40.w, color: Colors.grey),
                                          Text("แตะเพื่อถ่ายรูป",
                                              style: TextStyle(
                                                  fontSize: 14.sp,
                                                  color: Colors.black87))
                                        ])),
                        ),
                      ),
                    ),
                    SizedBox(height: 20.h),
                    Text("ชื่อครุภัณฑ์:",
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.sp,
                            color: Colors.black)),
                    SizedBox(height: 5.h),
                    if (!_isTypingName)
                      GestureDetector(
                        onTap: () {
                          setState(() => _isTypingName = true);
                          Future.delayed(const Duration(milliseconds: 100), () {
                            if (mounted) {
                              FocusScope.of(context)
                                  .requestFocus(_nameFocusNode);
                              SystemChannels.textInput
                                  .invokeMethod('TextInput.show');
                            }
                          });
                        },
                        child: Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(
                              horizontal: 12.w, vertical: 16.h),
                          decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: Colors.grey),
                              borderRadius: BorderRadius.circular(10.r)),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                    _nameController.text.isEmpty
                                        ? "แตะเพื่อพิมพ์ชื่อ..."
                                        : _nameController.text,
                                    style: TextStyle(
                                        fontSize: 14.sp,
                                        color: _nameController.text.isEmpty
                                            ? Colors.grey[600]
                                            : Colors.black),
                                    overflow: TextOverflow.ellipsis),
                              ),
                              Icon(Icons.edit, color: Colors.grey, size: 20.w),
                            ],
                          ),
                        ),
                      )
                    else
                      TextFormField(
                        controller: _nameController,
                        focusNode: _nameFocusNode,
                        autofocus: true,
                        style: TextStyle(fontSize: 14.sp, color: Colors.black),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12.w, vertical: 16.h),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r)),
                          suffixIcon: IconButton(
                            icon: Icon(Icons.check_circle,
                                color: Colors.green, size: 24.w),
                            onPressed: () {
                              setState(() => _isTypingName = false);
                              SystemChannels.textInput
                                  .invokeMethod('TextInput.hide');
                            },
                          ),
                        ),
                        onFieldSubmitted: (_) {
                          setState(() => _isTypingName = false);
                          SystemChannels.textInput
                              .invokeMethod('TextInput.hide');
                        },
                      ),
                    SizedBox(height: 20.h),
                    Text("Tag Number:",
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.sp,
                            color: Colors.black)),
                    SizedBox(height: 5.h),
                    TextFormField(
                      controller: _rfidController,
                      readOnly: true,
                      style: TextStyle(fontSize: 14.sp, color: Colors.black54),
                      decoration: InputDecoration(
                        contentPadding: EdgeInsets.symmetric(
                            horizontal: 12.w, vertical: 16.h),
                        filled: true,
                        fillColor: Colors.grey.shade200,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10.r),
                            borderSide:
                                BorderSide(color: Colors.grey.shade300)),
                      ),
                    ),
                    if (_scanErrorMsg.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: 8.h, left: 4.w),
                        child: Text(_scanErrorMsg,
                            style: TextStyle(
                                color: Colors.red,
                                fontSize: 13.sp,
                                fontWeight: FontWeight.bold)),
                      ),
                    SizedBox(height: 20.h),
                    Text("สถานะครุภัณฑ์:",
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.sp,
                            color: Colors.black)),
                    SizedBox(height: 5.h),
                    DropdownButtonFormField<String>(
                      value: _getValidValue(_selectedStatusId, _statusList),
                      isExpanded: true,
                      style: TextStyle(fontSize: 14.sp, color: Colors.black),
                      decoration: InputDecoration(
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12.w, vertical: 14.h),
                          filled: _isStatusLocked,
                          fillColor: _isStatusLocked
                              ? Colors.grey.shade200
                              : Colors.white,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r),
                              borderSide: _isStatusLocked
                                  ? BorderSide(color: Colors.grey.shade300)
                                  : const BorderSide())),
                      items: _statusList
                          .map((e) => DropdownMenuItem<String>(
                              value: e['id'].toString(),
                              child: Text(e['name'],
                                  overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: _isStatusLocked
                          ? null
                          : (v) {
                              setState(() => _selectedStatusId = v);
                            },
                      hint:
                          Text("เลือกสถานะ", style: TextStyle(fontSize: 14.sp)),
                    ),
                    SizedBox(height: 20.h),
                    Text("ผู้ถือครอง:",
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.sp,
                            color: Colors.black)),
                    SizedBox(height: 5.h),
                    DropdownButtonFormField<String>(
                      value: _getValidValue(_selectedUserId, _userList),
                      isExpanded: true,
                      style: TextStyle(fontSize: 14.sp, color: Colors.black),
                      decoration: InputDecoration(
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12.w, vertical: 14.h),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r))),
                      items: _userList
                          .map((e) => DropdownMenuItem<String>(
                              value: e['id'].toString(),
                              child: Text(e['name'],
                                  overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) {
                        setState(() => _selectedUserId = v);
                      },
                      hint: Text("เลือกผู้ถือครอง",
                          style: TextStyle(fontSize: 14.sp)),
                    ),
                    SizedBox(height: 20.h),
                    Text("สถานที่:",
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.sp,
                            color: Colors.black)),
                    SizedBox(height: 5.h),
                    DropdownButtonFormField<String>(
                      value: _getValidValue(_selectedBuildingId, _buildingList),
                      isExpanded: true,
                      style: TextStyle(fontSize: 14.sp, color: Colors.black),
                      decoration: InputDecoration(
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12.w, vertical: 14.h),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r))),
                      items: _buildingList
                          .map((e) => DropdownMenuItem<String>(
                              value: e.id.toString(),
                              child: Text(e.name,
                                  overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) {
                        setState(() {
                          _selectedBuildingId = v;
                          _selectedRoomId = null;
                          _roomList = [];
                        });
                        if (v != null) _fetchRooms(v);
                      },
                      hint:
                          Text("เลือกอาคาร", style: TextStyle(fontSize: 14.sp)),
                    ),
                    SizedBox(height: 10.h),
                    DropdownButtonFormField<String>(
                      value: _getValidValue(_selectedRoomId, _roomList),
                      isExpanded: true,
                      style: TextStyle(fontSize: 14.sp, color: Colors.black),
                      decoration: InputDecoration(
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12.w, vertical: 14.h),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r))),
                      items: _roomList
                          .map((e) => DropdownMenuItem<String>(
                              value: e.id.toString(),
                              child: Text(e.name,
                                  overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) {
                        setState(() => _selectedRoomId = v);
                      },
                      hint:
                          Text("เลือกห้อง", style: TextStyle(fontSize: 14.sp)),
                    ),
                    SizedBox(height: 40.h),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _scanErrorMsg.isEmpty ? _saveData : null,
                            style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF007AFF),
                                disabledBackgroundColor: Colors.grey.shade300,
                                disabledForegroundColor: Colors.grey.shade600,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(vertical: 15.h),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10.r))),
                            child: Text("บันทึก",
                                style: TextStyle(
                                    fontSize: 16.sp,
                                    fontWeight: FontWeight.bold)),
                          ),
                        ),
                        SizedBox(width: 15.w),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                                padding: EdgeInsets.symmetric(vertical: 15.h),
                                side: const BorderSide(color: Colors.red),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10.r))),
                            child: Text("ยกเลิก",
                                style: TextStyle(
                                    fontSize: 16.sp,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.red)),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 50.h),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CameraScannerScreen extends StatefulWidget {
  const CameraScannerScreen({super.key});

  @override
  State<CameraScannerScreen> createState() => _CameraScannerScreenState();
}

class _CameraScannerScreenState extends State<CameraScannerScreen> {
  bool _isScanned = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title:
            Text("สแกนบาร์โค้ด / QR Code", style: TextStyle(fontSize: 18.sp)),
        backgroundColor: const Color(0xFF007AFF),
        foregroundColor: Colors.white,
      ),
      body: MobileScanner(
        onDetect: (BarcodeCapture capture) {
          if (_isScanned) return;

          final List<Barcode> barcodes = capture.barcodes;
          for (final barcode in barcodes) {
            if (barcode.rawValue != null) {
              setState(() => _isScanned = true);
              Navigator.pop(context, barcode.rawValue);
              break;
            }
          }
        },
      ),
    );
  }
}
