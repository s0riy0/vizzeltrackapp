import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'main.dart';
import 'checking_full_system.dart';

class ApiService {
  static String baseUrl = 'https://api-dev.vizzeltrack.com';
  static const Duration _timeout = Duration(seconds: 15);

  static Map<String, String> get _headers => {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "Authorization": "Bearer ${UserToken.value ?? ''}",
      };

  // ---------------------------------------------------------------------------
  // AUTH & USER
  // ---------------------------------------------------------------------------

  static Future<http.Response> login(String email, String password) async {
    final url = Uri.parse('$baseUrl/auth/login');
    return await http
        .post(
          url,
          headers: {
            "Content-Type": "application/json",
            "Accept": "application/json",
          },
          body: jsonEncode({"email": email, "password": password}),
        )
        .timeout(_timeout);
  }

  static Future<http.Response> getMe() async {
    final url = Uri.parse('$baseUrl/auth/me');
    return await http.get(url, headers: _headers).timeout(_timeout);
  }

  static Future<http.Response> checkOrgSelectionPermission() async {
    final url = Uri.parse('$baseUrl/auth/check-org-selection');
    return await http.get(url, headers: _headers).timeout(_timeout);
  }

  static Future<http.Response> getSelectableOrgs() async {
    final url = Uri.parse('$baseUrl/auth/selectable-orgs');
    return await http.get(url, headers: _headers).timeout(_timeout);
  }

  static Future<http.Response> switchOrganization(int orgId) async {
    final url = Uri.parse('$baseUrl/auth/switch-organization');
    return await http
        .post(
          url,
          headers: _headers,
          body: jsonEncode({"organizationID": orgId}),
        )
        .timeout(_timeout);
  }

  static Future<http.Response> getUsers(String orgId) async {
    final url = Uri.parse('$baseUrl/user/organization/$orgId/1/100?verify=2');
    return await http.get(url, headers: _headers).timeout(_timeout);
  }

  // ---------------------------------------------------------------------------
  // ASSET MANAGEMENT
  // ---------------------------------------------------------------------------

  static Future<http.Response> getAssetsByOrg(
    String orgId,
    int page,
    int limit, {
    bool? hasRfid,
    String? search,
    String? buildingId,
    String? roomId,
  }) async {
    List<String> queryParams = [];

    if (hasRfid != null) queryParams.add("hasRfid=$hasRfid");
    if (search != null && search.isNotEmpty) queryParams.add("search=$search");
    if (buildingId != null && buildingId.isNotEmpty)
      queryParams.add("buildingID=$buildingId");
    if (roomId != null && roomId.isNotEmpty) queryParams.add("roomID=$roomId");

    String queryString =
        queryParams.isNotEmpty ? "?${queryParams.join('&')}" : "";
    final url = Uri.parse('$baseUrl/asset/get/$orgId/$page/$limit$queryString');

    return await http.get(url, headers: _headers).timeout(_timeout);
  }

  static Future<Map<String, dynamic>?> getAssetDetail(String assetId) async {
    final url = Uri.parse('$baseUrl/asset/get_one/$assetId');
    try {
      final res = await http.get(url, headers: _headers).timeout(_timeout);
      if (res.statusCode == 200) {
        return jsonDecode(res.body)['data'];
      }
    } catch (e) {
      debugPrint("GetAssetDetail Error: $e");
    }
    return null;
  }

