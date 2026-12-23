import 'dart:convert';
import 'package:http/http.dart' as http;

class DatabaseService {
  // --- CONFIGURATION ---
  static const String API_KEY = "AIzaSyAy5omVI-EqtQ78l8zc3WVt_GLqdHjXx-E";
  static const String BASE_URL = "https://job-scam-detector-4c532-default-rtdb.asia-southeast1.firebasedatabase.app/";

  // Firebase Auth Endpoints
  static const String AUTH_SIGNUP = "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$API_KEY";
  static const String AUTH_SIGNIN = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$API_KEY";
  static const String AUTH_VERIFY_EMAIL = "https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$API_KEY";
  static const String AUTH_LOOKUP = "https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=$API_KEY";
  static const String AUTH_RESET_PASSWORD = "https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$API_KEY";

  // Helper: Email ko Firebase-safe banana (Python wala get_safe_email)
  static String getSafeEmail(String email) => email.replaceAll('.', ',');

  // ======================1. REGISTER USER FUNCTION (Logic same as Python)==================
  static Future<Map<String, dynamic>> registerUserInDb(
    String email, String username, String password, String fullName, String phone,String role) async {
  
  final client = http.Client(); 
  try {
    final uName = username.trim().toLowerCase();
    final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), ''); 

    // --- 1. Check if Username exists ---
    final usersRes = await client.get(Uri.parse("$cleanUrl/users.json"));
    if (usersRes.statusCode == 200 && usersRes.body != 'null') {
      Map<String, dynamic> users = json.decode(usersRes.body);
      for (var val in users.values) {
        if (val is Map && val['username'] == uName) {
          return {"status": false, "messageKey": "errUserExists"};
        }
      }
    }

    // --- 2. Firebase Auth Signup ---
    final authPayload = {
      "email": email,
      "password": password,
      "returnSecureToken": true
    };
    final authRes = await client.post(Uri.parse(AUTH_SIGNUP), body: json.encode(authPayload));
    final authData = json.decode(authRes.body);

    if (authData.containsKey('error')) {
      String firebaseErr = authData["error"]["message"] ?? "";
      String mappedKey = "errRegFailed";
      if (firebaseErr.contains("EMAIL_EXISTS")) {
        mappedKey = "errEmailExists";
      } else if (firebaseErr.contains("WEAK_PASSWORD")) {
        mappedKey = "errWeakPass";
      }
      return {"status": false, "messageKey": mappedKey};
    }

    String idToken = authData["idToken"];

    // --- 3. Save to Database PEHLE ---
    final sEmail = getSafeEmail(email);
    final userPayload = {
      "email": email,
      "username": uName,
      "password": password, // Latest plain text password sync rakhne ke liye
      "full_name": fullName,
      "phone": phone,
      "role": role,
      "is_verified": false
    };

    final dbRes = await client.put(
      Uri.parse("$cleanUrl/users/$sEmail.json"),
      body: json.encode(userPayload),
    );

    if (dbRes.statusCode != 200) {
      return {"status": false, "messageKey": "errDbSave"};
    }

    // --- 4. Verification Link bhejein ---
    final verifyRes = await client.post(
      Uri.parse(AUTH_VERIFY_EMAIL),
      body: json.encode({"requestType": "VERIFY_EMAIL", "idToken": idToken}),
    );

