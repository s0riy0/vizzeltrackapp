import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'api_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';
import 'register_page.dart'; // สำหรับเรียกใช้ CameraScannerScreen และ CustomCameraScreen

class CheckJob {
  final String id;
  final String name;
  final String date;
  final int totalAssets;
  final int countedAssets;
  final bool isComplete;

  CheckJob({
    required this.id,
    required this.name,
    required this.date,
    required this.totalAssets,
    required this.countedAssets,
    required this.isComplete,
  });

  factory CheckJob.fromJson(Map<String, dynamic> json) {
    return CheckJob(
      id: json['id']?.toString() ?? '',
      name: json['name'] ?? 'Job #${json['id']}',
      date: json['created_at'] ?? '-',
      totalAssets: json['assetCount'] ?? 0,
      countedAssets: json['countedCount'] ?? 0,
      isComplete: json['isComplete'] == true,
    );
  }
}

class CheckAsset {
  final String assetId;
  final String name;
  final String rfid;
  final String location;
  final String assetNumber;
  final String holder;

  bool isCount;
  bool isFoundOnJob;

  String? checkId;
  String? note;
  String? imageUrl;

  CheckAsset({
    required this.assetId,
    required this.name,
    required this.rfid,
    required this.location,
    required this.assetNumber,
    this.holder = "-",
    this.isCount = false,
    this.isFoundOnJob = true,
    this.checkId,
    this.note,
    this.imageUrl,
  });

  factory CheckAsset.fromJson(Map<String, dynamic> json) {
    String? img;
    if (json['images'] != null && (json['images'] as List).isNotEmpty) {
      var first = (json['images'] as List)[0];
      if (first is Map)
        img = first['image'];
      else if (first is String) img = first;
    }
    img ??= json['image'] ?? json['asset_image'] ?? json['check_image'];

    String parsedHolder = "-";
    if (json['users'] != null &&
        json['users'] is List &&
        (json['users'] as List).isNotEmpty) {
      var u = json['users'][0];
      String fName = u['name']?.toString() ?? "";
      String sName = u['surname']?.toString() ?? "";
      String fullName = "$fName $sName".trim();
      parsedHolder = fullName.isNotEmpty
          ? fullName
          : (u['username']?.toString() ?? json['username']?.toString() ?? "-");
    } else if (json['user'] != null && json['user'] is Map) {
      var u = json['user'];
      String fName = u['name']?.toString() ?? "";
      String sName = u['surname']?.toString() ?? "";
      String fullName = "$fName $sName".trim();
      parsedHolder = fullName.isNotEmpty
          ? fullName
          : (u['username']?.toString() ?? json['username']?.toString() ?? "-");
    } else {
      parsedHolder =
          json['username'] ?? json['user_name'] ?? json['userName'] ?? '-';
    }

    return CheckAsset(
      assetId: json['asset_id']?.toString() ?? json['id']?.toString() ?? '',
      name: json['asset_name'] ??
          json['assetName'] ??
          json['name'] ??
          'Unknown Asset',
      rfid: json['rfid_code'] ?? json['rfidNum'] ?? '',
      location: json['location'] ?? json['room_name'] ?? '-',
      assetNumber: json['asset_number'] ?? '-',
      holder: parsedHolder,
      isCount: json['isCount'] == true ||
          json['isCount'] == 1 ||
          json['is_count'] == true ||
          json['status'] == 'counted',
      isFoundOnJob: json['is_found_on_job'] != false,
      checkId: json['check_id']?.toString(),
      note: json['note'],
      imageUrl: img,
    );
  }
}

class Building {
  final String id;
  final String name;
  Building({required this.id, required this.name});

  factory Building.fromJson(Map<String, dynamic> json) {
    return Building(
        id: json['id'].toString(),
        name: json['buildingName'] ?? json['name'] ?? '-');
  }
}

class Room {
  final String id;
  final String name;
  Room({required this.id, required this.name});

  factory Room.fromJson(Map<String, dynamic> json) {
    return Room(
        id: json['id'].toString(),
        name: json['roomName'] ?? json['name'] ?? '-');
  }
}

class CheckingJobListScreen extends StatefulWidget {
  const CheckingJobListScreen({super.key});
  @override
  State<CheckingJobListScreen> createState() => _CheckingJobListScreenState();
}

