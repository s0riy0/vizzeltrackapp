import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'api_service.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'main.dart';
import 'checking_full_system.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage>
    with WidgetsBindingObserver {
  static const platform = MethodChannel('com.example.assetcouting/uhf');
  static const eventChannel =
      EventChannel('com.example.assetcouting/uhf_event');
  StreamSubscription? _uhfSubscription;

  final FocusNode _hiddenFocusNode = FocusNode();
  final TextEditingController _hiddenController = TextEditingController();

  final FocusNode _dialogHiddenFocusNode = FocusNode();
  final TextEditingController _dialogHiddenController = TextEditingController();

  bool _isLoading = false;
  bool _isUploading = false;

  bool _isLoadMoreRunning = false;
  bool _hasNextPage = true;
  int _currentPage = 1;
  final int _limit = 50;

  int _currentUHFPower = 15;

  List<dynamic> _allAssets = [];
  List<dynamic> _displayAssets = [];
  final Map<String, Map<String, dynamic>> _localPendingData = {};

  late ScrollController _scrollController;

  bool _isScanningMode = false;
  String _currentScanRfid = "";
  String _scanErrorMsg = "";
  dynamic _currentAssetWorkingOn;

  final TextEditingController _noteController = TextEditingController();
  final FocusNode _noteFocusNode = FocusNode();
  bool _isTypingNote = false;

  bool _isCameraOpen = false;

  XFile? _imageFile;
  StateSetter? _dialogSetState;

  String _orgId = "";

  int? _rfidKeyId;
  int? _barcodeKeyId;

  // ตัวแปรสำหรับระบบตัวกรอง (Filter)
  List<Building> _buildings = [];
  List<Room> _rooms = [];
  String? _selectedFilterBuildingId;
  List<String> _selectedFilterRoomIds = [];
  bool _isLoadingRooms = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSavedKeys();
    HardwareKeyboard.instance.addHandler(_handleHardwareKeys);
    _initUHF();

    _scrollController = ScrollController()..addListener(_scrollListener);

    setState(() => _orgId = UserToken.getOrgId());

    if (_orgId.isNotEmpty && _orgId != "0") {
      _fetchAllAssets(isRefresh: true);
      _fetchBuildings(); // โหลดข้อมูลตึกสำหรับ Filter
    }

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
        platform.invokeMethod('close');
      } catch (_) {}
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

  Future<void> _fetchBuildings() async {
    try {
      final b = await ApiService.getBuildings(_orgId);
      if (mounted) setState(() => _buildings = b);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_handleHardwareKeys);
    _uhfSubscription?.cancel();
    _noteController.dispose();
    _noteFocusNode.dispose();
    _hiddenFocusNode.dispose();
    _hiddenController.dispose();
    _dialogHiddenFocusNode.dispose();
    _dialogHiddenController.dispose();
    _scrollController.removeListener(_scrollListener);
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollListener() {
    if (_scrollController.position.extentAfter < 200 &&
        !_isLoading &&
        !_isLoadMoreRunning &&
        _hasNextPage &&
        !_isUploading) {
      _fetchAllAssets();
    }
  }

  bool _handleHardwareKeys(KeyEvent event) {
    if (_isUploading) return false;

    if (!_isScanningMode && ModalRoute.of(context)?.isCurrent != true) {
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
        try {
          _uhfSubscription?.cancel();
          _uhfSubscription = eventChannel
              .receiveBroadcastStream()
              .listen(_onUHFEvent, onError: (_) {});
          platform.invokeMethod('startScan');
        } catch (_) {}
      } else if (event is KeyUpEvent) {
        try {
          platform.invokeMethod('stopScan');
        } catch (_) {}
      }
      return true;
    }

    if (isBarcodeTrigger) {
      if (event is KeyDownEvent) {
        if (_isScanningMode && _dialogSetState != null && !_isTypingNote) {
          FocusScope.of(context).requestFocus(_dialogHiddenFocusNode);
        } else if (!_isScanningMode) {
          FocusScope.of(context).requestFocus(_hiddenFocusNode);
        }
      }
      return false;
    }

    return false;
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
                    } catch (_) {}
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

  Future<void> _fetchAllAssets({bool isRefresh = false}) async {
    if (!mounted) return;
    if (_isLoading || _isLoadMoreRunning) return;

    if (isRefresh) {
      setState(() {
        _isLoading = true;
        _currentPage = 1;
        _hasNextPage = true;
        _allAssets.clear();
        _displayAssets.clear();
      });
    } else {
      setState(() {
        _isLoadMoreRunning = true;
      });
    }

    try {
      final response =
          await ApiService.getAssetsByOrg(_orgId, _currentPage, _limit);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        List<dynamic> rawData = [];
        if (json is Map && json.containsKey('data')) {
          rawData = json['data'];
        } else if (json is List) {
          rawData = json;
        }

        List<dynamic> newItems = rawData.map((item) {
          Map<String, dynamic> newItem = Map<String, dynamic>.from(item);
          var rawRfid =
              newItem['rfidNum'] ?? newItem['rfid'] ?? newItem['rfid_code'];
          String rfidStr = (rawRfid ?? "").toString().trim().toUpperCase();

          newItem['id'] = item['id'];
          newItem['assetID'] = item['id'];
          newItem['name'] =
              newItem['assetName'] ?? newItem['name'] ?? "No Name";
          newItem['rfid'] = rfidStr;
          newItem['location'] =
              "${newItem['roomName'] ?? '-'} (${newItem['buildingName'] ?? '-'})";
          newItem['note'] = newItem['assetDetails'] ??
              newItem['assetDetail'] ??
              newItem['note'] ??
              "";

          // เก็บ ID ตึกและห้องไว้ใช้กรอง
          newItem['buildingId'] =
              (item['buildingID'] ?? item['buildingId'] ?? item['building_id'])
                  ?.toString();
          newItem['roomId'] =
              (item['roomID'] ?? item['roomId'] ?? item['room_id'])?.toString();

          newItem['isRegistered'] = rfidStr.isNotEmpty &&
              rfidStr != "-" &&
              !rfidStr.startsWith("RFID-") &&
              rfidStr.length > 5;

          return newItem;
        }).toList();

        if (mounted) {
          setState(() {
            if (newItems.length < _limit) {
              _hasNextPage = false;
            }
            _allAssets.addAll(newItems);
            _currentPage++;
            _filterDisplayAssets();
          });
        }
      }
    } catch (_) {
      if (mounted && isRefresh) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("โหลดข้อมูลไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ต"),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadMoreRunning = false;
        });
      }
    }
  }

  void _filterDisplayAssets() {
    setState(() {
      _displayAssets = _allAssets.where((asset) {
        bool alreadyRegistered = asset['isRegistered'] == true;

        // ตัวกรองตึก
        bool passBuilding = true;
        if (_selectedFilterBuildingId != null) {
          passBuilding = asset['buildingId'] == _selectedFilterBuildingId;
        }

        // ตัวกรองห้อง
        bool passRoom = true;
        if (_selectedFilterRoomIds.isNotEmpty) {
          passRoom = _selectedFilterRoomIds.contains(asset['roomId']);
        }

        return !alreadyRegistered && passBuilding && passRoom;
      }).toList();
    });

    // ถ้ากรองแล้วของเหลือน้อย ให้โหลดหน้าถัดไปมาเพิ่มอัตโนมัติ
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_displayAssets.length < 10 &&
          _hasNextPage &&
          !_isLoading &&
          !_isLoadMoreRunning) {
        _fetchAllAssets();
      }
    });
  }

  void _initUHF() async {
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    try {
      _uhfSubscription?.cancel();
      _uhfSubscription = eventChannel
          .receiveBroadcastStream()
          .listen(_onUHFEvent, onError: (_) {});
      await platform.invokeMethod('initUHF');
      await platform.invokeMethod('setPower', {'power': _currentUHFPower});
    } catch (_) {}
  }

  void _onUHFEvent(Object? event) {
    if (_isCameraOpen || _isUploading) return;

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
              _localSaveScan(epcHex);
            }
          }
        } catch (_) {
          break;
        }
      }
    }
  }

  void _localSaveScan(String rfidHex) {
    String rfidAscii = "";
    try {
      List<int> bytes = [];
      for (int i = 0; i < rfidHex.length; i += 2) {
        bytes.add(int.parse(rfidHex.substring(i, i + 2), radix: 16));
      }
      rfidAscii = utf8.decode(bytes, allowMalformed: true).trim();
    } catch (_) {}

    String scanResult =
        (rfidAscii.isNotEmpty && RegExp(r'^[a-zA-Z0-9]+$').hasMatch(rfidAscii))
            ? rfidAscii
            : rfidHex;

    _processScanResult(scanResult, "RFID");
  }

  void _handleBarcodeScan(String barcode) {
    if (_isUploading) return;
    _processScanResult(barcode, "Barcode");
  }

  void _processScanResult(String scanCode, String type) {
    bool isDuplicate = _allAssets.any((asset) {
      String existing = (asset['rfid'] ?? "").toString().toUpperCase();
      return existing == scanCode.toUpperCase() &&
          asset['isRegistered'] == true;
    });

    bool isPending = _localPendingData.containsKey(scanCode);

    if (isDuplicate || isPending) {
      if (_isScanningMode && mounted) {
        if (_dialogSetState != null) {
          _dialogSetState!(() {
            _currentScanRfid = "";
            _scanErrorMsg = "รหัสนี้ถูกใช้แล้ว ($type)";
          });
        }
        setState(() {});
      }
      try {
        platform.invokeMethod('beep_fail');
      } catch (_) {}
      return;
    }

    if (_isScanningMode && _dialogSetState != null && mounted) {
      _dialogSetState!(() {
        _scanErrorMsg = "";
        _currentScanRfid = scanCode;
      });
      setState(() {});

      try {
        platform.invokeMethod('beep');
      } catch (_) {}
    }
  }

  void _saveNewRfidToLocal(
      dynamic asset, String newRfid, BuildContext dialogContext) {
    int assetId = asset['id'];

    setState(() {
      _localPendingData[newRfid] = {
        "isCounted": true,
        "note": _noteController.text,
        "image": _imageFile,
        "asset_id": assetId,
        "asset_name": asset['name']
      };
    });

    Navigator.pop(dialogContext);

    if (_localPendingData.length >= 5) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
            "ลงทะเบียนครบ 5 รายการ ระบบกำลังนำข้อมูลขึ้น Server อัตโนมัติ..."),
        backgroundColor: Colors.blueAccent,
        duration: Duration(seconds: 2),
      ));
      _saveRegistrationData(isAutoSave: true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              "พัก '${asset['name']}' ไว้รอบันทึก (${_localPendingData.length}/5)")));
    }

    _filterDisplayAssets();
  }

  Future<void> _saveRegistrationData({bool isAutoSave = false}) async {
    if (_localPendingData.isEmpty) return;

    if (!isAutoSave) {
      bool confirm = await showDialog(
              context: context,
              builder: (c) => AlertDialog(
                    title: const Text("ยืนยันการบันทึก"),
                    content: Text(
                        "ต้องการนำข้อมูล ${_localPendingData.length} รายการขึ้น Server หรือไม่?"),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text("ยกเลิก")),
                      ElevatedButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text("ยืนยัน"))
                    ],
                  )) ??
          false;

      if (!confirm) return;
    }

    setState(() => _isUploading = true);

    int successCount = 0;
    int failCount = 0;
    List<String> successKeys = [];

    for (var entry in _localPendingData.entries) {
      Map<String, dynamic> localData = entry.value;
      bool isError = false;

      try {
        bool isLinked =
            await ApiService.linkRfidToAsset(localData['asset_id'], entry.key);

        if (isLinked) {
          File? imgToUpload;
          if (localData['image'] != null && localData['image'] is XFile) {
            imgToUpload = File((localData['image'] as XFile).path);
          }

          if (imgToUpload != null ||
              (localData['note'] != null && localData['note'].isNotEmpty)) {
            await ApiService.updateAssetMaster(
              localData['asset_id'].toString(),
              assetDetail: localData['note'],
              imageFile: imgToUpload,
            );
          }

          successCount++;
          successKeys.add(entry.key);
        } else {
          isError = true;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
                  "บันทึก '${localData['asset_name']}' ล้มเหลว (ตรวจสอบรหัสซ้ำ/อินเทอร์เน็ต)"),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 4),
            ));
          }
        }
      } catch (_) {
        isError = true;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("เกิดข้อผิดพลาดในการเชื่อมต่อเครือข่าย"),
            backgroundColor: Colors.red,
          ));
        }
      }

      if (isError) failCount++;
    }

    for (var key in successKeys) {
      _localPendingData.remove(key);
    }

    if (mounted) {
      setState(() => _isUploading = false);

      if (failCount == 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("ส่งข้อมูลขึ้น Server สำเร็จ ($successCount รายการ)"),
            backgroundColor: Colors.green));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              "สำเร็จ $successCount รายการ, ล้มเหลว $failCount รายการ (โปรดตรวจสอบแจ้งเตือนสีแดง)"),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 4),
        ));
      }

      _fetchAllAssets(isRefresh: true);
    }
  }

  Future<void> _takePicture() async {
    if (await Permission.camera.request().isGranted) {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text("ไม่พบกล้อง")));
        }
        return;
      }

      _isCameraOpen = true;

      final XFile? result = await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => CustomCameraScreen(camera: cameras.first)));

      _isCameraOpen = false;

      if (result != null && _dialogSetState != null && mounted) {
        _dialogSetState!(() => _imageFile = result);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        FocusScope.of(context).requestFocus(_hiddenFocusNode);
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
            title:
                const Text("ลงทะเบียนครุภัณฑ์", style: TextStyle(fontSize: 16)),
            backgroundColor: const Color(0xFF007AFF),
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                icon: Icon(
                  Icons.filter_list,
                  color: _selectedFilterBuildingId != null
                      ? Colors.yellowAccent
                      : Colors.white,
                ),
                tooltip: "ตัวกรองสถานที่",
                onPressed: _showFilterBottomSheet,
              ),
              IconButton(
                icon: const Icon(Icons.settings_input_antenna),
                tooltip: "ตั้งค่าความแรงคลื่น",
                onPressed: _showPowerSettingDialog,
              ),
              IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () => _fetchAllAssets(isRefresh: true))
            ]),
        body: Stack(
          children: [
            _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _buildAssetList(),
            Offstage(
              child: TextField(
                focusNode: _hiddenFocusNode,
                controller: _hiddenController,
                autofocus: true,
                keyboardType: TextInputType.none,
                onSubmitted: (value) {
                  if (value.isNotEmpty) {
                    _handleBarcodeScan(value.trim());
                    _hiddenController.clear();
                  }
                  Future.delayed(const Duration(milliseconds: 100), () {
                    if (mounted && _dialogSetState == null) {
                      FocusScope.of(context).requestFocus(_hiddenFocusNode);
                    }
                  });
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssetList() {
    int total = _displayAssets.length;
    int pendingCount = _localPendingData.length;

    return Column(children: [
      Container(
          color: Colors.blue[50],
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text("รอลงทะเบียน: $total รายการ",
                style: const TextStyle(fontWeight: FontWeight.bold)),
            if (pendingCount > 0)
              ElevatedButton.icon(
                  icon: const Icon(Icons.save, size: 16),
                  label: Text(_isUploading
                      ? "กำลังอัปโหลด..."
                      : "บันทึก ($pendingCount)"),
                  style: ElevatedButton.styleFrom(
                      backgroundColor:
                          _isUploading ? Colors.grey : Colors.orange,
                      foregroundColor: Colors.white),
                  onPressed: _isUploading ? null : _saveRegistrationData)
          ])),
      Expanded(
          child: ListView.builder(
              controller: _scrollController,
              itemCount: _displayAssets.length + (_isLoadMoreRunning ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _displayAssets.length) {
                  return const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final asset = _displayAssets[index];

                bool isPending = _localPendingData.values
                    .any((val) => val['asset_id'] == asset['id']);

                return Card(
                    color: isPending ? Colors.green.shade50 : Colors.white,
                    elevation: isPending ? 0 : 2,
                    shape: RoundedRectangleBorder(
                        side: BorderSide(
                            color:
                                isPending ? Colors.green : Colors.transparent,
                            width: 1.5),
                        borderRadius: BorderRadius.circular(8)),
                    margin:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: ListTile(
                      leading: CircleAvatar(
                          backgroundColor:
                              isPending ? Colors.green : Colors.grey.shade200,
                          child: Icon(
                              isPending
                                  ? Icons.cloud_upload
                                  : Icons.app_registration,
                              color: isPending ? Colors.white : Colors.grey)),
                      title: Text(asset['name'] ?? "No Name",
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      subtitle: isPending
                          ? Text(
                              _isUploading
                                  ? "ID: ${asset['assetNumber'] ?? asset['id'] ?? '-'}"
                                  : "รอเซฟขึ้น Server...",
                              style: const TextStyle(
                                  color: Colors.green,
                                  fontWeight: FontWeight.bold))
                          : Text(
                              "ID: ${asset['assetNumber'] ?? asset['id'] ?? '-'} \n Location: ${(asset['roomName'] == null && asset['buildingName'] == null) ? '-' : '${asset['roomName'] ?? '-'} (${asset['buildingName'] ?? '-'})'}",
                              style: TextStyle(
                                  fontSize: 12.sp, color: Colors.grey[700])),
                      trailing: isPending
                          ? (_isUploading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.green))
                              : const Icon(Icons.check_circle,
                                  color: Colors.green))
                          : const Icon(Icons.chevron_right),
                      onTap: isPending || _isUploading
                          ? null
                          : () => _openRegisterDialog(asset),
                    ));
              })),
    ]);
  }

  void _openRegisterDialog(dynamic asset) {
    _currentAssetWorkingOn = asset;
    _noteController.text = asset['note'] ?? "";
    _imageFile = null;
    _currentScanRfid = "";
    _scanErrorMsg = "";
    _isScanningMode = true;
    _isTypingNote = false;
    _dialogHiddenController.clear();

    String? serverImageUrl;
    var rawImg = asset['image'] ?? asset['asset_image'];
    if (asset['images'] != null && (asset['images'] as List).isNotEmpty) {
      var first = (asset['images'] as List)[0];
      if (first is Map) {
        rawImg = first['image'];
      } else if (first is String) {
        rawImg = first;
      }
    }
    if (rawImg != null && rawImg.toString().isNotEmpty) {
      String rawPath =
          rawImg.toString().replaceAll('\\', '/').replaceAll('backend/', '');
      if (!rawPath.startsWith('http')) {
        try {
          String origin = Uri.parse(ApiService.baseUrl).origin;
          if (!rawPath.startsWith('/')) rawPath = '/$rawPath';
          serverImageUrl = "$origin$rawPath";
        } catch (_) {}
      } else {
        serverImageUrl = rawPath;
      }
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            _dialogSetState = setStateDialog;

            return GestureDetector(
              onTap: () {
                setStateDialog(() => _isTypingNote = false);
                FocusScope.of(context).requestFocus(_dialogHiddenFocusNode);
                SystemChannels.textInput.invokeMethod('TextInput.hide');
              },
              child: AlertDialog(
                title: Text("ลงทะเบียน: ${asset['name']}",
                    style: const TextStyle(fontSize: 16)),
                content: Stack(
                  children: [
                    SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Builder(builder: (context) {
                          bool hasError = _scanErrorMsg.isNotEmpty;
                          bool isScanned = _currentScanRfid.isNotEmpty;

                          Color bgColor = hasError
                              ? Colors.red[50]!
                              : (isScanned
                                  ? Colors.green[50]!
                                  : Colors.blue[50]!);
                          Color borderColor = hasError
                              ? Colors.red
                              : (isScanned ? Colors.green : Colors.blue);
                          Color iconColor = hasError
                              ? Colors.red
                              : (isScanned ? Colors.green : Colors.blue);
                          Color textColor = hasError
                              ? Colors.red[800]!
                              : (isScanned
                                  ? Colors.green[800]!
                                  : Colors.blue[800]!);

                          String displayText = hasError
                              ? _scanErrorMsg
                              : (isScanned
                                  ? _currentScanRfid
                                  : "กรุณาสแกน Tag Number");

                          return GestureDetector(
                            onTap: () async {
                              if (isScanned) return;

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
                                _handleBarcodeScan(scannedCode);
                              }

                              Future.delayed(const Duration(milliseconds: 100),
                                  () {
                                if (mounted &&
                                    _dialogSetState != null &&
                                    !_isTypingNote) {
                                  FocusScope.of(context)
                                      .requestFocus(_dialogHiddenFocusNode);
                                }
                              });
                            },
                            child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                    color: bgColor,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: borderColor, width: 2),
                                    boxShadow: const [
                                      BoxShadow(
                                          color: Colors.black12,
                                          blurRadius: 4,
                                          offset: Offset(0, 2))
                                    ]),
                                child: Column(children: [
                                  Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                            hasError
                                                ? Icons.error_outline
                                                : Icons.nfc,
                                            size: 30,
                                            color: iconColor),
                                        if (!hasError) ...[
                                          const SizedBox(width: 10),
                                          Icon(Icons.qr_code_scanner,
                                              size: 30, color: iconColor),
                                          const SizedBox(width: 10),
                                          Icon(Icons.camera_alt,
                                              size: 30, color: iconColor),
                                        ]
                                      ]),
                                  const SizedBox(height: 10),
                                  Text(displayText,
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                          color: textColor),
                                      textAlign: TextAlign.center),
                                ])),
                          );
                        }),
                        const SizedBox(height: 20),
                        GestureDetector(
                            onTap: _takePicture,
                            child: Container(
                                height: 150,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                    color: Colors.grey[200],
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: Colors.grey.shade400)),
                                child: _buildImageDisplay(serverImageUrl))),
                        const SizedBox(height: 10),
                        if (!_isTypingNote)
                          GestureDetector(
                            onTap: () {
                              setStateDialog(() => _isTypingNote = true);
                              Future.delayed(const Duration(milliseconds: 100),
                                  () {
                                if (mounted) {
                                  FocusScope.of(context)
                                      .requestFocus(_noteFocusNode);
                                  SystemChannels.textInput
                                      .invokeMethod('TextInput.show');
                                }
                              });
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 16),
                              decoration: BoxDecoration(
                                  border:
                                      Border.all(color: Colors.grey.shade400),
                                  borderRadius: BorderRadius.circular(8),
                                  color: Colors.white),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                        _noteController.text.isEmpty
                                            ? "เพิ่มหมายเหตุ..."
                                            : _noteController.text,
                                        style: TextStyle(
                                            color: _noteController.text.isEmpty
                                                ? Colors.grey
                                                : Colors.black),
                                        overflow: TextOverflow.ellipsis),
                                  ),
                                  const Icon(Icons.edit,
                                      size: 16, color: Colors.grey),
                                ],
                              ),
                            ),
                          )
                        else
                          TextField(
                            controller: _noteController,
                            focusNode: _noteFocusNode,
                            autofocus: true,
                            decoration: InputDecoration(
                              labelText: "หมายเหตุ",
                              border: const OutlineInputBorder(),
                              isDense: true,
                              filled: true,
                              fillColor: Colors.white,
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.check_circle,
                                    color: Colors.green),
                                onPressed: () {
                                  setStateDialog(() => _isTypingNote = false);
                                  FocusScope.of(context)
                                      .requestFocus(_dialogHiddenFocusNode);
                                },
                              ),
                            ),
                            onSubmitted: (_) {
                              setStateDialog(() => _isTypingNote = false);
                              FocusScope.of(context)
                                  .requestFocus(_dialogHiddenFocusNode);
                            },
                          ),
                      ]),
                    ),
                    if (!_isTypingNote)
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
                              _handleBarcodeScan(value.trim());
                              _dialogHiddenController.clear();
                            }
                            Future.delayed(const Duration(milliseconds: 100),
                                () {
                              if (mounted && _dialogSetState != null) {
                                FocusScope.of(context)
                                    .requestFocus(_dialogHiddenFocusNode);
                              }
                            });
                          },
                        ),
                      ),
                  ],
                ),
                actions: [
                  TextButton(
                      onPressed: () {
                        _isScanningMode = false;
                        _dialogSetState = null;
                        Navigator.pop(ctx);
                      },
                      child: const Text("ปิด",
                          style: TextStyle(color: Colors.grey))),
                  ElevatedButton(
                      onPressed: (_currentScanRfid.isNotEmpty &&
                              _scanErrorMsg.isEmpty)
                          ? () =>
                              _saveNewRfidToLocal(asset, _currentScanRfid, ctx)
                          : null,
                      style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF007AFF),
                          disabledBackgroundColor: Colors.grey.shade300,
                          disabledForegroundColor: Colors.grey.shade600,
                          foregroundColor: Colors.white),
                      child: const Text("ยืนยัน"))
                ],
              ),
            );
          },
        );
      },
    ).then((_) {
      _isScanningMode = false;
      _dialogSetState = null;
      _dialogHiddenController.clear();
      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted) {
          FocusScope.of(context).requestFocus(_hiddenFocusNode);
        }
      });
    });
  }

  Widget _buildImageDisplay(String? serverUrl) {
    if (_imageFile != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(File(_imageFile!.path), fit: BoxFit.cover)),
          const Positioned(
              bottom: 5,
              right: 5,
              child: Icon(Icons.check_circle, color: Colors.green, size: 24))
        ],
      );
    }

    if (serverUrl != null && serverUrl.isNotEmpty) {
      return Stack(fit: StackFit.expand, children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              serverUrl,
              headers: {
                "Authorization": "Bearer ${UserToken.value}",
                "Accept": "application/json"
              },
              fit: BoxFit.cover,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return const Center(child: CircularProgressIndicator());
              },
              errorBuilder: (context, error, stackTrace) {
                return Container(
                    color: Colors.grey[200],
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo, size: 40, color: Colors.grey),
                        SizedBox(height: 4),
                        Text("โหลดรูปเดิมไม่ได้",
                            style: TextStyle(color: Colors.grey, fontSize: 10))
                      ],
                    ));
              },
            )),
        Container(
            alignment: Alignment.bottomCenter,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: const Text("แตะเพื่อถ่ายรูป",
                style: TextStyle(color: Colors.black87, fontSize: 10)))
      ]);
    }
    return const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.camera_alt, size: 20, color: Colors.grey),
      Text("แตะเพื่อถ่ายรูป", style: TextStyle(color: Colors.black87))
    ]);
  }

  void _showFilterBottomSheet() {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (context) {
          return StatefulBuilder(builder: (context, setModalState) {
            return Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom,
                    top: 20,
                    left: 16,
                    right: 16),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text("กรองข้อมูลครุภัณฑ์",
                                style: TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.bold)),
                            TextButton(
                              onPressed: () {
                                // ล้างค่าตัวกรองทั้งหมด
                                setModalState(() {
                                  _selectedFilterBuildingId = null;
                                  _selectedFilterRoomIds.clear();
                                  _rooms.clear();
                                });
                                _filterDisplayAssets();
                              },
                              child: const Text("ล้างตัวกรอง",
                                  style: TextStyle(color: Colors.red)),
                            )
                          ]),
                      const SizedBox(height: 10),

                      // ตัวกรองตึก
                      const Text("เลือกอาคาร",
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: _selectedFilterBuildingId,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                        ),
                        items: _buildings
                            .map((b) => DropdownMenuItem(
                                value: b.id, child: Text(b.name)))
                            .toList(),
                        hint: const Text("ทั้งหมด"),
                        onChanged: (val) async {
                          setModalState(() {
                            _selectedFilterBuildingId = val;
                            _selectedFilterRoomIds
                                .clear(); // เปลี่ยนตึก ต้องล้างห้องเดิมทิ้ง
                            _rooms.clear();
                            _isLoadingRooms = true;
                          });
                          if (val != null) {
                            var fetchedRooms = await ApiService.getRooms(val);
                            setModalState(() {
                              _rooms = fetchedRooms;
                              _isLoadingRooms = false;
                            });
                          } else {
                            setModalState(() => _isLoadingRooms = false);
                          }
                        },
                      ),
                      const SizedBox(height: 15),

                      // ตัวกรองห้อง
                      const Text("เลือกห้อง (เลือกได้หลายห้อง)",
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 5),
                      if (_isLoadingRooms)
                        const Center(
                            child: Padding(
                                padding: EdgeInsets.all(20),
                                child: CircularProgressIndicator()))
                      else if (_selectedFilterBuildingId == null)
                        const Padding(
                            padding: EdgeInsets.all(10),
                            child: Text("กรุณาเลือกอาคารก่อน",
                                style: TextStyle(color: Colors.grey)))
                      else if (_rooms.isEmpty)
                        const Padding(
                            padding: EdgeInsets.all(10),
                            child: Text("ไม่พบห้องในอาคารนี้",
                                style: TextStyle(color: Colors.grey)))
                      else
                        ConstrainedBox(
                          constraints: BoxConstraints(
                              maxHeight: MediaQuery.of(context).size.height *
                                  0.4), // กันไม่ให้รายชื่อห้องล้นหน้าจอ
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: _rooms.length,
                            itemBuilder: (context, index) {
                              final room = _rooms[index];
                              final isSelected =
                                  _selectedFilterRoomIds.contains(room.id);
                              return CheckboxListTile(
                                title: Text(room.name),
                                value: isSelected,
                                activeColor: const Color(0xFF007AFF),
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                onChanged: (bool? checked) {
                                  setModalState(() {
                                    if (checked == true) {
                                      _selectedFilterRoomIds.add(room.id);
                                    } else {
                                      _selectedFilterRoomIds.remove(room.id);
                                    }
                                  });
                                },
                              );
                            },
                          ),
                        ),

                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF007AFF),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10))),
                          onPressed: () {
                            Navigator.pop(context); // ปิด Bottom Sheet
                            _filterDisplayAssets(); // ทำการกรอง
                          },
                          child: const Text("ตกลง",
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ]));
          });
        });
  }
}

