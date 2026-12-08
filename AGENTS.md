# AGENTS.md - WorkoutTimer Flutter App

**Updated:** 2026-11-11（全仓审计轮：修复 v1→v5 迁移 P0、暂停时长计入、Web 导出守卫等，详见 git log）
**Branch:** master

## VERIFICATION PROTOCOL（验证体系）

**开发任何功能或改任何代码前，先读并遵守项目根目录的 `VERIFICATION.md`** ——
它携带本项目的 §8 参数（系统入口、回归基线、flag 设计、验收标准），在本仓库内维护，
不放在全局技能目录。违反其 §7 红线的产出无效。

- **验证状态（2026-11-11 审计轮）**：ACI 审计通过；回归基线 `flutter test` **638 测试全绿**（2026-11-11，含本轮新增 6 个回归：v1→v5 真实迁移路径 ×2、暂停时长排除 ×2、matcher synonym ×2；死代码清理移除 26 个失效用例）+ 4 类护栏（i18n 守卫/设计 token/对比度/arb 一致性）；**端到端已自动化**：`flutter test integration_test/ -d <emulator>`（训练/计划全流程 + 启动冒烟，模拟器 CLI 单命令复现）；**覆盖率门禁已挂 CI**：核心层（providers/services/models）合计 ≥55%（棘轮逐步抬高）。
- **验证欠账（余量，详见 VERIFICATION.md 附录）**：
  - P2：无结构化 trace
  - 已知自动化盲区：OS 级后台保活（厂商 ROM 行为，反向标准 3 只自动化到 lifecycle-resumed 分支层）
- **验收标准**：§8.5 已定稿（happy path + 5 条验收 + 5 条反向）——每个 feat 的回归测试以此为准。
- **DoD 要点**：完成 = 机器可查证（回归测试在集 + 断言通过 + 单命令可复现），"跑起来看着对"不算完成。

## OVERVIEW

Cross-platform Flutter workout rest timer with preset durations (30s/60s/90s/120s), multi-channel notifications, SQLite-backed workout history, AI plan generation, per-set recording, and bodyweight volume tracking. Supports Android, iOS, and Desktop.

