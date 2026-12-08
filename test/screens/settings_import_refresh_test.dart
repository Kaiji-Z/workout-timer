import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_timer/core/service_locator.dart';
import 'package:workout_timer/l10n/app_localizations.dart';
import 'package:workout_timer/providers/locale_provider.dart';
import 'package:workout_timer/providers/plan_provider.dart';
import 'package:workout_timer/screens/settings_screen.dart';
import 'package:workout_timer/services/data_transfer_service.dart';
import 'package:workout_timer/theme/theme_provider.dart';

/// 导入备份后，内存里镜像数据库的状态必须立即刷新。
///
/// 缺陷（2026-12-09 模拟器走查发现）：设置页「导入数据」只写库，不重载
/// PlanProvider——恢复备份后计划库、日历和「今日计划」要重启应用才出现，
/// 用户会误以为计划没导入成功。历史与统计页进入时会自行重载记录，
/// 所以这里只钉计划。
void main() {
  setUp(() {
    ServiceLocator.setup();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpFrames(WidgetTester tester, [int count = 6]) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpSettings(
    WidgetTester tester, {
    required PlanProvider planProvider,
    required DataTransferService transferService,
  }) async {
    final themeProvider = ThemeProvider();
    await themeProvider.initialize();
    final localeProvider = LocaleProvider();
    await localeProvider.initialize();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: themeProvider),
          ChangeNotifierProvider.value(value: localeProvider),
          ChangeNotifierProvider.value(value: planProvider),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(dataTransferService: transferService),
        ),
      ),
    );
    // _loadSettings 异步加载偏好、版本号与提示音，跑完微任务再操作。
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('导入备份后立即重载计划与日历，无需重启应用', (tester) async {
    final planProvider = _SpyPlanProvider();
    final transfer = _FakeDataTransferService();
    await pumpSettings(
      tester,
      planProvider: planProvider,
      transferService: transfer,
    );

    await tester.scrollUntilVisible(
      find.text('导入数据'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('导入数据'));
    await tester.pump();
    await pumpFrames(tester);

    // 导入对话框里选本地备份 → 二次确认（标题与按钮同为「确认导入」，按按钮定位）。
    await tester.tap(find.byIcon(Icons.restore));
    await tester.pump();
    await pumpFrames(tester);
    await tester.tap(find.widgetWithText(TextButton, '确认导入'));
    await tester.pump();
    await pumpFrames(tester);

    expect(transfer.importedPaths, [
      '/sdcard/Download/workout_timer_backup_x.json',
    ]);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(planProvider.loadPlansCalls, 1, reason: '导入是全量替换库内数据，必须重载计划与日历');
  });

  testWidgets('用户取消导入时不重载计划', (tester) async {
    final planProvider = _SpyPlanProvider();
    final transfer = _FakeDataTransferService();
    await pumpSettings(
      tester,
      planProvider: planProvider,
      transferService: transfer,
    );

    await tester.scrollUntilVisible(
      find.text('导入数据'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('导入数据'));
    await tester.pump();
    await pumpFrames(tester);

    await tester.tap(find.byIcon(Icons.restore));
    await tester.pump();
    await pumpFrames(tester);
    // 二次确认里点「取消」。
    await tester.tap(find.widgetWithText(TextButton, '取消').last);
    await tester.pump();
    await pumpFrames(tester);

    expect(transfer.importedPaths, isEmpty);
    expect(planProvider.loadPlansCalls, 0);
  });
}

/// 只记录 loadPlans 调用次数的替身：真实的 loadPlans 会加载动作库资产，
/// 在 flutter_tester 里会挂死（见 AGENTS.md「No ExerciseService Asset Loading」）。
class _SpyPlanProvider extends PlanProvider {
  int loadPlansCalls = 0;

  @override
  Future<void> loadPlans() async {
    loadPlansCalls++;
  }
}

/// 不碰文件系统与数据库的导入替身。
class _FakeDataTransferService extends DataTransferService {
  final importedPaths = <String>[];

  @override
  Future<List<BackupFileInfo>> discoverLocalBackups() async => [
    BackupFileInfo(
      path: '/sdcard/Download/workout_timer_backup_x.json',
      fileName: 'workout_timer_backup_2026-12-08T09-30-00.json',
      modifiedTime: DateTime(2026, 12, 8, 9, 30),
      sizeBytes: 2048,
    ),
  ];

  @override
  Future<int> importFromFile(String filePath) async {
    importedPaths.add(filePath);
    return 5;
  }
}
