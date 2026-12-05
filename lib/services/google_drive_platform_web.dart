// lib/services/google_drive_platform_web.dart
import 'dart:async';
import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

void openExternalUrl(String uri) {
  html.window.open(uri, '_blank');
}

String readMetaClientId() {
  final metaElement =
      html.document.querySelector('meta[name="google-signin-client_id"]');
  final metaVal = metaElement?.getAttribute('content') ?? '';
  if (metaVal.isNotEmpty && !metaVal.contains('ضع_هنا')) {
    return metaVal.trim();
  }
  return '';
}

Future<({String? token, String? refreshToken, String? error})>
    requestGoogleOAuthSession(
  String activeId, {
  String clientSecret = '',
}) async {
  final res = await requestWebAccessToken(activeId);
  return (token: res.token, refreshToken: null, error: res.error);
}

Future<String?> refreshDesktopAccessToken({
  required String clientId,
  String clientSecret = '',
  required String refreshToken,
}) async =>
    null;

Future<({String? token, String? error})> requestWebAccessToken(
    String activeId) async {
  ensureWebHelperInjected();

  final completer = Completer<({String? token, String? error})>();
  StreamSubscription? sub;

  // الاستماع لنتيجة تسجيل الدخول عبر أحداث DOM الرسمية
  sub = html.window.on['arish_gdrive_result'].listen((html.Event event) {
    if (event is html.CustomEvent) {
      sub?.cancel();
      try {
        final detailStr = event.detail?.toString() ?? '{}';
        final data = jsonDecode(detailStr);
        if (data['success'] == true) {
          completer.complete((token: data['token']?.toString(), error: null));
        } else {
          completer.complete((
            token: null,
            error: data['error']?.toString() ??
                'تعذر الحصول على توكن المصادقة من Google'
          ));
        }
      } catch (e) {
        completer.complete((token: null, error: e.toString()));
      }
    }
  });

  try {
    html.window.dispatchEvent(
        html.CustomEvent('arish_request_token', detail: activeId));
  } catch (e) {
    sub.cancel();
    completer.complete((token: null, error: e.toString()));
  }

  return completer.future.timeout(
    const Duration(minutes: 2),
    onTimeout: () {
      sub?.cancel();
      return (
        token: null,
        error:
            'انتهت مهلة تسجيل الدخول. إذا تم حظر النافذة المنبثقة من المتصفح (Pop-up Blocked)، يرجى السماح بها.'
      );
    },
  );
}

/// ضمان حقن كود الـ JavaScript تلقائياً ليعمل في أي وقت
void ensureWebHelperInjected() {
  try {
    if (html.document.getElementById('arish-gdrive-helper') != null) return;

    final script = html.ScriptElement()
      ..id = 'arish-gdrive-helper'
      ..innerHtml = '''
        window.addEventListener('arish_request_token', function(event) {
          try {
            var clientId = event.detail;
            if (!clientId || clientId.trim() === '' || clientId.indexOf('ضع_هنا') !== -1) {
              window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                detail: JSON.stringify({ success: false, error: 'يرجى إدخال معرف العميل (Google Client ID) من Google Cloud Console أولاً.' })
              }));
              return;
            }
            function launchClient() {
              if (!window.google || !window.google.accounts || !window.google.accounts.oauth2) {
                window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                  detail: JSON.stringify({ success: false, error: 'لم يتم تحميل مكتبة Google بعد، يرجى التأكد من الاتصال بالإنترنت.' })
                }));
                return;
              }
              var client = window.google.accounts.oauth2.initTokenClient({
                client_id: clientId.trim(),
                scope: 'https://www.googleapis.com/auth/drive.file https://www.googleapis.com/auth/userinfo.email https://www.googleapis.com/auth/userinfo.profile',
                callback: function(resp) {
                  if (resp && resp.access_token) {
                    window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                      detail: JSON.stringify({ success: true, token: resp.access_token })
                    }));
                  } else {
                    window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                      detail: JSON.stringify({ success: false, error: (resp && resp.error_description) ? resp.error_description : 'خطأ في المصادقة' })
                    }));
                  }
                },
                error_callback: function(err) {
                  window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
                    detail: JSON.stringify({ success: false, error: err ? (err.message || 'تم إلغاء النافذة') : 'تم إلغاء النافذة' })
                  }));
                }
              });
              client.requestAccessToken({prompt: 'consent'});
            }
            if (!window.google || !window.google.accounts) {
              var gis = document.createElement('script');
              gis.src = 'https://accounts.google.com/gsi/client';
              gis.onload = launchClient;
              document.head.appendChild(gis);
            } else {
              launchClient();
            }
          } catch(e) {
            window.dispatchEvent(new CustomEvent('arish_gdrive_result', {
              detail: JSON.stringify({ success: false, error: e.toString() })
            }));
          }
        });
      ''';
    html.document.head?.append(script);
  } catch (_) {}
}