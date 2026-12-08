import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_timer/l10n/app_localizations.dart';
import 'package:workout_timer/models/exercise.dart';
import 'package:workout_timer/models/muscle_group.dart';
import 'package:workout_timer/theme/theme_provider.dart';
import 'package:workout_timer/widgets/exercise_detail_sheet.dart';

/// 断网降级回归（应用商店单机声明）：
///
/// 唯一联网行为是按需加载开源动作示范图；断网或图源不可达时，动作详情页
/// 须回退到占位图标，动作名与说明照常可读，不抛未捕获异常。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('动作示范图加载失败时回退占位图标，不崩溃且详情可读', (tester) async {
    final themeProvider = ThemeProvider();
    await themeProvider.initialize();

    final exercise = Exercise(
      id: 'offline_bench_press',
      name: '杠铃卧推',
      nameEn: 'Barbell Bench Press',
      primaryMuscle: PrimaryMuscleGroup.chest,
      secondaryMuscles: const [SecondaryMuscleGroup.triceps],
      equipment: 'barbell',
      level: 'intermediate',
      imageUrl: 'https://invalid.example.test/exercises/bench/0.jpg',
      recommendation: const ExerciseRecommendation(
        recommendedSets: 4,
        minReps: 8,
        maxReps: 12,
        restSeconds: 90,
      ),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: themeProvider,
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ExerciseDetailSheet(
              exercise: exercise,
              isSelected: false,
              onToggle: () {},
              readOnly: true,
            ),
          ),
        ),
      ),
    );

    // flutter_test 默认屏蔽真实网络请求并立刻返回失败；给几帧让 errorWidget 落盘。
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(tester.takeException(), isNull);
    expect(find.text('杠铃卧推'), findsOneWidget);
    expect(find.byIcon(Icons.fitness_center), findsWidgets);
  });
}