    if (verifyRes.statusCode == 200) {
      return {"status": true, "messageKey": "regSuccess"};
    } else {
      return {"status": false, "messageKey": "errLinkSend"};
    }
  } catch (e) {
    return {"status": false, "messageKey": "errRegFailed"};
  } finally {
    client.close();
  }
}

  //============= 2. LOGIN USER FUNCTION (Logic same as Python)===========
  static Future<Map<String, dynamic>> loginUser(String identifier, String password) async {
  try {
    String email = identifier.trim();
    final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), '');

    // --- STEP 1: Agar identifier Username hai, toh pehle Email nikal lein ---
    if (!identifier.contains("@")) {
      final usersRes = await http.get(Uri.parse("$cleanUrl/users.json"));
      String? foundEmail;
      
      if (usersRes.statusCode == 200 && usersRes.body != 'null') {
        Map<String, dynamic> users = json.decode(usersRes.body);
        for (var entry in users.entries) {
          var val = entry.value;
          if (val is Map) {
            String dbUsername = val['username'] ?? '';
            String keyEmail = entry.key.replaceAll(',', '.');
            if (dbUsername.toLowerCase() == identifier.trim().toLowerCase()) {
              foundEmail = val['email'] ?? keyEmail;
              break;
            }
          }
        }
      }

      if (foundEmail == null) {
        return {"status": false, "messageKey": "errUserNotFound"};
      }
      email = foundEmail;
    }

    // --- STEP 2: Pehle Firebase Auth se login karke try karein ---
    final loginRes = await http.post(
      Uri.parse(AUTH_SIGNIN),
      body: json.encode({
        "email": email,
        "password": password,
        "returnSecureToken": true,
      }),
    );
    
    final loginData = json.decode(loginRes.body);

    // Agar Firebase Auth mein successfully login ho gaya
    if (!loginData.containsKey('error')) {
      String token = loginData["idToken"];
      final lookupRes = await http.post(
        Uri.parse(AUTH_LOOKUP),
        body: json.encode({"idToken": token}),
      );
      final lookupData = json.decode(lookupRes.body);

      if (lookupData.containsKey('users') && (lookupData['users'] as List).isNotEmpty) {
        bool firebaseVerified = lookupData['users'][0]['emailVerified'] ?? false;

        if (!firebaseVerified) {
          return {"status": false, "messageKey": "errVerifyEmail"};
        }

        // Database status update
        final sEmail = getSafeEmail(email);
        await http.patch(
          Uri.parse("$cleanUrl/users/$sEmail.json"),
          body: json.encode({"is_verified": true}),
        );
        return {"status": true, "messageKey": "success", "email": email};
      }
    }

    // --- STEP 3: Agar Firebase fail ho gaya, toh Database plain text password check karein ---
    final sEmail = getSafeEmail(email);
    final userRes = await http.get(Uri.parse("$cleanUrl/users/$sEmail.json"));

    if (userRes.statusCode == 200 && userRes.body != 'null') {
      Map<String, dynamic> userData = json.decode(userRes.body);
      String dbPassword = userData['password']?.toString() ?? '';

      // Plain text password match karein
      if (dbPassword == password.trim()) {
        bool isVerified = userData['is_verified'] ?? true;
        if (!isVerified) {
          return {"status": false, "messageKey": "errVerifyEmail"};
        }
        return {"status": true, "messageKey": "success", "email": email};
      } else {
        // Agar database mein user mila par password galat hai
        return {"status": false, "messageKey": "errWrongPass"};
      }
    }

    // Agar na Firebase mein chala aur na hi Database mein user/password match hua
    return {"status": false, "messageKey": "errWrongPass"};

  } catch (e) {
    print("Login Exception: ${e.toString()}"); // Debugging ke liye console me print hoga
    return {"status": false, "messageKey": "errLoginFailed"};
  }
}
  //================================== 3. RESET PASSWORD FUNCTION=====================
  static Future<Map<String, dynamic>> resetPassword(String email) async {
    try {
      final payload = {
        "requestType": "PASSWORD_RESET",
        "email": email
      };
      final res = await http.post(Uri.parse(AUTH_RESET_PASSWORD), body: json.encode(payload));
      final data = json.decode(res.body);
      
      if (data.containsKey('error')) {
        return {"status": false, "message": data["error"]["message"]};
      }
      
      return {"status": true, "messagekey": "Password reset email sent successfully!"};
    } catch (e) {
      return {"status": false, "message": e.toString()};
    }
  }

  //======================delete account ======================
  static Future<Map<String, dynamic>> deleteUserAccount(
    String email,
    String password,
  ) async {
    try {
      final cleanEmail = email.trim().toLowerCase();
      if (cleanEmail.isEmpty) {
        return {"status": false, "message": "Email is required"};
      }

      final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), '');
      final safeEmail = getSafeEmail(cleanEmail);

      // 1. Firebase Auth Sign-In (idToken ke liye)
      String? idToken;
      final authRes = await http.post(
        Uri.parse(AUTH_SIGNIN),
        body: json.encode({
          "email": cleanEmail,
          "password": password,
          "returnSecureToken": true,
        }),
      );

      if (authRes.statusCode == 200) {
        final decodedAuth = json.decode(authRes.body);
        if (decodedAuth is Map && decodedAuth['idToken'] != null) {
          idToken = decodedAuth['idToken'].toString();
        }
      } else {
        // Fallback: Agar user DB mein plain-text password se registered hai toh verify karein
        final userCheckRes =
            await http.get(Uri.parse("$cleanUrl/users/$safeEmail.json"));
        bool dbPasswordMatches = false;
        if (userCheckRes.statusCode == 200 &&
            userCheckRes.body.isNotEmpty &&
            userCheckRes.body != 'null') {
          final decodedUser = json.decode(userCheckRes.body);
          if (decodedUser is Map) {
            final dbPass = (decodedUser['password'] ?? '').toString();
            if (dbPass.isNotEmpty && dbPass == password.trim()) {
              dbPasswordMatches = true;
            }
          }
        }

        if (!dbPasswordMatches) {
          return {
            "status": false,
            "message": "Authentication failed: Please check your password.",
          };
        }
      }

      // 2. Saare user nodes se data delete karein
      const List<String> userNodes = [
        "pdf",
        "qr",
        "screenshots",
        "text",
        "url",
        "users",
      ];

      for (final node in userNodes) {
        try {
          await http.delete(Uri.parse("$cleanUrl/$node/$safeEmail.json"));
        } catch (e) {
          print("Error deleting $node/$safeEmail: $e");
        }
      }

      // 3. Firebase Auth account delete karein (agar idToken mila hai)
      if (idToken != null && idToken.isNotEmpty) {
        final deleteAuthRes = await http.post(
          Uri.parse(
            "https://identitytoolkit.googleapis.com/v1/accounts:delete?key=$API_KEY",
          ),
          body: json.encode({"idToken": idToken}),
        );

        if (deleteAuthRes.statusCode != 200) {
          return {
            "status": false,
            "message":
                "Database data deleted, but Auth account deletion failed.",
          };
        }
      }

      return {
        "status": true,
        "message": "Account and all associated scan records deleted successfully.",
      };
    } catch (e) {
      return {"status": false, "message": "Error: ${e.toString()}"};
    }
  }

  //====================== Dashboard Analytics Summary (Single Function) ========
  static Future<Map<String, dynamic>> fetchDashboardAnalyticsSummary({
    String? userEmail,
  }) async {
    const emptySummary = <String, dynamic>{
      "total_scans": 0,
      "url_scans": 0,
      "screenshot_scans": 0,
      "pdf_scans": 0,
      "qr_scans": 0,
      "text_scans": 0,
      "risk_scans": 0,
      "moderate_scans": 0,
      "safe_scans": 0,
      "records": <Map<String, dynamic>>[],
    };

    try {
      final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), '');
      final safeEmail = (userEmail != null && userEmail.trim().isNotEmpty)
          ? getSafeEmail(userEmail.trim().toLowerCase())
          : 'guest';

      const scanNodes = ['url', 'screenshots', 'pdf', 'qr', 'text'];

      int urlCount = 0;
      int screenshotCount = 0;
      int pdfCount = 0;
      int qrCount = 0;
      int textCount = 0;

      int riskCount = 0;
      int moderateCount = 0;
      int safeCount = 0;

      final List<Map<String, dynamic>> allRecords = [];

      for (final node in scanNodes) {
        final res = await http
            .get(Uri.parse("$cleanUrl/$node/$safeEmail.json"))
            .timeout(const Duration(seconds: 15));

        if (res.statusCode == 200 && res.body.isNotEmpty && res.body != 'null') {
          final decoded = json.decode(res.body);
          if (decoded is Map) {
            int nodeItemCount = 0;

            decoded.forEach((key, value) {
              if (value is Map) {
                nodeItemCount++;
                final item = Map<String, dynamic>.from(value);
                item['id'] = key.toString();
                item['node'] = node;
                item['scan_type'] = (item['scan_type'] ?? node).toString();
                allRecords.add(item);

                final rawResult = item['result'];
                final resultMap = rawResult is Map ? rawResult : const {};
                final threatText = (resultMap['threat_level'] ??
                        resultMap['threatLevel'] ??
                        resultMap['verdict'] ??
                        resultMap['status'] ??
                        item['threat_level'] ??
                        '')
                    .toString()
                    .toLowerCase();

                final isHigh = threatText.contains('high') ||
                    threatText.contains('scam') ||
                    threatText.contains('phish') ||
                    threatText.contains('critical') ||
                    threatText.contains('malicious') ||
                    threatText.contains('danger') ||
                    threatText.contains('risk');

                final isModerate = !isHigh &&
                    (threatText.contains('medium') ||
                        threatText.contains('moderate') ||
                        threatText.contains('suspicious') ||
                        threatText.contains('warn') ||
                        threatText.contains('caution'));

                if (isHigh) {
                  riskCount++;
                } else if (isModerate) {
                  moderateCount++;
                } else {
                  safeCount++;
                }
              }
            });

            if (node == 'url') urlCount = nodeItemCount;
            if (node == 'screenshots') screenshotCount = nodeItemCount;
            if (node == 'pdf') pdfCount = nodeItemCount;
            if (node == 'qr') qrCount = nodeItemCount;
            if (node == 'text') textCount = nodeItemCount;
          }
        }
      }

      allRecords.sort((a, b) {
        final aTime = (a['saved_at'] ?? '').toString();
        final bTime = (b['saved_at'] ?? '').toString();
        return bTime.compareTo(aTime);
      });

      final totalScans =
          urlCount + screenshotCount + pdfCount + qrCount + textCount;

      return {
        "total_scans": totalScans,
        "url_scans": urlCount,
        "screenshot_scans": screenshotCount,
        "pdf_scans": pdfCount,
        "qr_scans": qrCount,
        "text_scans": textCount,
        "risk_scans": riskCount,
        "moderate_scans": moderateCount,
        "safe_scans": safeCount,
        "records": allRecords,
      };
    } catch (_) {
      return emptySummary;
    }
  }


