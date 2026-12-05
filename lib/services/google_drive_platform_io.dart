// lib/services/google_drive_platform_io.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

void openExternalUrl(String uri) {
  try {
    Process.run('cmd', ['/c', 'start', '', uri]);
  } catch (_) {}
}

String readMetaClientId() => '';

void ensureWebHelperInjected() {}

/// فتح جلسة مصادقة Google OAuth 2.0 رسمية على Windows Desktop عبر خادم محلي مؤقت (Loopback IP)
/// للحصول على Access Token و Refresh Token للرفع التلقائي المباشر دون تدخل يدوي
Future<({String? token, String? refreshToken, String? error})>
    requestGoogleOAuthSession(
  String activeId, {
  String clientSecret = '',
}) async {
  HttpServer? server;
  try {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    final redirectUri = 'http://127.0.0.1:$port';

    final codeVerifier = _generateCodeVerifier();
    final codeChallenge = _computeS256Challenge(codeVerifier);

    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': activeId.trim(),
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope':
          'https://www.googleapis.com/auth/drive.file https://www.googleapis.com/auth/userinfo.email https://www.googleapis.com/auth/userinfo.profile',
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
      'access_type': 'offline',
      'prompt': 'consent',
    });

    openExternalUrl(authUri.toString());

    final request = await server.first.timeout(
      const Duration(minutes: 3),
    );

    final code = request.uri.queryParameters['code'];
    final authError = request.uri.queryParameters['error'];

    request.response.headers.contentType = ContentType.html;
    if (code != null && code.isNotEmpty) {
      request.response.write('''
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head><meta charset="utf-8"><title>تم الربط بنجاح</title></head>
<body style="font-family:Segoe UI,Tahoma,sans-serif;background:#0B1324;color:#fff;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;">
  <div style="background:#111C33;border:2px solid #10B981;border-radius:18px;padding:30px;text-align:center;max-width:440px;">
    <h2 style="color:#34D399;margin-top:0;">✅ تم ربط منظومة الكنترول بحساب Google Drive بنجاح!</h2>
    <p style="color:#CBD5E1;font-size:14px;line-height:1.6;">سيتم الآن رفع النسخ الاحتياطية تلقائياً إلى السحابة.<br>يمكنك إغلاق هذه الصفحة والعودة إلى برنامج الكنترول.</p>
  </div>
</body>
</html>''');
    } else {
      request.response.write('''
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head><meta charset="utf-8"><title>تعذر الربط</title></head>
<body style="font-family:Segoe UI,Tahoma,sans-serif;background:#0B1324;color:#fff;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;">
  <div style="background:#111C33;border:2px solid #EF4444;border-radius:18px;padding:30px;text-align:center;max-width:440px;">
    <h2 style="color:#F87171;margin-top:0;">❌ لم تكتمل عملية تسجيل الدخول</h2>
    <p style="color:#CBD5E1;font-size:14px;">${authError ?? 'تم إلغاء العملية من المتصفح.'}</p>
  </div>
</body>
</html>''');
    }
    await request.response.close();
    await server.close(force: true);
    server = null;

    if (code == null || code.isEmpty) {
      return (
        token: null,
        refreshToken: null,
        error: authError ?? 'تم إلغاء تسجيل الدخول من المتصفح.'
      );
    }

    final tokenBody = <String, String>{
      'client_id': activeId.trim(),
      'code': code,
      'code_verifier': codeVerifier,
      'grant_type': 'authorization_code',
      'redirect_uri': redirectUri,
    };
    if (clientSecret.trim().isNotEmpty) {
      tokenBody['client_secret'] = clientSecret.trim();
    }

    final tokenRes = await http.post(
      Uri.parse('https://oauth2.googleapis.com/token'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: tokenBody,
    );

    final tokenData = jsonDecode(tokenRes.body);
    if (tokenRes.statusCode == 200 && tokenData['access_token'] != null) {
      return (
        token: tokenData['access_token'].toString(),
        refreshToken: tokenData['refresh_token']?.toString(),
        error: null,
      );
    }

    final errDesc = tokenData['error_description']?.toString() ??
        tokenData['error']?.toString() ??
        'تعذر استبدال رمز المصادقة بتوكن Google.';
    return (token: null, refreshToken: null, error: errDesc);
  } on TimeoutException {
    await server?.close(force: true);
    return (
      token: null,
      refreshToken: null,
      error: 'انتهت مهلة تسجيل الدخول في المتصفح (3 دقائق).'
    );
  } catch (e) {
    await server?.close(force: true);
    return (
      token: null,
      refreshToken: null,
      error: 'تعذر إتمام مصادقة Google على سطح المكتب: $e'
    );
  }
}

/// تجديد Access Token تلقائياً في الخلفية باستخدام Refresh Token دون تدخل المستخدم
Future<String?> refreshDesktopAccessToken({
  required String clientId,
  String clientSecret = '',
  required String refreshToken,
}) async {
  if (clientId.trim().isEmpty || refreshToken.trim().isEmpty) return null;
  try {
    final body = <String, String>{
      'client_id': clientId.trim(),
      'refresh_token': refreshToken.trim(),
      'grant_type': 'refresh_token',
    };
    if (clientSecret.trim().isNotEmpty) {
      body['client_secret'] = clientSecret.trim();
    }
    final res = await http.post(
      Uri.parse('https://oauth2.googleapis.com/token'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: body,
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      return data['access_token']?.toString();
    }
  } catch (_) {}
  return null;
}

String _generateCodeVerifier() {
  const chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
  final rng = Random.secure();
  return List.generate(64, (_) => chars[rng.nextInt(chars.length)]).join();
}

String _computeS256Challenge(String verifier) {
  final digest = _sha256Bytes(utf8.encode(verifier));
  return base64UrlEncode(digest).replaceAll('=', '');
}

Uint8List _sha256Bytes(List<int> input) {
  const k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
  ];

  int rotr(int x, int n) =>
      ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

  final bitLen = input.length * 8;
  final padLen = ((input.length + 8) ~/ 64 + 1) * 64;
  final padded = Uint8List(padLen);
  padded.setRange(0, input.length, input);
  padded[input.length] = 0x80;

  final bd = ByteData.sublistView(padded);
  bd.setUint32(padLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff, Endian.big);
  bd.setUint32(padLen - 4, bitLen & 0xffffffff, Endian.big);

  final h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
  ];

  final w = Uint32List(64);
  for (int offset = 0; offset < padLen; offset += 64) {
    for (int i = 0; i < 16; i++) {
      w[i] = bd.getUint32(offset + i * 4, Endian.big);
    }
    for (int i = 16; i < 64; i++) {
      final s0 =
          rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 =
          rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }

    int a = h[0], b = h[1], c = h[2], d = h[3];
    int e = h[4], f = h[5], g = h[6], hh = h[7];

    for (int i = 0; i < 64; i++) {
      final S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (hh + S1 + ch + k[i] + w[i]) & 0xffffffff;
      final S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (S0 + maj) & 0xffffffff;

      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }

  final out = ByteData(32);
  for (int i = 0; i < 8; i++) {
    out.setUint32(i * 4, h[i], Endian.big);
  }
  return out.buffer.asUint8List();
}