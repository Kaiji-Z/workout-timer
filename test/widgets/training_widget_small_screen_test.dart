import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workout_timer/core/service_locator.dart';
import 'package:workout_timer/l10n/app_localizations.dart';
import 'package:workout_timer/models/muscle_group.dart';
import 'package:workout_timer/models/workout_plan.dart';
import 'package:workout_timer/providers/plan_provider.dart';
import 'package:workout_timer/providers/training_progress_provider.dart';
import 'package:workout_timer/providers/training_provider.dart';
import 'package:workout_timer/services/database_helper.dart';
import 'package:workout_timer/theme/theme_provider.dart';
import 'package:workout_timer/widgets/animated_timer_widget.dart';
import 'package:workout_timer/widgets/glass_widgets.dart';
import 'package:workout_timer/widgets/training_widget.dart';

/// 矮屏适配：计时环尺寸原本只按屏宽算（屏宽 × 0.9），不随可用高度收缩。
/// 在 18:9 等矮屏上外层 Expanded 装不下，环溢出压住下方「今日计划」与
/// 状态徽章（2026-12-09 在 1080×1920 上出商店截图时发现）。
void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.resetForTesting();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ServiceLocator.setup();
  });

  /// 360×640 逻辑像素 + 36 逻辑像素状态栏：典型的小屏 18:9 手机。
  Future<void> useSmallScreen(WidgetTester tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.padding = const FakeViewPadding(top: 108);
    addTearDown(tester.view.reset);
  }

  Future<void> pumpTraining(
    WidgetTester tester, {
    required String planId,
  }) async {
    final themeProvider = ThemeProvider();
    await themeProvider.initialize();
    final planProvider = PlanProvider();
    await planProvider.createPlan(
      WorkoutPlan(
        id: planId,
        name: '推举日',
        targetMuscles: const [PrimaryMuscleGroup.chest],
        exercises: [PlanExercise(exerciseId: 'e1', targetSets: 3, order: 0)],
        createdAt: DateTime(2026, 1, 1),
      ),
    );
    final now = DateTime.now();
    await planProvider.assignPlanToDate(
      planId,
      DateTime(now.year, now.month, now.day),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: themeProvider),
          ChangeNotifierProvider.value(value: planProvider),
          ChangeNotifierProvider(create: (_) => TrainingProvider()),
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

  /// 计时环必须完整落在标题与状态徽章之间，不得压住任何相邻控件。
  ///
  /// 关键是「正方形」这条：环的画笔以盒子宽度为直径画圆，父约束只会把盒子
  /// 高度压扁、宽度不变，所以溢出时控件矩形不越界，圆却上下各冒出一截——
  /// 只比较矩形位置会漏判。
  void expectRingFits(WidgetTester tester) {
    final ring = tester.getRect(find.byType(AnimatedTimerDisplay));
    final title = tester.getRect(find.text('训练计时器'));
    final badge = tester.getRect(find.byType(StatusBadge));

    expect(
      ring.height,
      greaterThanOrEqualTo(ring.width - 0.5),
      reason:
          '计时环被压扁：绘制直径 ${ring.width} 超过可用高度 ${ring.height}，'
          '圆上下溢出压住相邻控件',
    );
    expect(ring.top, greaterThanOrEqualTo(title.bottom), reason: '计时环上沿压住了标题');
    expect(
      ring.bottom,
      lessThanOrEqualTo(badge.top),
      reason: '计时环下沿压住了下方控件（环高 ${ring.height}）',
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('矮屏空闲态：计时环不压住今日计划与状态徽章', (tester) async {
    await useSmallScreen(tester);
    await pumpTraining(tester, planId: 'plan-small-screen-idle');

    expect(find.textContaining('今日计划'), findsOneWidget);
    final chip = tester.getRect(find.textContaining('今日计划'));
    final ring = tester.getRect(find.byType(AnimatedTimerDisplay));
    expect(ring.bottom, lessThanOrEqualTo(chip.top), reason: '计时环下沿压住了今日计划');
    expectRingFits(tester);
  });

  testWidgets('矮屏计划模式：计时环不压住进度行与状态徽章', (tester) async {
    await useSmallScreen(tester);
    await pumpTraining(tester, planId: 'plan-small-screen-plan-mode');

    // 一键载入今日计划 → 进入计划模式（顶部多出紧凑进度行，可用高度更小）。
    await tester.tap(find.textContaining('今日计划'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final progress = tester
        .element(find.byType(TrainingWidget))
        .read<TrainingProgressProvider>();
    expect(progress.isPlanMode, isTrue);
    expectRingFits(tester);
  });
}