//====================== FETCH USER PROFILE (No Hardcode) =====================
  static Future<Map<String, dynamic>> fetchUserProfile(String email) async {
    try {
      final cleanEmail = email.trim();
      if (cleanEmail.isEmpty) {
        return {"status": false, "message": "Email is required"};
      }

      final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), '');
      final sEmail = getSafeEmail(cleanEmail.toLowerCase());
      final res = await http
          .get(Uri.parse("$cleanUrl/users/$sEmail.json"))
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200 && res.body.isNotEmpty && res.body != 'null') {
        final decoded = json.decode(res.body);
        if (decoded is Map) {
          final data = Map<String, dynamic>.from(decoded);
          return {
            "status": true,
            "data": data,
            "username": (data["username"] ?? "").toString(),
            "full_name": (data["full_name"] ?? "").toString(),
            "role": (data["role"] ?? "").toString(),
            "password": (data["password"] ?? "").toString(),
            "photo": (data["photo"] ?? "").toString(),
            "email": (data["email"] ?? cleanEmail).toString(),
          };
        }
      }

      return {"status": false, "message": "User profile not found"};
    } catch (e) {
      return {"status": false, "message": "Fetch failed: $e"};
    }
  }

    // ====================== 1. UPDATE PROFILE PHOTO ONLY =====================
  static Future<Map<String, dynamic>> updateProfilePhoto({
    required String email,
    required String photo,
  }) async {
    try {
      final cleanEmail = email.trim();
      if (cleanEmail.isEmpty) {
        return {"status": false, "message": "Email is required"};
      }

      final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), '');
      final sEmail = getSafeEmail(cleanEmail.toLowerCase());
      final userUri = Uri.parse("$cleanUrl/users/$sEmail.json");

      final patchRes = await http
          .patch(
            userUri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              "photo": photo.trim(),
              "updated_at": DateTime.now().toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (patchRes.statusCode < 200 || patchRes.statusCode >= 300) {
        return {
          "status": false,
          "message": "Failed to update photo (${patchRes.statusCode})",
        };
      }

      return {
        "status": true,
        "message": "Profile photo updated successfully",
      };
    } catch (e) {
      return {"status": false, "message": "Photo update error: $e"};
    }
  }

  // ============== 2. UPDATE USERNAME AND/OR PASSWORD =======================
  static Future<Map<String, dynamic>> updateUsernameAndPassword({
    required String email,
    String? username,
    String? currentPassword,
    String? newPassword,
  }) async {
    try {
      final cleanEmail = email.trim();
      if (cleanEmail.isEmpty) {
        return {"status": false, "message": "Email is required"};
      }

      final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), '');
      final sEmail = getSafeEmail(cleanEmail.toLowerCase());
      final userUri = Uri.parse("$cleanUrl/users/$sEmail.json");

      Map<String, dynamic> existingUser = {};
      try {
        final existingRes =
            await http.get(userUri).timeout(const Duration(seconds: 15));
        if (existingRes.statusCode == 200 &&
            existingRes.body.isNotEmpty &&
            existingRes.body != 'null') {
          final decoded = json.decode(existingRes.body);
          if (decoded is Map) {
            existingUser = Map<String, dynamic>.from(decoded);
          }
        }
      } catch (_) {}

      final updatedFields = <String>[];
      final dbPatch = <String, dynamic>{};

      if (username != null && username.trim().isNotEmpty) {
        final uName = username.trim().toLowerCase();
        final usersRes = await http
            .get(Uri.parse("$cleanUrl/users.json"))
            .timeout(const Duration(seconds: 15));
        if (usersRes.statusCode == 200 &&
            usersRes.body.isNotEmpty &&
            usersRes.body != 'null') {
          final allUsers = json.decode(usersRes.body);
          if (allUsers is Map) {
            for (final entry in allUsers.entries) {
              if (entry.key.toString().toLowerCase() != sEmail.toLowerCase() &&
                  entry.value is Map) {
                final otherUsername = (entry.value['username'] ?? '')
                    .toString()
                    .trim()
                    .toLowerCase();
                if (otherUsername == uName) {
                  return {
                    "status": false,
                    "messageKey": "errUserExists",
                    "message": "Username already in use",
                  };
                }
              }
            }
          }
        }

        dbPatch["username"] = uName;
        updatedFields.add("username");
      }

      if (newPassword != null && newPassword.isNotEmpty) {
        if (newPassword.length < 6) {
          return {
            "status": false,
            "messageKey": "errWeakPass",
            "message": "Password must be at least 6 characters",
          };
        }

        final passForAuth =
            (currentPassword != null && currentPassword.isNotEmpty)
                ? currentPassword
                : (existingUser["password"]?.toString() ?? "");

        if (passForAuth.isNotEmpty) {
          final signInRes = await http
              .post(
                Uri.parse(AUTH_SIGNIN),
                body: json.encode({
                  "email": cleanEmail,
                  "password": passForAuth,
                  "returnSecureToken": true,
                }),
              )
              .timeout(const Duration(seconds: 15));

          final signInData = json.decode(signInRes.body);
          if (signInRes.statusCode == 200 &&
              signInData is Map &&
              signInData["idToken"] != null) {
            final passRes = await http
                .post(
                  Uri.parse(
                    "https://identitytoolkit.googleapis.com/v1/accounts:update?key=$API_KEY",
                  ),
                  body: json.encode({
                    "idToken": signInData["idToken"],
                    "password": newPassword,
                    "returnSecureToken": true,
                  }),
                )
                .timeout(const Duration(seconds: 15));

            final passData = json.decode(passRes.body);
            if (passRes.statusCode != 200 ||
                (passData is Map && passData.containsKey("error"))) {
              final error = passData is Map ? passData["error"] : null;
              final errorMessage = error is Map ? error["message"] : null;
              return {
                "status": false,
                "message": errorMessage is String
                    ? errorMessage
                    : "Failed to update auth password",
              };
            }
          }
        }

        dbPatch["password"] = newPassword;
        updatedFields.add("password");
      }

      if (updatedFields.isEmpty) {
        return {"status": false, "message": "Nothing to update"};
      }

      dbPatch["updated_at"] = DateTime.now().toIso8601String();

      final patchRes = await http
          .patch(
            userUri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode(dbPatch),
          )
          .timeout(const Duration(seconds: 20));

      if (patchRes.statusCode < 200 || patchRes.statusCode >= 300) {
        return {
          "status": false,
          "message": "Failed to update database (${patchRes.statusCode})",
        };
      }

      return {
        "status": true,
        "updatedFields": updatedFields,
        "message": "Updated: ${updatedFields.join(', ')}",
      };
    } catch (e) {
      return {"status": false, "message": "Update error: $e"};
    }
  }