class _CheckingJobListScreenState extends State<CheckingJobListScreen> {
  List<CheckJob> _jobs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadJobs();
  }

  Future<void> _loadJobs() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    // ✅ ส่ง orgId ไปให้ API
    String orgId = UserToken.getOrgId();
    var jobs = await ApiService.getAllJobs(orgId);

    jobs.sort((a, b) {
      if (a.isComplete == b.isComplete) return b.id.compareTo(a.id);
      return a.isComplete ? 1 : -1;
    });

    if (mounted) {
      setState(() {
        _jobs = jobs;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("รายการงานตรวจนับ")),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _jobs.isEmpty
              ? Center(
                  child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text("ไม่พบงานตรวจนับ"),
                    TextButton.icon(
                      onPressed: _loadJobs,
                      icon: const Icon(Icons.refresh),
                      label: const Text("ลองใหม่"),
                    )
                  ],
                ))
              : RefreshIndicator(
                  onRefresh: _loadJobs,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _jobs.length,
                    separatorBuilder: (c, i) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final job = _jobs[index];
                      return Card(
                        child: ListTile(
                          leading: Icon(
                              job.isComplete
                                  ? Icons.check_circle
                                  : Icons.assignment,
                              color: job.isComplete
                                  ? Colors.green
                                  : Colors.indigo),
                          title: Text(job.name,
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: job.isComplete
                                      ? Colors.grey
                                      : Colors.black)),
                          subtitle: Text("Date: ${job.date}"),
                          trailing:
                              const Icon(Icons.arrow_forward_ios, size: 16),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (c) => CheckingScanScreen(job: job)),
                            ).then((_) => _loadJobs());
                          },
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

class CheckingScanScreen extends StatefulWidget {
  final CheckJob job;
  const CheckingScanScreen({super.key, required this.job});

  @override
  State<CheckingScanScreen> createState() => _CheckingScanScreenState();
}

