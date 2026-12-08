import 'package:shared_preferences/shared_preferences.dart';

/// 隐私政策同意状态持久化与相关常量。
///
/// 首次启动门禁由 [isAccepted] 驱动：未同意前先弹隐私政策弹窗，同意后
/// 写入 [prefsKey]；用户在设置页撤回同意时由 [withdraw] 清除标记，
/// 应用重新征求同意且不删除任何本地训练数据。
class PrivacyConsent {
  PrivacyConsent._();

  static const String prefsKey = 'privacy_policy_accepted';
  static const String privacyPolicyUrl =
      'https://kaiji-z.github.io/workout-timer/privacy-policy.html';
  static const String developerContactEmail = 'lookatmedia@163.com';

  static Future<bool> isAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(prefsKey) ?? false;
  }

  static Future<void> accept() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefsKey, true);
  }

  static Future<void> withdraw() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(prefsKey);
  }
}