**Architecture**: MVVM with Provider (ChangeNotifier), services layer, local SQLite.
**Stack**: Flutter 3.10+ / Dart 3.10.7+ / sqflite + sqflite_common_ffi / provider / flutter_local_notifications / uuid / intl / fuzzy / fl_chart / cached_network_image / flutter_localizations (gen-l10n).
**Design System**: "Flat Vitality" — warm gradients, deep indigo accent (#1A237E), white circular buttons.
**Database**: SQLite v5 with incremental migrations (v1→v2→v3→v4→v5).

---

## COMMANDS

```bash
# Install & Run
flutter pub get                    # Install dependencies
flutter run                        # Run on device/emulator
flutter run -d windows             # Desktop

# Build
flutter build apk --debug          # Debug APK
./build_release.sh                 # Release APK (with --no-tree-shake-icons)
flutter build apk --release --no-tree-shake-icons  # Direct release build

# Install to phone (NEVER uninstall first — always overwrite)
adb install -r build/app/outputs/flutter-apk/app-debug.apk  # Overwrite install (preserves data)
# Do NOT use `flutter install` — it uninstalls first, wiping all user data

# Test
flutter test                                    # Run all unit tests
flutter test test/widget_test.dart              # Run single test file
flutter test test/services/exercise_matcher_service_test.dart  # Run specific test
flutter test test/services/database_migration_test.dart       # DB migration tests
flutter test --name "exact match"               # Run tests matching name
flutter test --reporter expanded                # Verbose output
flutter test integration_test/ -d <emulator>    # Device-level e2e (app_test smoke, training_flow_e2e)
flutter test test/integration/                  # Host-level e2e (ai_plan_import, detailed_recording; no device needed)

# Analyze & Format
flutter analyze                    # Static analysis (all files)
flutter analyze lib/providers/      # Analyze specific directory
dart format lib/ test/             # Format code
dart fix --apply                   # Auto-fix issues

# Clean
flutter clean && flutter pub get   # Clean and reinstall
```

> **CRITICAL**: Always use `--no-tree-shake-icons` for release builds to prevent Material Icons from displaying as garbled text.

### CI
GitHub Actions（4 个 workflow）：
- `android-build.yml`: push/PR master/main — Java 17 → Flutter stable → `flutter pub get` → `flutter test`（含覆盖率门禁 `scripts/check_coverage.dart`，核心层 ≥55%）→ `flutter build apk --debug`
- `ios-build.yml`: push/PR master/main — macOS runner, iOS build verification
- `release.yml`: push `v*` tag — 校验 tag=pubspec → test → release APK（正式签名）→ 自动建 GitHub Release（说明由 `scripts/generate_release_notes.mjs` 生成，见发版规则节）
- `pages.yml`: push master（paths 含 docs/landing/**、docs/screenshots/** 等）— 组装并部署 GitHub Pages 落地页

### Linting
Uses `package:flutter_lints/flutter.yaml`，无自定义 lint 规则（仅 `analyzer.exclude` 排除 build/ 与各平台目录）。

---

## STRUCTURE

```
lib/
├── main.dart                 # Entry point, MultiProvider, bottom nav
├── animations/               # Page transitions and list animations
│   ├── animation_primitives.dart # AnimatedCard, CountUp, Shimmer
│   ├── list_animations.dart
│   └── page_transitions.dart # FadeUpPageRoute (slide-up transition)
├── providers/                   # State providers (ChangeNotifier, MVVM)
│   ├── training_provider.dart # Training mode state machine
│   ├── training_progress_provider.dart # Real-time training tracking
│   ├── plan_provider.dart    # Workout plan CRUD
│   ├── record_provider.dart  # History records
│   └── locale_provider.dart  # Locale state + persistence
├── core/                        # ServiceLocator (dependency injection)
├── l10n/                        # Generated AppLocalizations + arb files
│   └── context_l10n.dart        # Hand-written BuildContext.l10n extension (ONLY l10n `!` site)
├── models/                   # Data models with fromMap/toMap
│   ├── workout_session.dart  # Simple session (sets, rest time)
│   ├── workout_record.dart   # Detailed record (exercises, weights)
│   ├── workout_plan.dart     # Plan template
│   ├── exercise.dart         # Exercise definition (870+ exercises)
│   ├── muscle_group.dart     # Muscle group enums + utilities
│   ├── set_data.dart         # Single set: setNumber, reps, weight
│   ├── user_profile.dart     # AI plan profile: goal, frequency, equipment
│   └── weekly_plan_import.dart # JSON import for weekly plans
├── screens/                  # UI screens (full pages)
│   ├── timer_screen.dart     # Timer wrapper
│   ├── plan_screen.dart      # Workout plans + calendar (detail sheet in widgets/plan_detail_sheet.dart)
│   ├── plan_form_screen.dart # Plan creation/editing (888 lines; step indicator/set item in widgets/plan_form_components.dart)
│   ├── ai_plan_wizard_screen.dart # AI-powered plan generation (1273 lines)
│   ├── ai_analysis_screen.dart    # AI analysis dashboard (1214 lines; shared chrome in widgets/ai_analysis_components.dart)
│   ├── exercise_selection_screen.dart # Exercise picker (938 lines)
│   ├── history_screen.dart   # Workout history list + training history export entry
│   ├── record_detail_screen.dart   # Detailed record view (821 lines)
│   ├── stats_screen.dart     # Statistics dashboard shell (322 lines; sections in widgets/stats_*_section.dart)
│   ├── user_preferences_screen.dart # Training preferences (589 lines)
│   ├── onboarding_screen.dart # First-run 3-page carousel (gated by SharedPreferences `onboarding_done`, pushed from MainNavigation.initState)
│   └── settings_screen.dart  # User preferences (1196 lines; dialogs/cards in widgets/settings_widgets.dart)
├── widgets/                  # Reusable UI components
│   ├── training_widget.dart  # Main training UI
│   ├── animated_timer_widget.dart # Animated timer variant
│   ├── calendar_widget.dart  # Month calendar (LayoutBuilder for exact height)
│   ├── exercise_detail_sheet.dart # Exercise detail sheet + fullscreen image gallery
│   ├── muscle_selector.dart       # Muscle group selection
│   ├── plan_card.dart       # Plan card with swipe actions
│   ├── plan_detail_sheet.dart # Plan detail bottom sheet
│   ├── plan_form_components.dart # Plan form step indicator + exercise-set item
│   ├── training_components.dart # Training compact progress + duration/save-error helpers
│   ├── ai_wizard_components.dart # AI wizard step indicator, questions, prompt step
│   ├── ai_wizard_preview.dart # AI wizard match summary, day cards, candidate sheet
│   ├── ai_analysis_components.dart # AI analysis instructions box, headers, glass card, data row
│   ├── stats_charts.dart    # DensityMetricCard（旧 7 图已退役，见文件头注释）
│   ├── stats_dose_section.dart    # Stats dose (MEV/MRV) section
│   ├── stats_habit_section.dart   # Stats heatmap/frequency section
│   ├── stats_progress_section.dart # Stats e1RM progress section
│   ├── stats_today_card.dart      # Stats today summary card
│   ├── settings_widgets.dart # Settings dialogs, section header, cards, switches
│   ├── duration_picker.dart # Duration selection UI
│   ├── set_record_dialog.dart     # Set recording dialog
│   ├── bulk_exercise_data_dialog.dart # Bulk import dialog
│   ├── fullscreen_image_viewer.dart    # Image viewer
│   ├── glass_widgets.dart    # CircularControlButton, PressableMixin, Flat Vitality UI
│   ├── ui_components.dart    # SheetDragHandle, SectionHeader, EmptyState
│   ├── completed_medal_display.dart   # Completed workout medal
│   └── training_history_export_sheet.dart # Time-range picker for AI export
├── theme/                    # Flat Vitality theme (3 themes: amberGold, coralOrange, skyBlue)
│   ├── app_theme.dart        # Theme data models + ChartPalette (Okabe-Ito)
│   ├── build_context_text_styles.dart # BuildContext text-style extension (ONLY textTheme `!` site)
│   └── theme_provider.dart   # Theme state + persistence
├── services/                 # Database, notifications, repositories
│   ├── database_helper.dart  # SQLite singleton, v5 schema, migrations
│   ├── notification_service.dart # Local notifications
│   ├── notification_sound_service.dart # Notification sound playback
│   ├── exercise_service.dart # Exercise data loading
│   ├── exercise_matcher_service.dart # Fuzzy exercise name matching
│   ├── exercise_favorites_service.dart # Exercise favorites CRUD
│   ├── exercise_history_service.dart # Per-exercise history queries
│   ├── ai_prompt_service.dart # AI plan prompt generation
│   ├── stats_calculator_service.dart # Strength data, volume, 1RM estimation
│   ├── stats_aggregator_service.dart # Stats in-memory aggregation (页面数据源)
│   ├── error_reporter_service.dart # ErrorReporter (SnackBar + log, ErrorSeverity)
│   ├── bodyweight_coefficient_service.dart # Bodyweight exercise volume estimation
│   ├── battery_optimization_service.dart # Battery optimization request (Android)
│   ├── user_preferences_service.dart # Training preferences persistence
│   ├── timer_service.dart    # Android foreground service via MethodChannel
│   ├── data_transfer_service.dart # Data export/import (JSON) + Downloads writer
│   ├── training_history_export_service.dart # Training history Markdown archive for AI agent
│   ├── workout_repository.dart   # Session data
│   ├── plan_repository.dart      # Plan CRUD
│   └── record_repository.dart    # Record CRUD
├── utils/                    # Design tokens, vocabulary
│   ├── dimensions.dart       # AppDimensions: radius tokens (8 levels), screenPadding, nav bar sizes, responsive helpers
│   ├── localized_display.dart  # Localized muscle/equipment display helpers
│   └── color_extension.dart    # Color conveniences
└── （动作静态 JSON 在 assets/data/，不在 lib/ 下）
```

> **死代码清理状态（2026-11-11）**：审计发现并已删除全部零引用死代码
> （7 个文件 + TimerProvider + 仓库统计死链 + 类级死代码，合计 ~4300 行）。
> `utils/localized_display.dart` 仅测试引用、`utils/color_extension.dart`
> 的 withAlpha 与 SDK 同名被遮蔽——保留但低价值，后续可连同测试一起清理。

---

## CODE STYLE

### Naming
- **Classes**: PascalCase (`TimerProvider`, `WorkoutSession`)
- **Methods/Variables**: camelCase (`startTimer`, `remainingSeconds`)
- **Constants**: UPPER_SNAKE_CASE (`MAX_HISTORY_RECORDS`, `tableWorkoutSessions`)
- **Private members**: Prefix with `_` (`_timer`, `_tick()`)
- **Files**: snake_case (`timer_provider.dart`)
- **Widget private classes**: Prefix with `_` (`_PresetChip`, `_CircleControlButton`)

### Import Order
```dart
import 'dart:async';                        // 1. Dart SDK
import 'package:flutter/foundation.dart';   // 2. Flutter SDK
import 'package:provider/provider.dart';    // 3. Third-party packages
import '../services/notification_service.dart';  // 4. Relative imports
```

### Null Safety
```dart
// GOOD - null check before use
if (session != null) {
  await _repository.saveSession(session);
}

// BAD - can crash at runtime
await _repository.saveSession(session!);
```

### Extension Choke-Points (ratified conventions)
Two hand-written extensions own ALL remaining force-unwraps in lib/. Call sites never write `!`:

```dart
// Text styles — lib/theme/build_context_text_styles.dart
// (the ONLY file allowed `textTheme.xxx!`)
Text('hi', style: context.bodyMedium.copyWith(...))

// Localizations — lib/l10n/context_l10n.dart
// (the ONLY file allowed `AppLocalizations.of(context)!`)
Text(context.l10n.someKey)
```

Verify（两条都要返回 0；多行拆开的写法用 `tr` 折叠空白后匹配——
单行 grep 曾被跨行 `Theme.of(context)\n.textTheme\n.labelLarge!` 绕过）：
```bash
grep -rEn '[a-zA-Z0-9_\)\]]!(\.|\[|\)|,|;|\+)' lib --include='*.dart' \
  | grep -v 'build_context_text_styles' | grep -v 'context_l10n' | wc -l
for f in $(find lib -name '*.dart'); do
  tr -d ' \n' < "$f" | grep -oE '(textTheme|AppLocalizations\.of\(context\))\??\.?[a-zA-Z]*!' \
    | grep -q . && echo "$f"; done
```

### State Management
- All providers extend `ChangeNotifier`
- Use `context.read<T>()` for actions (no rebuild)
- Use `context.watch<T>()` or `Consumer<T>` for UI (rebuilds)
- Always cancel timers in `dispose()`:
```dart
@override
void dispose() {
  _timer?.cancel();
  super.dispose();
}
```

### Error Handling
```dart
// GOOD - log and continue/rethrow
try {
  await _repository.saveSession(sets, time);
} catch (e) {
  debugPrint('Error saving session: $e');
  // rethrow; // if caller should handle
}

// DATA-LOSS PATH - surface to user via ErrorReporter (injected via ServiceLocator)
try {
  await _repository.saveRecord(record);
} catch (e, st) {
  _errorReporter.report(e, severity: ErrorSeverity.userWarning,
    stackTrace: st, message: '记录保存失败，请重试');
  rethrow;
}

// NEVER - empty catch
try { ... } catch (e) {}
```

### Dependency Injection
Services are registered in `ServiceLocator.setup()` (called once in `main()`).
Providers resolve them via optional constructor params defaulting to the registry,
so production call sites stay unchanged but tests can inject mocks:
```dart
// Provider - production gets the real service, tests pass a mock
TimerProvider({
  NotificationService? notificationService,
  WorkoutRepository? repository,
  ErrorReporter? errorReporter,
})  : _notificationService =
          notificationService ?? ServiceLocator.get<NotificationService>(),
      ...;

// Test
final provider = TimerProvider(repository: mockRepo);
```
Static facade classes (`TimerService`, `ExerciseService`, `DatabaseHelper`) are
NOT registered — they have no per-instance state and are consumed via static methods.

### Models Pattern
```dart
class WorkoutSession {
  final String id;
  final int sets;
  // ... fields

  Map<String, dynamic> toMap() => {'id': id, 'sets': sets, ...};
  
  factory WorkoutSession.fromMap(Map<String, dynamic> map) =>
      WorkoutSession(id: map['id'], sets: map['sets'], ...);
  
  WorkoutSession copyWith({String? id, int? sets, ...}) =>
      WorkoutSession(id: id ?? this.id, sets: sets ?? this.sets, ...);
}
```

### GridView Height Pattern (CRITICAL)
When using GridView inside SingleChildScrollView, `shrinkWrap: true` miscalculates height. Use LayoutBuilder:
```dart
return LayoutBuilder(
  builder: (context, constraints) {
    final cellWidth = (constraints.maxWidth - spacing * (columns - 1)) / columns;
    final gridHeight = rows * cellWidth + (rows - 1) * mainAxisSpacing;
    
    return SizedBox(
      height: gridHeight,
      child: GridView.count(
        crossAxisCount: columns,
        physics: const NeverScrollableScrollPhysics(),
        children: cells,
      ),
    );
  },
);
```

### Dark Mode Color Handling
Always access colors via `AppThemeData` from `ThemeProvider`, never hardcode:
```dart
// GOOD - theme-aware, works in both modes
final theme = context.watch<ThemeProvider>().currentTheme;
Container(color: theme.surfaceColor);

// BAD - hardcoded, breaks in dark mode
Container(color: Colors.white);
```
Dark mode uses derived colors from light theme via `AppThemeData.dark` getter.

---

## OEM 后台保活 (Background Keep-Alive on Chinese ROMs)

国产 ROM 的"自启动"和"省电/后台耗电"是**两套独立**的设置。仅开自启动无法保证 app 切到后台后继续倒计时——真正决定后台存活的是省电设置。设置页提供两层引导:

1. **标准"后台运行"卡片** → `requestIgnoreBatteryOptimizations()`:标准 Android 电池优化白名单。
2. **"厂商后台管理"卡片** → `requestOemAutoStart()`:打开厂商专属省电页(由 `MainActivity.getOemAutoStartIntents()` 跳转)。

**各厂商后台计时存活的关键设置**(intent 列表在 `MainActivity.kt` 按此优先级排序,省电页面优先、自启动降级):

| 厂商 | 关键设置(决定后台存活) | intent 入口 |
|------|------------------------|------------|
| 华为/荣耀 HarmonyOS | 应用启动管理→关自动管理→勾"允许后台活动" | `StartupNormalAppListActivity` |
| 小米 MIUI/HyperOS | 省电策略→"无限制"(核心);神隐模式白名单(旧版) | `powerkeeper/HiddenAppsContainerManagementActivity` |
| OPPO ColorOS | 关闭"耗电保护"/后台冻结 | `safecenter/StartupAppListActivity` |
| vivo OriginOS | "后台高耗电"→允许(核心);电池白名单 | `AddWhiteListActivity` / `ExcessivePowerManagerActivity` |
| 三星 One UI | 电池→"不受限制"(包名多变) | `lool/BatteryActivity` |
| 魅族 Flyme | 智能休眠白名单 | `SmartBGActivity` |
| 一加 OxygenOS | 电池优化→"不优化" | `ChainLaunchAppListActivity` |

**探测逻辑**:`requestOemAutoStart` 遍历 intent 列表,用 `resolveActivity` 找第一个存在的并打开(try-catch 兜底回退到应用详情页)。修改某厂商跳转目标时,**调整列表顺序即可**,探测逻辑无需动。

**维护提示**:各厂商不同系统版本的 Activity 类名会变。更新时保持"省电/电池页面在前、自启动在后"的优先级,并广撒网(多个已知 ComponentName)让 `resolveActivity` 自动兜底。不要把自启动页排在最前——否则会复现"跳到自启动而非后台耗电"的 bug。

---

## DATABASE

### Schema (v5)
8 tables with foreign keys and indexes:
- `workout_sessions` — Legacy simple session (id, sets, rest_time_ms, created_at)
- `exercises` — Exercise definitions (id, name, name_en, primary_muscle, secondary_muscles, equipment, level, image_url, muscle_image_url, recommended_sets/reps/rest)
- `workout_plans` — Plan templates (id, name, target_muscles, estimated_duration)
- `plan_exercises` — Plan→Exercise join (plan_id, exercise_id, target_sets, custom_sets, exercise_order, unmatched_name)
- `calendar_plans` — Date→Plan scheduling (date, plan_id) with UNIQUE(date, plan_id)
- `workout_records` — Detailed workout records (date, duration_seconds, trained_muscles, plan_id, plan_name, total_sets)
- `record_exercises` — Record→Exercise join (record_id, exercise_id, completed_sets, max_weight, per_set_data)
- `favorite_exercises` — Exercise favorites (exercise_id PK, created_at)

### Migration History
| Version | Changes |
|---------|---------|
| v1 | Initial: `workout_sessions` table only |
| v2 | Added 6 tables: exercises, workout_plans, plan_exercises, calendar_plans, workout_records, record_exercises + indexes |
| v3 | Added `per_set_data TEXT` column to `record_exercises` (JSON-encoded SetData array) |
| v4 | Added `unmatched_name TEXT` column to `plan_exercises` (for unmatched custom exercises) |
| v5 | Added `favorite_exercises` table (exercise_id PK, created_at) for exercise favorites |

### Migration Rules
- All migrations in `database_helper.dart:_onUpgrade()` — sequential `if (oldVersion < N)` blocks
- Always use `ALTER TABLE ADD COLUMN` for additive changes
- `workout_sessions` table preserved across all migrations for backward compatibility
- **历史版本块的建表语句必须复刻当年真实形态**（如 v2 的 record_exercises 无 `per_set_data`，该列由 `<3` 块统一 ALTER 补加）。在历史块里预置后续版本的列会导致跨版本直升时 duplicate column 崩库（2026-11-11 修复的 P0，回归测试：test/services/database_migration_test.dart 的 real-path 组，经 `DatabaseHelper.debugOnUpgrade` 走真实 `_onUpgrade`）

### Web vs Native
- **Web 已摘除（2026-11-11 决策）**：浏览器端 `databaseFactoryFfi` 需要 sqlite3 wasm 支撑而项目从未提供，Web 路径运行时不可用——`web/` 目录与相关声明已删除。`database_helper.dart` 里的 `kIsWeb` 分支保留作为桌面测试的内存库路由（`_useInMemoryForTesting` 同路径），不再代表平台支持
- **Native**: Persistent file via `getDatabasesPath()`
- Both paths use the same schema and migration logic

---

## TESTING

### Test Structure
共 60+ 文件，按层分目录（完整清单以 `find test -name '*_test.dart'` 为准）：
```
test/
├── widget_test.dart          # TrainingWidget smoke
├── core/                     # service_locator
├── helpers/                  # test_fixtures.dart（sampleExercises）、fake_record_repository.dart
├── i18n/                     # no_hardcoded_chinese_test（i18n 守卫）、arb_consistency_test
├── integration/              # ai_plan_import_e2e、detailed_recording_e2e（宿主级，无需设备）
├── models/                   # exercise/set_data/calendar_plan/user_profile/weekly_plan_import/workout_record
├── providers/                # training×3、plan_assign、record_load、locale、training_progress
├── screens/                  # plan/history/settings×2/stats_reload/user_preferences/ai_analysis
├── services/                 # matcher、migration（含 v1→v5 真实路径回归）、stats×2、favorites、
│                             # bodyweight×3、error_reporter、exercise_history、ai_prompt、
│                             # notification_sound、training_history_export、user_preferences
├── theme/                    # design_tokens、compliance_guardrail、contrast
├── utils/                    # contrast_test_util、localized_display
└── widgets/                  # 17 个（training/plan/stats/onboarding/wizard/export sheet 等）

integration_test/             # 设备级（需 -d <emulator>）：app_test 冒烟、training_flow_e2e（3 条验收流）
```

### Critical: sqflite_ffi Initialization
Database tests MUST initialize sqflite_ffi before any DB operations:
```dart
setUpAll(() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
});
```
Without this, tests crash with platform errors on desktop.

### Critical: No ExerciseService Asset Loading in Widget Tests
Never call `PlanProvider.loadPlans()` / `ExerciseService.loadExercises()` in
widget tests — `rootBundle.loadString` on the large exercise DB asset HANGS
flutter_tester (test hits the 10-minute timeout). Seed data via
`createPlan()` + `assignPlanToDate()` instead (they don't touch assets), and
pair with `DatabaseHelper.resetForTesting()` in `setUpAll` to route the DB
through sqflite_ffi in-memory.

### One-time Hints (SharedPreferences flags)
| Key | Meaning |
|-----|---------|
| `privacy_policy_accepted` | First-launch privacy consent gate; cleared by Settings withdraw |
| `onboarding_done` | First-run carousel shown once; set by OnboardingScreen on any exit |
| `plan_selector_opened` | Timer page plan-icon badge hidden after user opens the plan selector once |

### Test Fixtures
`test/helpers/test_fixtures.dart` exports `sampleExercises` — a `List<Exercise>` with bilingual names and full muscle group data. Used by matcher tests and AI prompt tests.

### Widget Testing Pattern
```dart
await tester.pumpWidget(MultiProvider(
  providers: [
    ChangeNotifierProvider(create: (_) => TimerProvider()),
    ChangeNotifierProvider.value(value: trainingProvider),
  ],
  child: const MaterialApp(home: TrainingWidget()),
));
await tester.pump(const Duration(seconds: 1));  // For animations
expect(find.text('开始运动'), findsOneWidget);
```

---

## DESIGN SYSTEM (Flat Vitality)

### Color Usage
| Element | Light Mode | Dark Mode |
|---------|------------|-----------|
| Background | Warm gradient (primary → secondary) | Darkened gradient (preserves hue) |
| Accent/Interactive | Deep indigo (#1A237E) | Same accent |
| Progress Ring | `accentColor`, 10px stroke | Same |
| Buttons | White circular with accent icons | Dark surface circular |
| Cards/Surfaces | White (#FFFFFF) | #2A2A3C |
| Base surface | #FFFFFF | #1E1E2E |
| Text (primary) | #212121 | #E8E8E8 |
| Text (secondary) | #757575 | #9E9E9E |
| Active indicators | `accentColor.withValues(alpha: 0.15)` | Same |
| Borders | `accentColor.withValues(alpha: 0.3-0.4)` | Same |
| Error | #E53935 | #EF5350 |
| Success | #4CAF50 | #66BB6A |
| Error background | #F5E6E6 | #3E2723 |
| Divider | #E0E0E0 | #3A3A4A |

### Fonts
- Display: `.SF Pro Display` (system font)
- Body: `.SF Pro Text` (system font)
- Timer: `Rajdhani` (custom font, bundled in `fonts/`)

### Navigation Bar
- Floating design with `extendBody: true`
- 5 buttons: Plan, History, Timer (center), Stats, Settings
- Center timer button: 70x70 circle, gradient, aligned at bottom
- Nav bar: 4-corner radius (25px), white background

### Custom Widgets
- `CircularControlButton` — 56px white circle with shadow, PressableMixin for scale animation
- `FadeUpPageRoute` — slide-up page transition used across all navigation

---

## KEY LOCATIONS

| Task | Location |
|------|----------|
| Preset rest durations | `widgets/duration_picker.dart` (`[30, 60, 90, 120]` 预设) |
| Training states | `providers/training_provider.dart` (`TrainingState` enum) |
| 暂停时长排除 | `training_provider.dart`（`_absorbPauseIntoSessionStart`，resume/endWorkout 两路径） |
| DB schema + migrations | `services/database_helper.dart` (`_onCreate()`, `_onUpgrade()`) |
| Theme definitions | `theme/app_theme.dart` |
| Dark theme getter | `theme/app_theme.dart:111` 起（`AppThemeData.dark`） |
| Dark mode toggle | `theme/theme_provider.dart` (`isDarkMode`, `setDarkMode()`) |
| Dark mode UI | `screens/settings_screen.dart` ("深色模式" switch) |
| Exercise data loading | `services/exercise_service.dart` |
| Exercise fuzzy matching | `services/exercise_matcher_service.dart` |
| AI prompt generation | `services/ai_prompt_service.dart` |
| **Dependency injection** | `core/service_locator.dart` (`ServiceLocator.setup/get`) |
| Stats aggregation | `services/stats_aggregator_service.dart` |
| Error reporting | `services/error_reporter_service.dart` (`ErrorSeverity.userWarning`) |
| Localization | `lib/l10n/` (arb + generated `AppLocalizations`) |
| Stats / 1RM calculation | `services/stats_calculator_service.dart` |
| Bodyweight volume coeff | `services/bodyweight_coefficient_service.dart` |
| Exercise favorites | `services/exercise_favorites_service.dart` |
| Exercise history queries | `services/exercise_history_service.dart` |
| Battery optimization | `services/battery_optimization_service.dart` |
| Data export/import | `services/data_transfer_service.dart` |
| **Training history export (for AI agent)** | `services/training_history_export_service.dart` + `widgets/training_history_export_sheet.dart` — produces single-file Markdown (narrative + embedded JSON) of every session/exercise/set in a time range, written to Downloads + shared. Entry: History screen AppBar. |
| User preferences | `services/user_preferences_service.dart` |
| Bottom navigation | `main.dart` (`MainNavigation` widget) |
| AI plan wizard | `screens/ai_plan_wizard_screen.dart` |
| AI analysis dashboard | `screens/ai_analysis_screen.dart` |
| First-run onboarding | `screens/onboarding_screen.dart` (pushed from `main.dart` MainNavigation) |
| Plan-mode confirm helper | `widgets/training_components.dart` (`confirmSwitchPlanWhileActive`) |
| Exercise selection | `screens/exercise_selection_screen.dart` |
| Plan form | `screens/plan_form_screen.dart` |
| Record detail | `screens/record_detail_screen.dart` |
| User preferences screen | `screens/user_preferences_screen.dart` |
| Calendar widget | `widgets/calendar_widget.dart` |
| Glass/circular buttons | `widgets/glass_widgets.dart` |
| Dimensions/spacing | `utils/dimensions.dart` (`AppDimensions`) |
| Shared test fixtures | `test/helpers/test_fixtures.dart` |

---

## PLATFORM GUARDS

Use `kIsWeb` for platform-specific features:
```dart
if (!kIsWeb) {
  TimerService.startService();
  _notificationService.showNotification();
}
```

Web 平台已摘除（见 DATABASE 节）；`kIsWeb` 守卫保留为桌面测试路由与防御性代码。

---

## GIT REMOTES & 推送规则

**主仓库是 GitHub**(CI 在 GitHub Actions 上跑),Gitee 是国内镜像副仓。

| Remote | URL | 角色 |
|--------|-----|------|
| `origin` | `git@github.com:Kaiji-Z/workout-timer.git` | **主仓库**,跑 CI,默认 push/pull 目标。SSH 通道:`~/.ssh/config` 把 github.com 重定向到 ssh.github.com:443,deploy key `workouttimer_push` 认证,直连不依赖代理(2026-08-26 起) |
| `gitee` | `gitee.com/kaiji1126/workout-timer` | 国内镜像副仓,需显式推送 |

### 推送命令

```bash
git push                 # → GitHub(默认,触发 CI)
git push origin          # → 同上
git push gitee master    # → Gitee(显式,同步镜像)
git pushall              # → 两边都推(见下方 alias)
```

master 的 upstream 已设为 `origin/master`,所以 `git push`/`git pull` 默认走 GitHub。

### 双推 alias(可选,推荐)

```bash
git config alias.pushall '!git push origin && git push gitee'
# 以后 git pushall 一条命令推两边
```

### 踩过的坑(别再踩)

1. **`origin` 曾是 Gitee**:历史上 `origin` 指向 Gitee,导致只 `git push` 不触发 GitHub CI。已于 2026-06-22 对调,`origin` 现为 GitHub。**接手时先 `git remote -v` 确认**。
2. **改了 workflow 自身不一定触发该 workflow**:Android workflow 的 `paths-ignore` 含 `.github/workflows/ios-build.yml`(反之亦然)。改 workflow 文件本身后,push 可能因 paths 规则不触发对应 CI。**保险做法:改完 workflow 后用 `gh workflow run "<name>" --ref master` 手动补一次验证**。
3. **国内镜像只在本地有用,在海外 CI 上有害**:阿里云/清华镜像在 GitHub runner(美国机房)上会拉不到依赖或超时。镜像配置规则见下方「CI 镜像规则」。
4. **Flutter stable 无锁版 = CI 定时炸弹**(2026-11-15 v1.5.6 首发失败):三个 workflow 的 flutter-action 不锁版本时,上游一发新版 CI 就变。本次 stable 新版要求 Gradle ≥9.3.1,项目 wrapper 8.14.3 直接挂 `Build release APK`。已锁 `flutter-version: 3.47.1`(= 本地开发版本)。**升级 Flutter 时:先升 `android/gradle/wrapper/gradle-wrapper.properties`(及 AGP 兼容版本),本地 `flutter build apk --release --no-tree-shake-icons` 验证通过,再抬 workflow 的 flutter-version**。另外:`gh run watch --exit-status | tail` 会用 tail 的退出码吞掉真实结果——盯守 CI 不要接管道,或用 `${PIPESTATUS[0]}` 判断。

---

## CI 镜像规则(国内镜像 vs 海外 CI)

项目本地用国内镜像加速依赖下载,但这些镜像在 GitHub Actions runner(海外)上会拖慢甚至搞挂构建。两类处理方式:

| 场景 | 做法 | 本次案例 |
|------|------|---------|
| 镜像对本地无实际价值 | 直接换成官方 CDN 源 | iOS Podfile → `cdn.cocoapods.org`(原来是清华镜像) |
| 镜像对本地真有用 | CI 里 sed 临时删镜像行,git 仓库文件不动 | Android gradle → CI-only sed 去阿里云镜像 |

### 当前镜像配置位置

- **Android**:`android/settings.gradle.kts`、`android/build.gradle.kts` 的 `maven.aliyun.com` / `mirrors.tencent.com` 行。CI 在 `android-build.yml` 的 `Strip China mirrors from Gradle (CI-only)` 步骤用 sed 删除(仅 CI 工作副本)。
- **iOS**:`ios/Podfile` 已改为官方 CDN(`cdn.cocoapods.org`),本地构建不受影响(开发者本就不在 Windows 跑 iOS)。

### 加镜像前的自检

> 凡是要加国内镜像源,先问:这个镜像在 GitHub runner(海外)上会怎样?想清楚再写,并配套 CI 处理。

---

## 落地页(GitHub Pages)

**线上地址**: https://kaiji-z.github.io/workout-timer/

- **站点源是 master**,由 `.github/workflows/pages.yml` 组装并部署(Pages 构建模式 2026-10-03 起已切为 GitHub Actions)。
- **改落地页**: 改 `docs/landing/index.html` → push master → 自动部署(触发 paths 含 `docs/landing/**`、`docs/screenshots/**`、`docs/privacy_policy.html`、字体、图标)。
- **部署产物**: `index.html`(落地页)+ `privacy_policy.html` / `privacy-policy.html`(隐私政策,下划线路径被 App Store 资料引用,**勿删**)+ `screenshots/` + `icon.png` + `fonts/Rajdhani-Bold-4.ttf`。
- **gh-pages 分支已弃用**(遗留历史,workflow 模式不读它)——不要再手动往它 push;隐私政策源文件以 master 的 `docs/privacy_policy.html` 为准。
- 落地页无构建步骤:单文件 HTML + 内联 CSS/JS,资源全用相对路径(站点在 `/workout-timer/` 子路径下)。设计遵循 Flat Vitality 规则(Duality / 15% tint / No-Glow / tabular-nums / Rajdhani 仅用于计时数字)。
- App 内设置页的「完整隐私政策」链接指向站点根路径(现为落地页,页脚有隐私政策入口);若要改成 `/privacy-policy.html` 直链,改 l10n arb 后随下个版本发布。

---

## GIT COMMIT RULES

### Atomic Commit Principle

**One commit = one logical change.** 每个提交只做一件事，可以独立 review、独立 revert、独立 cherry-pick。

### Commit Scope Rules

| 维度 | 规则 | 说明 |
|------|------|------|
| **功能** | 一个 commit 只包含一个功能/修复 | 修 bug 不混新功能，新功能不混重构 |
| **层级** | 一个 commit 尽量只动一个层级 | model / service / widget / screen 分开提交 |
| **文件** | 单个 commit 不超过 10 个文件 | 超过则拆分：先 data 层，再 service 层，再 UI 层 |
| **TDD** | RED 和 GREEN 分开提交 | 测试文件单独一个 commit，实现代码单独一个 commit |
| **lint** | lint 修复单独提交 | 不混入功能代码 |
| **文档/配置** | AGENTS.md / pubspec.yaml / CI 配置单独提交 | 不混入业务代码 |

### Commit Message Format

```
<type>(<scope>): <简短描述>

[可选：详细说明为什么改、改了什么]
```

> **描述用中文**（type/scope 保持英文）。Release 说明直接从提交描述生成，
> 中文描述 = 用户可读的更新说明；英文描述用户只能看懂个大概。
> TDD 的阶段标记（如 `(RED)`/`(GREEN)`）不要写进描述——生成说明时会剥掉，
> 但从一开始就不写更干净。

**Type**:
- `feat(scope)` — 新功能
- `fix(scope)` — 修复 bug
- `refactor(scope)` — 重构（不改变行为）
- `test(scope)` — 添加/修改测试
- `chore` — 构建/CI/配置/依赖
- `docs` — 文档更新
- `style(scope)` — 格式/lint 修复

**Scope**: 可选，建议填写。例：`training`, `stats`, `favorites`, `sound`, `theme`, `db`

### Examples (GOOD)

```
test(training): add failing tests for rest timer pause (RED)
feat(training): add pauseRest/resumeRest to TrainingProvider (GREEN)
fix(volume): integrate bodyweight coefficient into RecordedExercise
feat(favorites): add exercise favorites DB v5 migration
feat(favorites): add favorites filter chip to exercise selection screen
fix(theme): replace hardcoded Colors.white in plan screens
chore: remove dead widgets rest_timer_widget and session_stopwatch_widget
refactor(training): replace !kIsWeb with _canUsePlatformServices helper
```

### Anti-Patterns (BAD)

```
# ❌ 混合多个不相关变更
feat: implement audit findings - P0 bug fixes, P1 features, P2 enhancements, cleanup, dark mode

# ❌ 测试和实现混在一起
feat: add favorites with tests

# ❌ 过于笼统
fix: bug fix

# ❌ 一个 commit 25 个文件
feat: everything
```

### Staging Rules

1. 提交前用 `git diff --cached --name-status` 确认暂存区只有本次提交相关的文件
2. 如果 staged files 超过 10 个，拆分成多个 commit
3. 每次提交前确保 `flutter test` 和 `flutter analyze` 通过
4. 不要提交与本次功能无关的文件（其他任务的半成品、IDE 配置等）

---

## 发版规则（RELEASE）

**版本号唯一来源：`pubspec.yaml` 的 `version:`。** tag（`v<version>`）只是它的镜像，二者不一致 = 发版失败，先修一致再推。
历史遗留的 `v2.0.0`–`v4.0.1` tag（2026-02 前后）已废弃：不删除、不作为基线、永不引用。当前版本线从 `1.3.0`（2026-09-15）重新起算。

### 版本格式

- 三段式 `X.Y.Z`，**不带 `+buildNumber` 后缀**（2026-09-15 定）。Android `versionCode` 由 `android/app/build.gradle.kts` 的 `deriveVersionCode` 按 `major * 10000 + minor * 100 + patch` 自动从 `versionName` 推导（例：`1.6.0 → 10600`，2026-12-09 起，满足国内各大应用商店升级递增要求）。
- 禁止手动写死 Android gradle 里的 versionCode/versionName——一律由 pubspec 派生。
- SQLite schema 版本（`database_helper.dart` 的 `_databaseVersion`）独立演进，与应用版本号无关，不要联动。

### 何时 bump

| 本次变更内容 | bump | 例 |
|---------|------|-----|
| 只有 fix | patch：Z+1 | 1.3.0 → 1.3.1 |
| 含 feat | minor：Y+1，Z 归零 | 1.3.1 → 1.4.0 |
| 破坏性变更（数据迁移不兼容、最低系统/SDK 提升） | major：X+1 | 1.4.0 → 2.0.0 |
| 只有 docs/chore/test/refactor | **不发版**，版本号不动 | — |

### 发版步骤（顺序执行，不跳步）

```bash
# 0. 前置：master 干净、全量测试与静态分析全绿
flutter test && flutter analyze

# 1. bump pubspec version，单独一个 commit：
#    chore: bump version to X.Y.Z

# 2. 打 tag，指向发版时的 master tip（即 bump commit 或其后的 docs commit）
git tag vX.Y.Z

# 3. 双远端推送（master + tag）
git push origin master && git push origin vX.Y.Z
git push gitee master && git push gitee vX.Y.Z
#    push 会触发两个 GitHub workflow：
#    - android-build.yml：test + debug 构建验证
#    - release.yml：校验 tag=pubspec → test → 构建 release APK →
#      自动创建 GitHub Release 并附 APK（发布页面由 workflow 负责，
#      不要手动 gh release create）

# 4.（可选）本地急用装手机时才自己出包；正常发版以 workflow 产物为准
flutter build apk --release --no-tree-shake-icons
adb install -r build/app/outputs/flutter-apk/app-release.apk  # 永远 -r 覆盖，禁止先卸载
```

### Release 自动化（release.yml）

- 触发：推送 `v*` tag；或手动补发已存在的 tag：`gh workflow run Release -f tag=vX.Y.Z`
- 内置校验：tag 与 pubspec 不一致、或 version 带 `+buildNumber` 后缀都会直接失败
- **正式签名（2026-10-22 起）**：构建前从 GitHub secrets 恢复正式 keystore（`Restore signing keystore` 步骤），secrets 缺失时硬失败——**绝不回退 debug 签名**。`build.gradle.kts` 在缺 `key.properties` 时会静默回退 debug 签名，而 CI runner 每次生成随机 debug keystore，导致历史上每个 release APK 签名都不同、用户覆盖升级必失败（INSTALL_FAILED_UPDATE_INCOMPATIBLE）。四个 secrets：`KEYSTORE_BASE64`（upload-keystore.jks 的 base64）/`KEYSTORE_PASSWORD`/`KEY_PASSWORD`/`KEY_ALIAS`；本地对应文件 `android/key.properties` + `android/app/upload-keystore.jks`（均 gitignore）。**keystore 丢失 = 所有已装机用户永久无法平滑升级**，务必备份（证书 SHA-256 `6D:A9:85:B4:…:37:56`）。2026-10-22 之前发的版本签名各不相同，从那些版本升级需卸载重装（先在 App 内导出数据）。
- Release 说明**全自动生成**：`scripts/generate_release_notes.mjs` 把上个 tag 以来的 conventional commits 归类为中文说明（🚀 新功能 / 🛠 问题修复 / ⚡ 性能 / ♻️ 优化重构，chore/docs/test 折叠，`chore: bump version` 不入说明，附完整变更链接）——**前提是提交信息守规范**（`type(scope): 描述`），规范 = 说明的质量。每份说明固定附「早期版本迁移指引」折叠块（2026-10-22 之前发布的版本使用随机签名，直接覆盖安装会报签名冲突；用户需导出→卸载→安装→导入）。需要修订已发版本的说明：`node scripts/generate_release_notes.mjs vX.Y.Z > f.md && gh release edit vX.Y.Z --notes-file f.md`
- 产物：Release 页附件 `app-release.apk`

### 红线

- **已推送的 tag 永不移动。** 唯一例外：tag 刚推、确认无人拉取时，amend 后 `git push --force-with-lease` + `git push --force origin vX.Y.Z` 补救；除此之外一律改用下一个版本号。
- 一个版本号只发一次。发错了就 bump 到下一个号重发，不回收。
- 发版窗口内不打开发分支的 tag；tag 只打在 master。

---

## ANTI-PATTERNS (AVOID)

| Pattern | Issue | Instead |
|---------|-------|---------|
| Empty catch blocks | Silent failures | Log + rethrow/continue |
| `!` operator | Runtime crashes | Null check `if (x != null)` |
| Service in Provider | Hard to test | Constructor injection |
| Release without `--no-tree-shake-icons` | Icons show as garbled | Use `build_release.sh` |
| Direct color values | Breaks theming | Use `AppThemeData` fields |
| `Colors.white` / `Colors.black` | Breaks dark mode | Use `theme.surfaceColor` / `theme.textColor` |
| Hardcoded dark colors in light mode | Wrong appearance | Use `ThemeProvider.currentTheme` |
| Bottom padding in main content | Nav bar overlap | Use `extendBody: true`, add padding per-screen |
| GridView with shrinkWrap in scrollable | Extra blank rows | Use LayoutBuilder + SizedBox with calculated height |
| Fixed height SizedBox for variable content | Content clipped | Remove constraint, let content size naturally |
| Skipping sqflite_ffi init in tests | Platform crash | Always call `sqfliteFfiInit()` + `databaseFactory = databaseFactoryFfi` in `setUpAll` |

---

## KNOWN ISSUES

- **Mixed comments**: Code uses both English and Chinese comments
- **Large screen files**: `ai_plan_wizard_screen.dart` (1273), `ai_analysis_screen.dart` (1214), `settings_screen.dart` (1196), `history_screen.dart` (1056) 超 1000 行——拆分欠账；新文件保持 ≤1000
- **Force-non-null (`!`)**：全 lib 仅 choke-point 白名单内 11 处（`build_context_text_styles.dart` ×10 + `context_l10n.dart` ×1），白名单外 **0 处**（2026-11-11 清零，含多行写法）。规约：**不要新增**；验证命令见 CODE STYLE（多行写法需 `tr -d ' \n'` 折叠后匹配）

> **i18n is complete.** All user-visible strings in screens, widgets, and the service layer flow through `AppLocalizations` (zh/en). The `test/i18n/no_hardcoded_chinese_test.dart` guard enforces this for `lib/screens/`, `lib/widgets/`, and `lib/main.dart` — regressions fail CI. Comments may stay Chinese.

---

## DATA SOURCES

| Resource | Source | License |
|----------|--------|---------|
| Exercise database | [yuhonas/free-exercise-db](https://github.com/yuhonas/free-exercise-db) | CC0 Public Domain |
| Fonts (Rajdhani) | Google Fonts | SIL Open Font License |

---

## IMAGE URLS

Use Gitee mirror for exercise images in China:
```
https://gitee.com/kaiji-z/free-exercise-db/raw/main/exercises/{exercise_id}/images/{image_id}.jpg
```

---

## Design Context

视觉设计规范文档见 `PRODUCT.md`(战略)与 `DESIGN.md`(视觉系统)。以下是精炼摘要,便于 agent 快速对齐:

- **Register**: product(应用 UI,设计服务于产品)
- **创意北极星**: "汗水与冷静" — 暖背景(汗水)对决深靛蓝 #1A237E(冷静),缺一不可。
- **品牌人格**: 温暖 · 克制 · 专一(Warm · Disciplined · Single-minded)。
- **5 条设计原则**: 单核不妥协 / 温暖即立场 / 克制比丰富更难 / 扫一眼就懂 / 数据归用户。

**必守的命名规则**(变体生成与改稿时强制遵守):
- **The Duality Rule** — 暖背景与深靛蓝必须同场;不能只有暖色或只有深蓝。
- **The 15% Tint Rule** — 激活态背景统一 `accentColor.withValues(alpha: 0.15)`。
- **The No-Glow Rule** — 禁止发光/玻璃/彩色光晕;仅进度环抗锯齿柔化例外。
- **The Tabular-Numbers Rule** — 所有会变化的数字用 `FontFeature.tabularFigures()`。
- **The One Display Font Rule** — Rajdhani 只用于计时器倒计时数字。

**反例(永远不做)**:广告堆满的健身 App / 冷冰冰的临床记录器 / 过度玻璃动画堆砌 / 千篇一律的 SaaS 仪表盘。

**取色铁律**: 永远走 `ThemeProvider.currentTheme`,永不硬编码 `Colors.white`/`Colors.black`。图表用 `ChartPalette`(Okabe-Ito 色盲安全),不用品牌深靛蓝。

> 完整 token、组件规范、Do's/Don'ts 见 `DESIGN.md`;机器可读 sidecar 见 `.impeccable/design.json`。
