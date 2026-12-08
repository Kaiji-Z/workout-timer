import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 隐私政策一致性护栏（国内应用商店上架要求）。
///
/// 商店审核核对三处隐私政策是否一致：首次启动弹窗、应用内隐私政策、线上
/// 隐私政策链接，并要求逐项说明 APK 申请的每个权限。本护栏把它们钉死：
/// 清单里新增权限而政策没写、正文缺开发者主体/用户权利、链接不指向线上
/// 政策页，都会在这里失败。
void main() {
  final zh = _loadArb('lib/l10n/app_zh.arb');
  final en = _loadArb('lib/l10n/app_en.arb');
  final manifest = File(
    'android/app/src/main/AndroidManifest.xml',
  ).readAsStringSync();

  /// 清单权限 → 应用内隐私政策里说明它的文案键。
  const coveredBy = <String, String>{
    'android.permission.POST_NOTIFICATIONS': 'settingsPrivacyPermNotifications',
    'android.permission.VIBRATE': 'settingsPrivacyPermVibration',
    'android.permission.FOREGROUND_SERVICE':
        'settingsPrivacyPermForegroundService',
    'android.permission.FOREGROUND_SERVICE_SPECIAL_USE':
        'settingsPrivacyPermForegroundService',
    'android.permission.INTERNET': 'settingsPrivacyPermNetwork',
    'android.permission.RECEIVE_BOOT_COMPLETED': 'settingsPrivacyPermBoot',
    'android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS':
        'settingsPrivacyPermBatteryExempt',
  };

  Set<String> declaredPermissions() => RegExp(
    r'uses-permission\s+android:name="([^"]+)"',
  ).allMatches(manifest).map((m) => m.group(1)!).toSet();

  test('应用内隐私政策逐项说明清单里声明的每个权限', () {
    final declared = declaredPermissions();
    expect(declared, isNotEmpty);

    for (final permission in declared) {
      final key = coveredBy[permission];
      expect(key, isNotNull, reason: '清单新增了权限 $permission，应用内隐私政策尚未说明');
      expect(zh[key], isA<String>(), reason: 'zh 缺文案键 $key');
      expect(en[key], isA<String>(), reason: 'en 缺文案键 $key');
    }

    // 反向：说明里不能留着清单已删除的权限（政策不得多于实际申请）。
    expect(coveredBy.keys.toSet().difference(declared), isEmpty);
  });

  test('应用内隐私政策含商店要求的内容：开发者主体、联系方式、用户权利、生效日期', () {
    const requiredKeys = [
      'privacyPolicyDataCollectionBody',
      'privacyPolicyChildrenBody',
      'privacyPolicyExportBody',
      'privacyPolicyRightsBody',
      'privacyPolicyDeveloperBody',
      'privacyPolicyChangesBody',
      'privacyPolicyEffectiveDate',
    ];
    for (final key in requiredKeys) {
      expect(zh[key], isA<String>(), reason: 'zh 缺 $key');
      expect(en[key], isA<String>(), reason: 'en 缺 $key');
    }

    final developer = zh['privacyPolicyDeveloperBody'] as String;
    expect(developer, contains('深圳市露凯文化传播有限公司'));
    expect(developer, contains('lookatmedia@163.com'));

    final rights = zh['privacyPolicyRightsBody'] as String;
    expect(rights, contains('撤回同意'));
    expect(rights, contains('导出'));
    expect(rights, contains('删除'));
    // 人工处理的请求须声明承诺时限（监管口径：不超过 15 个工作日）。
    expect(rights, contains('15 个工作日'));
  });

  test('线上隐私政策与应用内说明一致：主体、邮箱、全部权限', () {
    final html = File('docs/privacy_policy.html').readAsStringSync();

    expect(html, contains('深圳市露凯文化传播有限公司'));
    expect(html, contains('lookatmedia@163.com'));
    for (final permission in declaredPermissions()) {
      expect(html, contains(permission.split('.').last));
    }
  });

  test('线上隐私政策与应用内全文逐段同一措辞', () {
    // OPPO 等商店要求「隐私政策网址内容必须与 APP 内政策完全一致」，
    // 审核会逐段比对。这里要求应用内每一段正文原样出现在线上页面里。
    final html = File('docs/privacy_policy.html').readAsStringSync();

    final paragraphs = <String>[
      zh['settingsPrivacyHeadline'] as String,
      zh['privacyPolicyDataCollectionBody'] as String,
      zh['settingsPrivacyDataStorageBody'] as String,
      zh['settingsPrivacyPermNotifications'] as String,
      zh['settingsPrivacyPermVibration'] as String,
      zh['settingsPrivacyPermForegroundService'] as String,
      zh['settingsPrivacyPermNetwork'] as String,
      zh['settingsPrivacyPermBoot'] as String,
      zh['settingsPrivacyPermBatteryExempt'] as String,
      zh['settingsPrivacyThirdPartyBody'] as String,
      zh['privacyPolicyChildrenBody'] as String,
      zh['privacyPolicyExportBody'] as String,
      zh['privacyPolicyRightsBody'] as String,
      zh['privacyPolicyChangesBody'] as String,
    ];
    for (final paragraph in paragraphs) {
      // 应用内权限条目带「• 」项目符号，线上页面用 <li>，比对时去掉。
      final text = paragraph.replaceFirst(RegExp(r'^• '), '');
      expect(html, contains(text), reason: '线上隐私政策缺少应用内的这一段（措辞必须逐字一致）：$text');
    }

    // 开发者信息三行分别比对。
    final developer = (zh['privacyPolicyDeveloperBody'] as String).split('\n');
    expect(developer, hasLength(3));
    for (final line in developer) {
      expect(html, contains(line.split('：').last));
    }

    // 生效日期与版本号两边同步。
    expect(html, contains(zh['privacyPolicyEffectiveDate'] as String));
  });

  test('应用内隐私政策链接直指线上政策页', () {
    const url = 'https://kaiji-z.github.io/workout-timer/privacy-policy.html';
    expect(zh['settingsPrivacyFullPolicy'], contains(url));
    expect(en['settingsPrivacyFullPolicy'], contains(url));
  });

  test('通知权限不在启动阶段申请', () {
    // 商店禁止在用户同意隐私政策前申请权限；启动阶段只允许初始化渠道。
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, isNot(contains('requestPermissions(')));
  });
}

Map<String, dynamic> _loadArb(String path) {
  return json.decode(File(path).readAsStringSync()) as Map<String, dynamic>;
}