class _CheckingScanScreenState extends State<CheckingScanScreen>
    with WidgetsBindingObserver {
  List<CheckAsset> _allAssets = [];
  List<CheckAsset> _todoList = [];
  List<CheckAsset> _doneList = [];
  List<CheckAsset> _unexpectedList = [];

  bool _isLoading = true;
  bool _isSoftScanning = false;
  bool _isCameraOpen = false;

  int _currentUHFPower = 30;
  int _selectedCheckingTab = 0;
  bool _isDialogOpen = false;

  final Set<String> _alreadyScannedThisSession = {};

  final FocusNode _hiddenFocusNode = FocusNode();
  final TextEditingController _hiddenController = TextEditingController();

  static const platform = MethodChannel('com.example.assetcouting/uhf');
  static const eventChannel =
      EventChannel('com.example.assetcouting/uhf_event');
  StreamSubscription? _uhfSubscription;

  int? _rfidKeyId;
  int? _barcodeKeyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSavedKeys();
    HardwareKeyboard.instance.addHandler(_onKey);
    _initUHF();
    _loadAssets();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusScope.of(context).requestFocus(_hiddenFocusNode);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadSavedKeys();
      _initUHF();
    } else if (state == AppLifecycleState.paused) {
      try {
        platform.invokeMethod('stopScan');
        _alreadyScannedThisSession.clear();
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
    _uhfSubscription?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    _hiddenFocusNode.dispose();
    _hiddenController.dispose();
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
      await platform.invokeMethod('setPower', {'power': _currentUHFPower});
    } catch (e) {
      debugPrint('Error: $e');
    }
  }

  void _showPowerSettingDialog() {
    int tempPower = _currentUHFPower;
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text("ตั้งค่าระยะสแกน (UHF Power)"),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("$tempPower dBm",
                      style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue)),
                  const SizedBox(height: 10),
                  const Text("5 (เบาสุด) - 30 (แรงสุด)",
                      style: TextStyle(color: Colors.grey, fontSize: 12)),
                  Slider(
                    value: tempPower.toDouble(),
                    min: 5,
                    max: 30,
                    divisions: 25,
                    label: tempPower.toString(),
                    onChanged: (value) {
                      setDialogState(() => tempPower = value.toInt());
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("ยกเลิก",
                      style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(context);
                    try {
                      await platform
                          .invokeMethod('setPower', {'power': tempPower});
                      setState(() => _currentUHFPower = tempPower);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content:
                                Text("ปรับกำลังส่งเป็น $tempPower dBm แล้ว"),
                            duration: const Duration(seconds: 1)),
                      );
                    } catch (e) {
                      debugPrint("Error setting power: $e");
                    }
                  },
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white),
                  child: const Text("บันทึก"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _onUHFEvent(Object? event) {
    if (widget.job.isComplete) return;
    if (_isCameraOpen) return;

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
              _processRawScan(epcHex);
            }
          }
        } catch (e) {
          break;
        }
      }
    }
  }

  void _processRawScan(String rfidHex) {
    String rfidAscii = "";
    try {
      List<int> bytes = [];
      for (int i = 0; i < rfidHex.length; i += 2) {
        bytes.add(int.parse(rfidHex.substring(i, i + 2), radix: 16));
      }
      rfidAscii = utf8.decode(bytes, allowMalformed: true).trim();
    } catch (e) {
      debugPrint('Error: $e');
    }
    bool isReadable = RegExp(r'^[a-zA-Z0-9]+$').hasMatch(rfidAscii);
    String finalRfid =
        (rfidAscii.isNotEmpty && isReadable) ? rfidAscii : rfidHex;

    _processCheckingScan(finalRfid);
  }

  Future<void> _loadAssets() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    var assets = await ApiService.getJobAssets(widget.job.id);
    if (mounted) {
      _allAssets = assets;
      _categorizeAssets();
      setState(() => _isLoading = false);
    }
  }

  void _categorizeAssets() {
    bool isRealRfid(CheckAsset a) {
      String cleanRfid = a.rfid.trim().toUpperCase();
      return cleanRfid.isNotEmpty &&
          cleanRfid != "-" &&
          !cleanRfid.startsWith("RFID-");
    }

    _todoList = _allAssets.where((a) => !a.isCount && isRealRfid(a)).toList();
    _doneList = _allAssets.where((a) => a.isCount && isRealRfid(a)).toList();
  }

  void _processBarcode(String barcode) {
    if (_isDialogOpen) return;
    String cleanCode = barcode.trim();

    final assetIndex = _allAssets.indexWhere((a) =>
        a.assetNumber.trim().toUpperCase() == cleanCode.toUpperCase() ||
        a.rfid.trim().toUpperCase() == cleanCode.toUpperCase());

    if (assetIndex != -1) {
      final asset = _allAssets[assetIndex];
      _processCheckingScan(asset.rfid);
    } else {
      _processCheckingScan(cleanCode);
    }
  }

  void _processCheckingScan(String rfid) {
    if (_isDialogOpen) return;
    String cleanRfid = rfid.trim().toUpperCase();

    if (_alreadyScannedThisSession.contains(cleanRfid)) return;
    _alreadyScannedThisSession.add(cleanRfid);

    final assetIndex =
        _allAssets.indexWhere((a) => a.rfid.trim().toUpperCase() == cleanRfid);

    if (assetIndex != -1) {
      try {
        platform.invokeMethod('beep');
      } catch (e) {
        debugPrint('Error: $e');
      }

      if (!_allAssets[assetIndex].isCount) {
        setState(() {
          _allAssets[assetIndex].isCount = true;
          _categorizeAssets();
        });

        // ✅ เรียก ApiService.scanAssetOnJob
        ApiService.scanAssetOnJob(cleanRfid, widget.job.id).then((result) {
          if (result != null && mounted) {
            var dataObj = _extractData(result);
            setState(() {
              _allAssets[assetIndex].checkId =
                  dataObj['check_id']?.toString() ?? dataObj['id']?.toString();
            });
          }
        });
      }
    } else {
      try {
        platform.invokeMethod('beep_fail');
      } catch (e) {
        debugPrint('Error: $e');
      }

      bool alreadyInUnexpected =
          _unexpectedList.any((a) => a.rfid == cleanRfid);
      if (!alreadyInUnexpected) {
        setState(() {
          _unexpectedList.add(CheckAsset(
            assetId: 'unknown_$cleanRfid',
            name: 'ไม่พบในระบบ / ผิดสถานที่',
            rfid: cleanRfid,
            location: 'ไม่ทราบแหล่งที่มา',
            assetNumber: '-',
            isCount: false,
            isFoundOnJob: false,
          ));
        });

        // ✅ เรียก ApiService.scanAssetOnJob
        ApiService.scanAssetOnJob(cleanRfid, widget.job.id);
      }
    }
  }

  Map<String, dynamic> _extractData(Map<String, dynamic> result) {
    if (result.containsKey('data') && result['data'] is Map)
      return result['data'];
    return result;
  }

  void _openAssetDialog(CheckAsset asset, String checkId) {
    if (_isDialogOpen) return;
    _isDialogOpen = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => AssetCheckDialog(asset: asset, checkId: checkId),
    ).then((_) {
      _isDialogOpen = false;
      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted) FocusScope.of(context).requestFocus(_hiddenFocusNode);
      });
    });
  }

  void _confirmStopJob() {
    if (_isDialogOpen) return;
    _isDialogOpen = true;

    showDialog(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text("เสร็จสิ้นการตรวจนับ?"),
              content: Text(
                  "เหลือรายการที่ต้องตรวจ: ${_todoList.length} รายการ\nต้องการจบงานหรือไม่?"),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text("ยกเลิก")),
                ElevatedButton(
                    style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF007AFF),
                        foregroundColor: Colors.white),
                    onPressed: () async {
                      Navigator.pop(c);
                      // ✅ เรียก ApiService.stopCheckJob
                      bool success =
                          await ApiService.stopCheckJob(widget.job.id);
                      if (success && mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text("จบงานเรียบร้อย"),
                                backgroundColor: Colors.green));
                      } else if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text("ไม่สามารถจบงานได้ กรุณาลองใหม่"),
                                backgroundColor: Colors.red));
                      }
                    },
                    child: const Text("ยืนยันจบงาน"))
              ],
            )).then((_) {
      _isDialogOpen = false;
      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted) FocusScope.of(context).requestFocus(_hiddenFocusNode);
      });
    });
  }

  bool _onKey(KeyEvent event) {
    if (!_isDialogOpen && ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }

    bool isRfidTrigger =
        (_rfidKeyId != null && event.logicalKey.keyId == _rfidKeyId) ||
            event.logicalKey.keyLabel == "Scan" ||
            event.logicalKey.keyId == 49 ||
            event.logicalKey.keyId == 135;

    bool isBarcodeTrigger =
        (_barcodeKeyId != null && event.logicalKey.keyId == _barcodeKeyId);

    if (isRfidTrigger) {
      if (event is KeyDownEvent) {
        if (widget.job.isComplete) return true;
        try {
          _uhfSubscription?.cancel();
          _uhfSubscription = eventChannel
              .receiveBroadcastStream()
              .listen(_onUHFEvent, onError: (error) {
            debugPrint("🔴 UHF Stream Error: $error");
          });
          platform.invokeMethod('startScan');
        } catch (e) {
          debugPrint('Error: $e');
        }
      } else if (event is KeyUpEvent) {
        try {
          platform.invokeMethod('stopScan');
          _alreadyScannedThisSession.clear();
        } catch (e) {
          debugPrint('Error: $e');
        }
      }
      return true;
    }

    if (isBarcodeTrigger) {
      if (event is KeyDownEvent && !widget.job.isComplete) {
        if (!_isDialogOpen) {
          FocusScope.of(context).requestFocus(_hiddenFocusNode);
        }
      }
      return false;
    }

    return false;
  }

  Widget _buildTabButton(String title, int index) {
    bool isSelected = _selectedCheckingTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedCheckingTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
              color: isSelected
                  ? (index == 0 ? const Color(0xFF004D79) : Colors.red)
                  : Colors.white,
              border: Border(
                  bottom: BorderSide(
                      color: isSelected
                          ? (index == 0 ? const Color(0xFF004D79) : Colors.red)
                          : Colors.grey.shade300,
                      width: 3))),
          child: Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: isSelected ? Colors.white : Colors.grey,
                  fontWeight: FontWeight.bold,
                  fontSize: 14)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).requestFocus(_hiddenFocusNode),
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.job.name),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings_input_antenna),
              tooltip: "ตั้งค่าความแรงคลื่น",
              onPressed: _showPowerSettingDialog,
            )
          ],
        ),
        body: Stack(
          children: [
            _isLoading
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 5,
                            child: GestureDetector(
                              onTapDown: (_) {
                                if (widget.job.isComplete) return;
                                setState(() => _isSoftScanning = true);
                                try {
                                  _uhfSubscription?.cancel();
                                  _uhfSubscription = eventChannel
                                      .receiveBroadcastStream()
                                      .listen(_onUHFEvent, onError: (error) {
                                    debugPrint("🔴 UHF Stream Error: $error");
                                  });
                                  platform.invokeMethod('startScan');
                                } catch (e) {
                                  debugPrint('Error: $e');
                                }
                              },
                              onTapUp: (_) {
                                setState(() => _isSoftScanning = false);
                                try {
                                  platform.invokeMethod('stopScan');
                                  _alreadyScannedThisSession.clear();
                                } catch (e) {
                                  debugPrint('Error: $e');
                                }
                              },
                              onTapCancel: () {
                                setState(() => _isSoftScanning = false);
                                try {
                                  platform.invokeMethod('stopScan');
                                  _alreadyScannedThisSession.clear();
                                } catch (e) {
                                  debugPrint('Error: $e');
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 20, horizontal: 10),
                                decoration: BoxDecoration(
                                    color: _isSoftScanning
                                        ? Colors.blue.shade900
                                        : const Color(0xFF004D79),
                                    border: Border(
                                        bottom: BorderSide(
                                            color: Colors.grey.shade300)),
                                    boxShadow: const [
                                      BoxShadow(
                                          color: Colors.black26,
                                          blurRadius: 4,
                                          offset: Offset(0, 2))
                                    ]),
                                child: Column(
                                  children: [
                                    Icon(
                                        _isSoftScanning
                                            ? Icons.wifi_tethering
                                            : Icons.touch_app,
                                        size: 40,
                                        color: Colors.white),
                                    const SizedBox(height: 8),
                                    Text(
                                        _isSoftScanning
                                            ? "กำลังสแกน..."
                                            : "กดค้างเพื่อใช้เครื่อง",
                                        style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white)),
                                    const SizedBox(height: 4),
                                    Text(
                                        widget.job.isComplete
                                            ? "(งานเสร็จสิ้นแล้ว)"
                                            : "(หรือกดไกที่ด้ามจับ)",
                                        style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: GestureDetector(
                              onTap: () async {
                                if (widget.job.isComplete) return;

                                _isCameraOpen = true;
                                final scannedCode = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) =>
                                          const CameraScannerScreen()),
                                );
                                _isCameraOpen = false;

                                if (scannedCode != null &&
                                    scannedCode is String) {
                                  _processBarcode(scannedCode);
                                }

                                Future.delayed(
                                    const Duration(milliseconds: 100), () {
                                  if (mounted && !_isDialogOpen) {
                                    FocusScope.of(context)
                                        .requestFocus(_hiddenFocusNode);
                                  }
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 20, horizontal: 10),
                                decoration: BoxDecoration(
                                    color: Colors.blue.shade600,
                                    border: Border(
                                        left: BorderSide(
                                            color: Colors.blue.shade900,
                                            width: 2),
                                        bottom: BorderSide(
                                            color: Colors.grey.shade300)),
                                    boxShadow: const [
                                      BoxShadow(
                                          color: Colors.black26,
                                          blurRadius: 4,
                                          offset: Offset(0, 2))
                                    ]),
                                child: const Column(
                                  children: [
                                    Icon(Icons.qr_code_scanner,
                                        size: 40, color: Colors.white),
                                    SizedBox(height: 8),
                                    Text("เปิดกล้อง",
                                        style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white)),
                                    SizedBox(height: 4),
                                    Text("(ใช้มือถือสแกน)",
                                        style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          _buildTabButton(
                              "รายการตรวจนับ\n(${_doneList.length}/${_allAssets.length})",
                              0),
                          _buildTabButton(
                              "พบที่อื่น\n(${_unexpectedList.length})", 1),
                        ],
                      ),
                      Expanded(
                        child: _selectedCheckingTab == 0
                            ? ListView(
                                padding: const EdgeInsets.all(16),
                                children: [
                                  const Padding(
                                      padding: EdgeInsets.only(bottom: 8.0),
                                      child: Text("รายการที่ต้องตรวจนับ",
                                          style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16))),
                                  _buildSectionList(_todoList,
                                      color: Colors.orange.shade100,
                                      iconColor: Colors.orange,
                                      isDone: false),
                                  const SizedBox(height: 24),
                                  const Padding(
                                      padding: EdgeInsets.only(bottom: 8.0),
                                      child: Text("รายการที่ตรวจนับแล้ว",
                                          style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16))),
                                  _buildSectionList(_doneList,
                                      color: Colors.green.shade100,
                                      iconColor: Colors.green,
                                      isDone: true),
                                ],
                              )
                            : ListView(
                                padding: const EdgeInsets.all(16),
                                children: [
                                  const Padding(
                                      padding: EdgeInsets.only(bottom: 8.0),
                                      child: Text(
                                          "รายการที่พบที่อื่น (นอกรายการ)",
                                          style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16,
                                              color: Colors.red))),
                                  _buildSectionList(_unexpectedList,
                                      color: Colors.red.shade50,
                                      iconColor: Colors.red,
                                      isDone: false,
                                      isUnexpected: true),
                                ],
                              ),
                      ),
                      if (!widget.job.isComplete)
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.only(
                            left: 16,
                            right: 16,
                            top: 16,
                            bottom: 16 + MediaQuery.of(context).padding.bottom,
                          ),
                          decoration: const BoxDecoration(
                              color: Colors.white,
                              boxShadow: [
                                BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 4,
                                    offset: Offset(0, -2))
                              ]),
                          child: ElevatedButton(
                            onPressed: _confirmStopJob,
                            style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF004D79),
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8))),
                            child: const Text("เสร็จสิ้นการตรวจนับ",
                                style: TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.bold)),
                          ),
                        )
                    ],
                  ),
            Offstage(
              child: TextField(
                focusNode: _hiddenFocusNode,
                controller: _hiddenController,
                autofocus: true,
                keyboardType: TextInputType.none,
                onSubmitted: (value) {
                  if (_isCameraOpen) {
                    _hiddenController.clear();
                    return;
                  }

                  if (value.isNotEmpty) {
                    _processBarcode(value.trim());
                    _hiddenController.clear();
                  }
                  Future.delayed(const Duration(milliseconds: 100), () {
                    if (mounted && !_isDialogOpen)
                      FocusScope.of(context).requestFocus(_hiddenFocusNode);
                  });
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionList(List<CheckAsset> assets,
      {required Color color,
      required Color iconColor,
      required bool isDone,
      bool isUnexpected = false}) {
    if (assets.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.grey[100], borderRadius: BorderRadius.circular(8)),
        child: const Center(
            child: Text("ไม่มีรายการ", style: TextStyle(color: Colors.grey))),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: assets.length,
      separatorBuilder: (c, i) => const SizedBox(height: 8),
      itemBuilder: (c, i) {
        final item = assets[i];
        return GestureDetector(
          onTap: isDone && !isUnexpected
              ? () {
                  if (item.checkId != null)
                    _openAssetDialog(item, item.checkId!);
                }
              : null,
          child: Container(
            decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: iconColor.withOpacity(0.3))),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: Icon(
                isUnexpected
                    ? Icons.warning_amber_rounded
                    : (isDone
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked),
                color: iconColor,
                size: 30,
              ),
              title: Text(item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle:
                  Text("ID: ${item.assetNumber}\nTag Number: ${item.rfid}"),
              trailing: isDone && !isUnexpected
                  ? const Icon(Icons.arrow_forward_ios,
                      size: 16, color: Colors.grey)
                  : null,
            ),
          ),
        );
      },
    );
  }
}