class CustomCameraScreen extends StatefulWidget {
  final CameraDescription camera;
  const CustomCameraScreen({super.key, required this.camera});
  @override
  CustomCameraScreenState createState() => CustomCameraScreenState();
}

class CustomCameraScreenState extends State<CustomCameraScreen> {
  late CameraController _controller;
  late Future<void> _initializeControllerFuture;
  bool _isCapturing = false;

  int? _rfidKeyId;

  @override
  void initState() {
    super.initState();
    _loadSavedKey();
    _controller = CameraController(widget.camera, ResolutionPreset.high,
        enableAudio: false);
    _initializeControllerFuture = _controller.initialize();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  Future<void> _loadSavedKey() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _rfidKeyId = prefs.getInt('rfid_trigger_key');
      });
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _controller.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    bool isTrigger =
        (_rfidKeyId != null && event.logicalKey.keyId == _rfidKeyId) ||
            event.logicalKey.keyLabel == "Scan" ||
            event.logicalKey.keyId == 49 ||
            event.logicalKey.keyId == 135;

    if (isTrigger && event is KeyDownEvent) {
      _takePicture();
      return true;
    }
    return false;
  }

  Future<void> _takePicture() async {
    if (_isCapturing) return;
    _isCapturing = true;
    try {
      await _initializeControllerFuture;
      final image = await _controller.takePicture();
      if (!mounted) return;
      Navigator.pop(context, image);
    } catch (_) {
      _isCapturing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          FutureBuilder<void>(
              future: _initializeControllerFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.done) {
                  return Center(child: CameraPreview(_controller));
                }
                return const Center(child: CircularProgressIndicator());
              }),
          Positioned(
              top: 50,
              left: 0,
              right: 0,
              child: Center(
                  child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20)),
                      child: const Text(
                          "กดไกปืน หรือ ปุ่มด้านล่าง เพื่อถ่ายรูป",
                          style:
                              TextStyle(color: Colors.white, fontSize: 14))))),
          Positioned(
              bottom: 40,
              left: 0,
              right: 0,
              child: Center(
                  child: FloatingActionButton.large(
                      backgroundColor: Colors.white,
                      onPressed: _takePicture,
                      child: const Icon(Icons.camera,
                          color: Colors.black, size: 50))))
        ]));
  }
}