  static Future<bool> linkRfidToAsset(int assetId, String rfid) async {
    final url = Uri.parse('$baseUrl/asset/rfid/$assetId/$rfid');
    try {
      final res = await http
          .patch(url, headers: _headers, body: jsonEncode({}))
          .timeout(_timeout);
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> moveAssetRoom(String assetId, String roomId) async {
    final url = Uri.parse('$baseUrl/asset/room/move');
    try {
      final res = await http
          .post(
            url,
            headers: _headers,
            body: jsonEncode({"assetID": assetId, "roomID": roomId}),
          )
          .timeout(_timeout);
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  static Future<http.StreamedResponse> updateAssetMaster(
    String assetId, {
    String? rfidNum,
    String? assetName,
    String? userId,
    String? assetStatusId,
    String? assetDetail,
    File? imageFile,
  }) async {
    final url = Uri.parse('$baseUrl/asset/update/$assetId');
    var request = http.MultipartRequest('PATCH', url);
    request.headers.addAll(_headers);

    if (rfidNum != null) request.fields['rfidNum'] = rfidNum;
    if (assetName != null) request.fields['assetName'] = assetName;
    if (userId != null) {
      request.fields['userId'] = userId;
      request.fields['user_id'] = userId;
      request.fields['userID'] = userId;
    }
    if (assetStatusId != null) request.fields['assetStatusID'] = assetStatusId;
    if (assetDetail != null) request.fields['assetDetail'] = assetDetail;

    if (imageFile != null) {
      request.files
          .add(await http.MultipartFile.fromPath('images', imageFile.path));
    }

    return await request.send().timeout(_timeout);
  }

  // ---------------------------------------------------------------------------
  // CHECKING SYSTEM
  // ---------------------------------------------------------------------------

  static Future<List<CheckJob>> getAllJobs(String orgId) async {
    final url = Uri.parse('$baseUrl/checkJob/list/get/$orgId');
    try {
      final res = await http.get(url, headers: _headers).timeout(_timeout);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        List<dynamic> list = data is Map && data.containsKey('data')
            ? data['data']
            : (data is List ? data : []);
        return list.map((e) => CheckJob.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint("GetJobs Error: $e");
    }
    return [];
  }

  static Future<List<CheckAsset>> getJobAssets(String jobId) async {
    final url = Uri.parse('$baseUrl/checkJob/asset/get/$jobId');
    try {
      final res = await http.get(url, headers: _headers).timeout(_timeout);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        List<dynamic> list = data is Map && data.containsKey('data')
            ? data['data']
            : (data is List ? data : []);
        return list.map((e) => CheckAsset.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint("GetAssets Error: $e");
    }
    return [];
  }

  static Future<Map<String, dynamic>?> scanAssetOnJob(
      String rfid, String jobId) async {
    final url = Uri.parse('$baseUrl/checkJob/isCount/$rfid/$jobId');
    try {
      final res = await http
          .patch(url, headers: _headers, body: jsonEncode({}))
          .timeout(_timeout);
      if (res.statusCode == 200 || res.statusCode == 201) {
        return jsonDecode(res.body);
      }
    } catch (e) {
      debugPrint("Scan Error: $e");
    }
    return null;
  }

  static Future<bool> stopCheckJob(String jobId) async {
    final url = Uri.parse('$baseUrl/checkJob/stop/$jobId');
    try {
      final res = await http
          .patch(url, headers: _headers, body: jsonEncode({}))
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> uploadCheckImage(String checkId, File image) async {
    final url = Uri.parse('$baseUrl/checkJob/image/store/$checkId');
    var request = http.MultipartRequest('POST', url);
    request.headers.addAll(_headers);
    request.files.add(await http.MultipartFile.fromPath('image', image.path));
    try {
      var res = await request.send().timeout(_timeout);
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> addCheckNote(String checkId, String note) async {
    final url = Uri.parse('$baseUrl/checkJob/note/$checkId');
    try {
      var res = await http
          .post(url, headers: _headers, body: jsonEncode({"note": note}))
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // FACILITIES & STATUS (Master Data)
  // ---------------------------------------------------------------------------

  static Future<List<Building>> getBuildings(String orgId) async {
    final url = Uri.parse('$baseUrl/facility/building/get/$orgId');
    try {
      final res = await http.get(url, headers: _headers).timeout(_timeout);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        List<dynamic> list = (data is List) ? data : data['data'] ?? [];
        return list.map((e) => Building.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint('Buildings Error: $e');
    }
    return [];
  }

  static Future<List<Room>> getRooms(String buildingId) async {
    final url = Uri.parse('$baseUrl/facility/room/get?buildingID=$buildingId');
    try {
      final res = await http.get(url, headers: _headers).timeout(_timeout);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        List<dynamic> list = (data is List) ? data : data['data'] ?? [];
        return list.map((e) => Room.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint('Rooms Error: $e');
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getAllStatuses(String orgId) async {
    final url =
        Uri.parse('$baseUrl/asset/status/get_all?organizationID=$orgId');
    try {
      final response = await http.get(url, headers: _headers).timeout(_timeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<dynamic> list = (data is Map && data.containsKey('data'))
            ? data['data']
            : (data is List ? data : []);
        return list
            .map((e) => {
                  "id": e['id'].toString(),
                  "name": e['status']?.toString() ??
                      e['name']?.toString() ??
                      "ไม่ระบุ",
                  "isLocked": e['isLocked'] == true ||
                      e['isLocked'] == 1 ||
                      e['isLocked'] == 'true'
                })
            .toList();
      }
    } catch (e) {
      debugPrint("GetStatuses Error: $e");
    }
    return [];
  }
}