//======================Scan Results ==============================================
    //====================== Scan Results (5 Separate Nodes) =====================
  static Future<Map<String, dynamic>> saveScanResult({
    required String scanType,
    required String sourceContent,
    required String language,
    required Map<String, String> result,
    required List<Map<String, dynamic>> chatHistory,
    String? userEmail,
  }) async {
    try {
      final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), '');
      final safeEmail = (userEmail != null && userEmail.trim().isNotEmpty)
          ? getSafeEmail(userEmail.trim().toLowerCase())
          : 'guest';

      final normalizedType = scanType.trim().toLowerCase();
      String nodeName;

      if (normalizedType.contains('qr')) {
        nodeName = 'qr';
      } else if (normalizedType.contains('url') ||
          normalizedType.contains('link')) {
        nodeName = 'url';
      } else if (normalizedType.contains('screenshot') ||
          normalizedType.contains('image') ||
          normalizedType.contains('ocr')) {
        nodeName = 'screenshots';
      } else if (normalizedType.contains('pdf') ||
          normalizedType.contains('doc')) {
        nodeName = 'pdf';
      } else {
        nodeName = 'text';
      }

      final scanData = {
        "scan_type": nodeName,
        "source_content": sourceContent,
        "language": language,
        "result": result,
        "chat_history": chatHistory,
        "saved_at": DateTime.now().toIso8601String(),
      };

      final res = await http.post(
        Uri.parse("$cleanUrl/$nodeName/$safeEmail.json"),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(scanData),
      );

      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        return {
          "status": true,
          "node": nodeName,
          "id": decoded is Map ? decoded["name"] : null,
        };
      }

      return {"status": false, "message": "Failed to save"};
    } catch (e) {
      return {"status": false, "message": e.toString()};
    }
  }


  //====================== Activity Page (All 5 Nodes or Specific Type) ========
    //====================== Activity Page (All 5 Nodes or Specific Type) ========
  static Future<List<Map<String, dynamic>>> fetchScanResults({
    String? userEmail,
    String? scanType,
  }) async {
    try {
      final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), '');
      final safeEmail = (userEmail != null && userEmail.trim().isNotEmpty)
          ? getSafeEmail(userEmail.trim().toLowerCase())
          : 'guest';

      const allNodes = ['qr', 'url', 'screenshots', 'pdf', 'text'];
      List<String> nodesToFetch = allNodes;

      if (scanType != null && scanType.trim().isNotEmpty) {
        final normalizedType = scanType.trim().toLowerCase();
        String specificNode;

        if (normalizedType.contains('qr')) {
          specificNode = 'qr';
        } else if (normalizedType.contains('url') ||
            normalizedType.contains('link')) {
          specificNode = 'url';
        } else if (normalizedType.contains('screenshot') ||
            normalizedType.contains('image') ||
            normalizedType.contains('ocr')) {
          specificNode = 'screenshots';
        } else if (normalizedType.contains('pdf') ||
            normalizedType.contains('doc')) {
          specificNode = 'pdf';
        } else {
          specificNode = 'text';
        }

        nodesToFetch = [specificNode];
      }

      final List<Map<String, dynamic>> list = [];

      for (final nodeName in nodesToFetch) {
        final res = await http.get(
          Uri.parse("$cleanUrl/$nodeName/$safeEmail.json"),
        );

        if (res.statusCode == 200 && res.body != 'null' && res.body.isNotEmpty) {
          final decoded = json.decode(res.body);
          if (decoded is Map) {
            decoded.forEach((key, value) {
              if (value is Map) {
                final item = Map<String, dynamic>.from(value);
                item['id'] = key.toString();
                item['scan_type'] = (item['scan_type'] ?? nodeName).toString();
                item['node'] = nodeName;
                list.add(item);
              }
            });
          }
        }
      }

      list.sort((a, b) {
        final aTime = (a['saved_at'] ?? '').toString();
        final bTime = (b['saved_at'] ?? '').toString();
        return bTime.compareTo(aTime);
      });

      return list;
    } catch (e) {
      return [];
    }
  }

  static Future<bool> deleteScanResultById({
    required String recordId,
    String? userEmail,
    String? scanType,
  }) async {
    if (recordId.trim().isEmpty) return false;
    try {
      final cleanUrl = BASE_URL.replaceAll(RegExp(r'/$'), '');
      final safeEmail = (userEmail != null && userEmail.trim().isNotEmpty)
          ? getSafeEmail(userEmail.trim().toLowerCase())
          : 'guest';

      const allNodes = ['qr', 'url', 'screenshots', 'pdf', 'text'];

      if (scanType != null && scanType.trim().isNotEmpty) {
        final normalizedType = scanType.trim().toLowerCase();
        String nodeName;

        if (normalizedType.contains('qr')) {
          nodeName = 'qr';
        } else if (normalizedType.contains('url') ||
            normalizedType.contains('link')) {
          nodeName = 'url';
        } else if (normalizedType.contains('screenshot') ||
            normalizedType.contains('image') ||
            normalizedType.contains('ocr')) {
          nodeName = 'screenshots';
        } else if (normalizedType.contains('pdf') ||
            normalizedType.contains('doc')) {
          nodeName = 'pdf';
        } else {
          nodeName = 'text';
        }

        final res = await http.delete(
          Uri.parse("$cleanUrl/$nodeName/$safeEmail/$recordId.json"),
        );
        return res.statusCode == 200;
      }

      for (final nodeName in allNodes) {
        final checkRes = await http.get(
          Uri.parse("$cleanUrl/$nodeName/$safeEmail/$recordId.json"),
        );
        if (checkRes.statusCode == 200 &&
            checkRes.body.isNotEmpty &&
            checkRes.body != 'null') {
          final delRes = await http.delete(
            Uri.parse("$cleanUrl/$nodeName/$safeEmail/$recordId.json"),
          );
          return delRes.statusCode == 200;
        }
      }

      return false;
    } catch (e) {
      return false;
    }
  }


}