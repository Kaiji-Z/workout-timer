import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_timer/core/service_locator.dart';
import 'package:workout_timer/l10n/app_localizations.dart';
import 'package:workout_timer/providers/plan_provider.dart';
import 'package:workout_timer/providers/training_progress_provider.dart';
import 'package:workout_timer/providers/training_provider.dart';
import 'package:workout_timer/services/notification_service.dart';
import 'package:workout_timer/theme/theme_provider.dart';
import 'package:workout_timer/widgets/training_widget.dart';

/// 通知权限的申请时机（应用商店上架要求：权限须在用户触发对应功能时申请，
/// 不得在启动阶段或同意隐私政策前申请）。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ServiceLocator.setup();
  });

  testWidgets('点「开始运动」：先申请通知权限，权限流程结束后才开始计时', (tester) async {
    final spy = _SpyNotificationService();
    final training = TrainingProvider(notificationService: spy);
    // 计时开始后 provider 挂着周期计时器，用例结束必须释放（.value 注入不会代劳）。
    addTearDown(training.dispose);
    await _pumpTraining(tester, training);

    await tester.tap(find.text('开始运动'));
    // tap 手势在下一次 pump 才派发。
    await tester.pump();

    expect(spy.permissionRequests, 1);
    expect(training.isIdle, isTrue, reason: '权限流程未结束前不应开始计时');

    spy.permissionGate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(training.isExercising, isTrue);
    // 结束计时器，避免 flutter_test 在 teardown 前报残留 Timer。
    training.resetWorkout();
  });

  testWidgets('用户拒绝通知权限不影响开始计时', (tester) async {
    final spy = _SpyNotificationService()..permissionGate.complete();
    final training = TrainingProvider(notificationService: spy);
    addTearDown(training.dispose);
    await _pumpTraining(tester, training);

    await tester.tap(find.text('开始运动'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(spy.permissionRequests, 1);
    expect(training.isExercising, isTrue);
    training.resetWorkout();
  });
}

Future<void> _pumpTraining(
  WidgetTester tester,
  TrainingProvider training,
) async {
  final themeProvider = ThemeProvider();
  await themeProvider.initialize();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeProvider),
        ChangeNotifierProvider.value(value: training),
        ChangeNotifierProvider(create: (_) => PlanProvider()),
        ChangeNotifierProvider(create: (_) => TrainingProgressProvider()),
      ],
      child: MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: TrainingWidget()),
      ),
    ),
  );
  // 计时环是常驻动画，固定 pump。
  await tester.pump(const Duration(seconds: 1));
}

/// 记录权限申请次数，并可人为挂起权限流程的替身。
class _SpyNotificationService extends NotificationService {
  final Completer<void> permissionGate = Completer<void>();
  int permissionRequests = 0;

  @override
  Future<void> requestPermissions() {
    permissionRequests++;
    return permissionGate.future;
  }
}