class AssetCheckDialog extends StatefulWidget {
  final CheckAsset asset;
  final String checkId;
  const AssetCheckDialog(
      {super.key, required this.asset, required this.checkId});

  @override
  State<AssetCheckDialog> createState() => _AssetCheckDialogState();
}

class _AssetCheckDialogState extends State<AssetCheckDialog> {
  final FocusNode _dialogHiddenFocusNode = FocusNode();
  final TextEditingController _dialogHiddenController = TextEditingController();

  List<Building> _buildings = [];
  List<Room> _rooms = [];
  String? _selectedBuildingId;
  String? _selectedRoomId;

  List<Map<String, dynamic>> _statusList = [];
  String? _selectedStatusId;
  bool _isStatusLocked = false;
  String? _originalStatusName;

  File? _imageFile;
  String? _displayImageUrl;
  bool _isSaving = false;
  bool _isCameraOpen = false;

  final Color _themeColor = const Color(0xFF004D79);
  int? _barcodeKeyId;

  @override
  void initState() {
    super.initState();
    _loadSavedKeys();
    HardwareKeyboard.instance.addHandler(_onKey);
    _displayImageUrl = widget.asset.imageUrl;
    _loadMasterData();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusScope.of(context).requestFocus(_dialogHiddenFocusNode);
    });
  }

  Future<void> _loadSavedKeys() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _barcodeKeyId = prefs.getInt('barcode_trigger_key');
      });
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _dialogHiddenFocusNode.dispose();
    _dialogHiddenController.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    bool isBarcodeTrigger =
        (_barcodeKeyId != null && event.logicalKey.keyId == _barcodeKeyId);

    if (isBarcodeTrigger && event is KeyDownEvent) {
      FocusScope.of(context).requestFocus(_dialogHiddenFocusNode);
      return false;
    }
    return false;
  }

  void _handleLocationScan(String barcode) {
    String cleanCode = barcode.trim().toUpperCase();
    bool isFound = false;

    if (_rooms.isNotEmpty) {
      final roomMatch = _rooms
          .where((r) =>
              r.id.toUpperCase() == cleanCode ||
              r.name.toUpperCase() == cleanCode)
          .toList();
      if (roomMatch.isNotEmpty) {
        setState(() => _selectedRoomId = roomMatch.first.id);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("เลือกห้อง: ${roomMatch.first.name} แล้ว"),
            backgroundColor: Colors.green));
        isFound = true;
      }
    }

    if (!isFound && _buildings.isNotEmpty) {
      final buildingMatch = _buildings
          .where((b) =>
              b.id.toUpperCase() == cleanCode ||
              b.name.toUpperCase() == cleanCode)
          .toList();
      if (buildingMatch.isNotEmpty) {
        setState(() {
          _selectedBuildingId = buildingMatch.first.id;
          _selectedRoomId = null;
        });
        _loadRooms(buildingMatch.first.id);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("เลือกตึก: ${buildingMatch.first.name} แล้ว"),
            backgroundColor: Colors.green));
        isFound = true;
      }
    }

    if (!isFound) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("ไม่พบสถานที่นี้ (สแกนตึกก่อน แล้วค่อยสแกนห้อง)"),
        backgroundColor: Colors.red,
        duration: Duration(milliseconds: 1500),
      ));
    }
  }

  Future<void> _loadMasterData() async {
    if (!mounted) return;
    String orgId = UserToken.getOrgId(); // ✅ เพิ่ม orgId

    var buildings = await ApiService.getBuildings(orgId);
    var masterData = await ApiService.getAssetDetail(widget.asset.assetId);
    var statuses = await ApiService.getAllStatuses(orgId); // ✅ เพิ่ม orgId

    if (mounted) {
      setState(() {
        _buildings = buildings;

        if (masterData != null) {
          _isStatusLocked = masterData['statusIsLocked'] ?? false;
          var statusId =
              masterData['assetStatusID'] ?? masterData['assetStatusId'];
          if (statusId != null) {
            _selectedStatusId = statusId.toString();
          }
          _originalStatusName = masterData['assetStatusName'];

          _statusList = statuses
              .where((e) =>
                  !e['isLocked'] || e['id'].toString() == _selectedStatusId)
              .toList();

          var bId = masterData['buildingID']?.toString() ??
              masterData['buildingId']?.toString();
          var rId = masterData['roomID']?.toString() ??
              masterData['roomId']?.toString();

          if (bId != null && _buildings.any((b) => b.id == bId)) {
            _selectedBuildingId = bId;
            _loadRooms(bId).then((_) {
              if (mounted && rId != null) {
                setState(() {
                  if (_rooms.any((r) => r.id == rId)) {
                    _selectedRoomId = rId;
                  } else {
                    _selectedRoomId = null;
                  }
                });
              }
            });
          } else {
            _selectedBuildingId = null;
            _selectedRoomId = null;
          }

          // เรื่องรูปภาพ
          String? masterImg;
          if (masterData['images'] != null &&
              (masterData['images'] as List).isNotEmpty) {
            var first = (masterData['images'] as List)[0];
            if (first is Map) masterImg = first['image'];
          }
          masterImg ??= masterData['image'] ?? masterData['asset_image'];

          if ((_displayImageUrl == null || _displayImageUrl!.isEmpty) &&
              masterImg != null) {
            _displayImageUrl = masterImg;
          }
        }
      });
    }
  }

  Future<void> _loadRooms(String buildingId) async {
    if (!mounted) return;
    var list = await ApiService.getRooms(buildingId);
    if (mounted) {
      setState(() {
        _rooms = list;
        _selectedRoomId = null;
      });
    }
  }

  Future<void> _takePicture() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) return;

    _isCameraOpen = true;

    final XFile? photo = await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => CustomCameraScreen(camera: cameras.first)));

    _isCameraOpen = false;

    if (photo != null) {
      setState(() => _imageFile = File(photo.path));
    }

    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) FocusScope.of(context).requestFocus(_dialogHiddenFocusNode);
    });
  }

  Future<void> _saveAll() async {
    setState(() => _isSaving = true);

    // 1. อัปเดตห้องครุภัณฑ์
    if (_selectedRoomId != null) {
      await ApiService.moveAssetRoom(
          widget.asset.assetId, _selectedRoomId!); // ✅ แก้ชื่อฟังก์ชัน
    }

    if (_selectedStatusId != null && !_isStatusLocked) {
      await ApiService.updateAssetMaster(widget.asset.assetId,
          assetStatusId: _selectedStatusId!); // ✅ ใช้ updateAssetMaster
      try {
        String statusName =
            _statusList.firstWhere((e) => e['id'] == _selectedStatusId)['name'];
        await ApiService.addCheckNote(widget.checkId,
            "อัปเดตสถานะเป็น: $statusName"); // ✅ แก้ชื่อฟังก์ชัน
      } catch (_) {}
    }

    if (_imageFile != null) {
      await ApiService.uploadCheckImage(widget.checkId, _imageFile!);
    }

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("บันทึกข้อมูลเรียบร้อย"),
          backgroundColor: Colors.green));
    }
  }

  String? _getValidStatusId(String? val) {
    if (val == null) return null;
    return _statusList.any((e) => e['id'] == val) ? val : null;
  }

  @override
  Widget build(BuildContext context) {
    String? finalImgUrl = _displayImageUrl;

    if (finalImgUrl != null) {
      finalImgUrl = finalImgUrl.replaceAll('\\', '/');
      finalImgUrl = finalImgUrl.replaceAll('backend/', '');

      if (!finalImgUrl.startsWith('http')) {
        try {
          String origin = Uri.parse(ApiService.baseUrl).origin;
          if (!finalImgUrl.startsWith('/')) finalImgUrl = '/$finalImgUrl';
          finalImgUrl = "$origin$finalImgUrl";
        } catch (e) {
          debugPrint('Error: $e');
        }
      }
    }

    return GestureDetector(
      onTap: () => FocusScope.of(context).requestFocus(_dialogHiddenFocusNode),
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _themeColor, width: 2)),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: _themeColor,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(14)),
                      ),
                      alignment: Alignment.center,
                      child: Column(
                        children: [
                          const Text("RFID",
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16)),
                          Text(widget.asset.rfid,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 14)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: _themeColor,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text("รายละเอียดครุภัณฑ์",
                                    style: TextStyle(
                                        color: Colors.white70, fontSize: 12)),
                                const SizedBox(height: 4),
                                Text(widget.asset.name,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16)),
                                const SizedBox(height: 8),
                                Text("รหัส: ${widget.asset.assetNumber}",
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 13)),
                                Text("สถานที่: ${widget.asset.location}",
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 13)),
                                Text("ผู้ถือครอง: ${widget.asset.holder}",
                                    style: const TextStyle(
                                        color: Colors.yellowAccent,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text("เปลี่ยนสถานที่ (สแกนบาร์โค้ดได้)",
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14)),
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                icon: Icon(Icons.qr_code_scanner,
                                    color: _themeColor),
                                onPressed: () async {
                                  _isCameraOpen = true;
                                  final scannedCode = await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (context) =>
                                            const CameraScannerScreen()),
                                  );
                                  _isCameraOpen = false;

                                  if (scannedCode != null &&
                                      scannedCode is String) {
                                    _handleLocationScan(scannedCode);
                                  }

                                  Future.delayed(
                                      const Duration(milliseconds: 100), () {
                                    if (mounted) {
                                      FocusScope.of(context)
                                          .requestFocus(_dialogHiddenFocusNode);
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          _buildBlueDropdown<String>(
                              value: _selectedBuildingId,
                              hint: "เลือกอาคาร",
                              items: _buildings
                                  .map((e) => DropdownMenuItem(
                                      value: e.id, child: Text(e.name)))
                                  .toList(),
                              onChanged: (val) {
                                setState(() => _selectedBuildingId = val);
                                if (val != null) _loadRooms(val);
                                FocusScope.of(context)
                                    .requestFocus(_dialogHiddenFocusNode);
                              }),
                          const SizedBox(height: 4),
                          _buildBlueDropdown<String>(
                              value: _selectedRoomId,
                              hint: "เลือกห้อง",
                              items: _rooms
                                  .map((e) => DropdownMenuItem(
                                      value: e.id, child: Text(e.name)))
                                  .toList(),
                              onChanged: (val) {
                                setState(() => _selectedRoomId = val);
                                FocusScope.of(context)
                                    .requestFocus(_dialogHiddenFocusNode);
                              }),
                          const SizedBox(height: 12),
                          const Text("สถานะครุภัณฑ์",
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                                color: _isStatusLocked
                                    ? Colors.grey.shade400
                                    : _themeColor,
                                borderRadius: BorderRadius.circular(4)),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _getValidStatusId(_selectedStatusId),
                                hint: Text("เลือกสถานะ",
                                    style: const TextStyle(
                                        color: Colors.white70, fontSize: 14)),
                                items: _statusList
                                    .map((e) => DropdownMenuItem<String>(
                                        value: e['id'].toString(),
                                        child: Text(e['name'])))
                                    .toList(),
                                onChanged: _isStatusLocked
                                    ? null
                                    : (val) {
                                        setState(() => _selectedStatusId = val);
                                        FocusScope.of(context).requestFocus(
                                            _dialogHiddenFocusNode);
                                      },
                                disabledHint: Text(
                                  _originalStatusName ??
                                      "ถูกล็อก ไม่สามารถแก้ไขได้",
                                  style: const TextStyle(
                                      color: Colors.black54, fontSize: 14),
                                ),
                                dropdownColor: _themeColor,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 14),
                                icon: const Icon(Icons.arrow_drop_down,
                                    color: Colors.white),
                                isExpanded: true,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          GestureDetector(
                            onTap: _takePicture,
                            child: Container(
                              height: 150,
                              decoration: BoxDecoration(
                                  color: Colors.grey[200],
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _themeColor)),
                              child: _imageFile != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.file(_imageFile!,
                                          fit: BoxFit.cover))
                                  : (finalImgUrl != null
                                      ? Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: Image.network(
                                                finalImgUrl,
                                                headers: {
                                                  "Authorization":
                                                      "Bearer ${UserToken.value}",
                                                  "Accept": "application/json"
                                                },
                                                fit: BoxFit.cover,
                                                errorBuilder: (c, e, s) =>
                                                    const Column(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                      Icon(Icons.broken_image,
                                                          color: Colors.grey),
                                                      Text("โหลดรูปไม่ได้")
                                                    ]),
                                              ),
                                            ),
                                            Positioned(
                                              bottom: 0,
                                              right: 0,
                                              left: 0,
                                              child: Container(
                                                color: Colors.black54,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 4),
                                                child: const Text(
                                                    "รูปเดิม (แตะภาพเพื่อถ่ายใหม่)",
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10)),
                                              ),
                                            )
                                          ],
                                        )
                                      : const Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                              Icon(Icons.camera_alt,
                                                  size: 40,
                                                  color: Color(0xFF004D79)),
                                              Text("แตะภาพเพื่อถ่ายรูป",
                                                  style: TextStyle(
                                                      color: Color(0xFF004D79),
                                                      fontWeight:
                                                          FontWeight.bold))
                                            ])),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: _isSaving ? null : _saveAll,
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: _themeColor,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12)),
                                  child: _isSaving
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2))
                                      : const Text("บันทึก"),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () => Navigator.pop(context),
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: _themeColor,
                                      side: BorderSide(color: _themeColor),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12)),
                                  child: const Text("ยกเลิก"),
                                ),
                              ),
                            ],
                          )
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Offstage(
              child: TextField(
                focusNode: _dialogHiddenFocusNode,
                controller: _dialogHiddenController,
                autofocus: true,
                keyboardType: TextInputType.none,
                onSubmitted: (value) {
                  if (_isCameraOpen) {
                    _dialogHiddenController.clear();
                    return;
                  }

                  if (value.isNotEmpty) {
                    _handleLocationScan(value);
                    _dialogHiddenController.clear();
                  }

                  Future.delayed(const Duration(milliseconds: 100), () {
                    if (mounted && !_isCameraOpen)
                      FocusScope.of(context)
                          .requestFocus(_dialogHiddenFocusNode);
                  });
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBlueDropdown<T>({
    required T? value,
    required String hint,
    required List<DropdownMenuItem<T>> items,
    required Function(T?) onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
          color: _themeColor, borderRadius: BorderRadius.circular(4)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          hint: Text(hint,
              style: const TextStyle(color: Colors.white70, fontSize: 14)),
          items: items,
          onChanged: onChanged,
          dropdownColor: _themeColor,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
          isExpanded: true,
        ),
      ),
    );
  }
}
