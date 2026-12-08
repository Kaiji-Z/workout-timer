import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workout_timer/core/service_locator.dart';
import 'package:workout_timer/l10n/app_localizations.dart';
import 'package:workout_timer/main.dart';
import 'package:workout_timer/providers/locale_provider.dart';
import 'package:workout_timer/providers/plan_provider.dart';
import 'package:workout_timer/providers/record_provider.dart';
import 'package:workout_timer/providers/training_progress_provider.dart';
import 'package:workout_timer/providers/training_provider.dart';
import 'package:workout_timer/screens/onboarding_screen.dart';
import 'package:workout_timer/services/database_helper.dart';
import 'package:workout_timer/theme/theme_provider.dart';

/// 首次启动隐私政策同意门禁（国内应用商店上架要求）。
///
/// 未同意时先弹隐私政策，遮罩与系统返回都关不掉；「同意」后才进入引导页；
/// 「不同意」请求退出应用；已同意后不再弹；设置页的隐私政策可撤回同意。
void main() {
  // 同意标记的存储键，与实现保持一致。
  const consentKey = 'privacy_policy_accepted';

  final agreeButton = find.byKey(const Key('privacy-consent-agree'));
  final declineButton = find.byKey(const Key('privacy-consent-decline'));
  final policyLink = find.byKey(const Key('privacy-policy-link'));
  final withdrawButton = find.byKey(const Key('privacy-withdraw'));

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTesting();
  });

  // MainNavigation 完整 harness，与引导页测试同构：不调 loadPlans/loadRecords
  // （会触发 ExerciseService 资产加载，在 flutter_tester 中会挂死）。
  Future<void> pumpApp(
    WidgetTester tester, {
    Map<String, bool> prefs = const {},
  }) async {
    // SharedPreferences 实例跨用例缓存，setMockInitialValues 不刷新它：
    // 先清掉两个首启标记，再按用例需要写回。
    final sp = await SharedPreferences.getInstance();
    await sp.remove(consentKey);
    await sp.remove('onboarding_done');
    for (final entry in prefs.entries) {
      await sp.setBool(entry.key, entry.value);
    }
    ServiceLocator.setup();
    final themeProvider = ThemeProvider();
    await themeProvider.initialize();
    final localeProvider = LocaleProvider();
    await localeProvider.initialize();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: themeProvider),
          ChangeNotifierProvider.value(value: localeProvider),
          ChangeNotifierProvider(create: (_) => TrainingProvider()),
          ChangeNotifierProvider(create: (_) => PlanProvider()),
          ChangeNotifierProvider(create: (_) => RecordProvider()),
          ChangeNotifierProvider(create: (_) => TrainingProgressProvider()),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MainNavigation(key: MainNavigation.globalKey),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpFrames(WidgetTester tester, {int count = 6}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<bool?> storedConsent() async =>
      (await SharedPreferences.getInstance()).getBool(consentKey);

  // 系统返回键，与框架自带 navigator_utils.simulateSystemBack 同构。
  Future<void> systemBack(WidgetTester tester) {
    return tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMessageCodec().encodeMessage(<String, dynamic>{
        'method': 'popRoute',
      }),
      (ByteData? _) {},
    );
  }

  testWidgets('未同意时先弹隐私政策，引导页不出现', (tester) async {
    await pumpApp(tester);

    expect(agreeButton, findsOneWidget);
    expect(declineButton, findsOneWidget);
    // 按钮必须是明确的同意/不同意表述，不能是「好的」「我知道了」。
    expect(
      find.descendant(of: agreeButton, matching: find.text('同意')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: declineButton, matching: find.text('不同意')),
      findsOneWidget,
    );
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(await storedConsent(), isNot(isTrue));
  });

  testWidgets('点遮罩与系统返回都关不掉隐私弹窗', (tester) async {
    await pumpApp(tester);

    await tester.tapAt(const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 400));
    expect(agreeButton, findsOneWidget);

    await systemBack(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(agreeButton, findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('点「同意」写入同意标记并进入引导页', (tester) async {
    await pumpApp(tester);

    await tester.tap(agreeButton);
    await tester.pump();
    await pumpFrames(tester);

    expect(await storedConsent(), isTrue);
    expect(agreeButton, findsNothing);
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('点「不同意」不写入标记并请求退出应用', (tester) async {
    final platformCalls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        platformCalls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await pumpApp(tester);

    await tester.tap(declineButton);
    await tester.pump();
    await pumpFrames(tester);

    expect(
      platformCalls.where((c) => c.method == 'SystemNavigator.pop'),
      hasLength(1),
    );
    expect(await storedConsent(), isNot(isTrue));
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('弹窗内可打开隐私政策全文，应用内直接可读', (tester) async {
    await pumpApp(tester);

    await tester.tap(policyLink);
    await tester.pump();
    await pumpFrames(tester);

    // 商店要求的内容：开发者主体、联系方式、全部权限、用户权利、生效日期。
    expect(find.textContaining('深圳市露凯文化传播有限公司'), findsWidgets);
    expect(find.textContaining('lookatmedia@163.com'), findsWidgets);
    expect(find.textContaining('开机启动'), findsOneWidget);
    expect(find.textContaining('撤回同意'), findsOneWidget);
    expect(find.textContaining('生效日期'), findsOneWidget);
    // 尚未同意，没有可撤回的东西。
    expect(withdrawButton, findsNothing);

    // 返回后仍停在隐私弹窗，不能借此绕过同意。
    // 中文 locale 下 BackButton tooltip 是「返回」，不能用硬编码 'Back' 的 pageBack()。
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await pumpFrames(tester);
    expect(agreeButton, findsOneWidget);
    expect(await storedConsent(), isNot(isTrue));
  });

  testWidgets('已同意后启动不再弹隐私政策', (tester) async {
    await pumpApp(tester, prefs: {consentKey: true, 'onboarding_done': true});

    expect(agreeButton, findsNothing);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('设置页隐私政策可撤回同意，撤回后重新弹出隐私弹窗', (tester) async {
    await pumpApp(tester, prefs: {consentKey: true, 'onboarding_done': true});
    expect(agreeButton, findsNothing);

    MainNavigation.switchToTab(4);
    await pumpFrames(tester);
    await tester.ensureVisible(find.text('隐私政策'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('隐私政策'));
    await tester.pump();
    await pumpFrames(tester);

    await tester.scrollUntilVisible(
      withdrawButton,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(withdrawButton);
    await tester.pump();
    await pumpFrames(tester);

    await tester.tap(find.text('确认撤回'));
    await tester.pump();
    await pumpFrames(tester);

    expect(await storedConsent(), isNull);
    expect(agreeButton, findsOneWidget);
  });
}
