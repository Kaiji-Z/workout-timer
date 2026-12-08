import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/context_l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/training_provider.dart';
import '../utils/dimensions.dart';
import '../providers/plan_provider.dart';
import '../providers/training_progress_provider.dart';
import '../providers/record_provider.dart';
import '../theme/theme_provider.dart';
import '../theme/app_theme.dart';
import '../services/workout_repository.dart';
import '../models/workout_plan.dart';
import '../models/set_data.dart';

import 'duration_picker.dart';
import 'glass_widgets.dart';
import 'animated_timer_widget.dart';
import 'completed_medal_display.dart';
import 'bulk_exercise_data_dialog.dart';
import 'set_record_dialog.dart';
import '../theme/build_context_text_styles.dart';
import 'training_components.dart';
import '../main.dart';

/// 训练主界面 - 极简设计
///
/// 布局：一屏显示，无需滚动
/// - 顶部标题 + 计划图标入口
/// - 极简进度行（计划模式）
/// - 中央计时器
/// - 状态徽章
/// - 按钮区域（主按钮在右侧）
class TrainingWidget extends StatefulWidget {
  const TrainingWidget({super.key});

  @override
  State<TrainingWidget> createState() => _TrainingWidgetState();
}

class _TrainingWidgetState extends State<TrainingWidget>
    with WidgetsBindingObserver {
  bool _isPlanMode = false;
  WorkoutPlan? _selectedPlan;
  bool _detailedRecordingEnabled = false;
  // 计划入口角标：用户打开过一次计划选择后就不再提示。
  // 首帧先视为已读，等本地偏好加载后再显示，避免闪烁。
  bool _planSelectorOpened = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadLocalPrefs();
  }

  Future<void> _loadLocalPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _detailedRecordingEnabled = prefs.getBool('detailed_recording') ?? false;
      _planSelectorOpened = prefs.getBool('plan_selector_opened') ?? false;
    });
  }

  /// 打开过一次计划选择（无论是否选中）就记住，角标不再出现。
  void _markPlanSelectorOpened() {
    if (_planSelectorOpened) return;
    setState(() => _planSelectorOpened = true);
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setBool('plan_selector_opened', true),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final training = context.read<TrainingProvider>();
      if (training.isExercising || training.isResting) {
        training.refreshDuration();
      }
    }
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().currentTheme;
    final planProvider = context.watch<PlanProvider>();
    final progressProvider = context.watch<TrainingProgressProvider>();

    return Consumer<TrainingProvider>(
      builder: (context, training, child) {
        // 同步计划模式状态
        _isPlanMode = progressProvider.isPlanMode;
        _selectedPlan = progressProvider.currentPlan;

        return SafeArea(
          bottom: false,
          child: Column(
            children: [
              // 顶部标题 + 计划图标
              _buildHeader(theme, planProvider, progressProvider),

              // 极简进度行（计划模式下显示；完成态由奖牌收尾，进度行退场）
              if (_isPlanMode && _selectedPlan != null && !training.isCompleted)
                buildTrainingCompactProgress(
                  context,
                  progressProvider: progressProvider,
                  theme: theme,
                  isPlanMode: _isPlanMode,
                ),

              // 计时器 - 占用剩余空间
              Expanded(
                child: _buildMainContent(training, theme, progressProvider),
              ),

              // 今日排期提醒（空闲态且未进计划模式时显示）
              _buildTodayScheduleChip(
                training,
                theme,
                planProvider,
                progressProvider,
              ),

              // 状态徽章
              _buildStatusBadge(training, theme, progressProvider),

              // 按钮区域
              _buildButtonArea(context, training, theme, progressProvider),

              // 底部导航栏空间
              SizedBox(height: AppDimensions.navBarTotalHeight),
            ],
          ),
        );
      },
    );
  }

  /// 顶部标题 + 计划入口（文字+图标，与其他页右上角动作按钮一致）
  Widget _buildHeader(
    AppThemeData theme,
    PlanProvider planProvider,
    TrainingProgressProvider progressProvider,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 12, left: 20, right: 16),
      child: SizedBox(
        height: 48,
        child: Stack(
          children: [
            // 居中标题
            Center(
              child: Text(
                context.l10n.navTimer,
                style: context.headlineMedium.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5, // Match other pages
                ),
              ),
            ),
            // 右上角计划入口
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: Center(
                child: Badge(
                  isLabelVisible: !_planSelectorOpened,
                  backgroundColor: theme.accentColor,
                  child: TextButton.icon(
                    onPressed: () => _showPlanSelector(
                      theme,
                      planProvider,
                      progressProvider,
                    ),
                    style: TextButton.styleFrom(
                      backgroundColor: _isPlanMode
                          ? theme.accentColor.withValues(alpha: 0.15)
                          : Colors.transparent,
                    ),
                    icon: Icon(
                      Icons.playlist_add_check,
                      size: 18,
                      color: theme.accentColor,
                    ),
                    label: Text(
                      context.l10n.trainingPlanAction,
                      style: context.labelLarge.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.accentColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 极简进度行
  /// 主内容区域 - 计时器
  Widget _buildMainContent(
    TrainingProvider training,
    AppThemeData theme,
    TrainingProgressProvider progressProvider,
  ) {
    // 计时环尺寸默认按屏宽算；矮屏（如 18:9）剩余高度不够时按高度收缩，
    // 否则圆会上下溢出，压住标题和下方控件。
    return LayoutBuilder(
      builder: (context, constraints) => Center(
        child: _buildTimerDisplay(
          training,
          theme,
          _fittedTimerSize(constraints.maxHeight),
        ),
      ),
    );
  }

  /// 可用高度内放得下的计时环尺寸。
  ///
  /// 画笔以盒子宽度为直径画圆，呼吸动画峰值再放大 1.5%，所以直径要留出
  /// 这点余量；高度无界时退回按屏宽算。
  double _fittedTimerSize(double maxHeight) {
    final byWidth = AppDimensions.timerSize(context);
    if (!maxHeight.isFinite) return byWidth;
    return min(byWidth, maxHeight / 1.015);
  }

  /// 计时器显示 — 完成状态使用奖牌动画
  Widget _buildTimerDisplay(
    TrainingProvider training,
    AppThemeData theme,
    double size,
  ) {
    // 完成状态： 奖牌变形动画
    // 奖牌圆盘直径 = timerSize（与计时器圆环等大），
    // SVG 的缎带/花环会溢出 SizedBox 但通过 Clip.none 显示。
    if (training.isCompleted) {
      return Center(
        child: CompletedMedalDisplay(
          sessionDuration: training.sessionDuration,
          theme: theme,
          size: size,
        ),
      );
    }

    // 休息状态：外环正计时 + 内环虚线倒计时
    if (training.isResting) {
      return Center(
        child: AnimatedTimerDisplay(
          seconds: training.restRemaining,
          label: context.l10n.trainingRestCountdown,
          theme: theme,
          size: size,
          sessionDuration: training.sessionDuration,
          countdownProgress: training.restDuration > 0
              ? training.restRemaining / training.restDuration
              : 0,
        ),
      );
    }

    // 运动中或暂停：外环正计时 + 内环满段
    if (training.isExercising || training.isExercisePaused) {
      return Center(
        child: AnimatedTimerDisplay(
          seconds: training.sessionDuration,
          label: context.l10n.trainingExercising,
          theme: theme,
          size: size,
          sessionDuration: training.sessionDuration,
          countdownProgress: 1.0,
        ),
      );
    }

    // 空闲状态：空外环 + 内环满段
    return Center(
      child: AnimatedTimerDisplay(
        seconds: training.restDuration,
        label: context.l10n.trainingRestDuration,
        theme: theme,
        size: size,
        sessionDuration: 0,
        countdownProgress: 1.0,
      ),
    );
  }

  /// 今日排期 chip：日历排了计划的当天，空闲态一键载入，不用来回切页。
  Widget _buildTodayScheduleChip(
    TrainingProvider training,
    AppThemeData theme,
    PlanProvider planProvider,
    TrainingProgressProvider progressProvider,
  ) {
    if (!training.isIdle || _isPlanMode) return const SizedBox.shrink();
    final now = DateTime.now();
    final todayPlans = planProvider.getPlansForDate(
      DateTime(now.year, now.month, now.day),
    );
    if (todayPlans.isEmpty) return const SizedBox.shrink();
    final plan = todayPlans.first;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => progressProvider.startPlan(plan),
            borderRadius: BorderRadius.circular(AppDimensions.radiusChip),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: theme.accentColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(AppDimensions.radiusChip),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_today,
                    size: 16,
                    color: theme.accentColor,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      context.l10n.trainingTodayPlan(plan.name),
                      style: context.labelLarge.copyWith(
                        color: theme.accentColor,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 18, color: theme.accentColor),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 状态徽章
  Widget _buildStatusBadge(
    TrainingProvider training,
    AppThemeData theme,
    TrainingProgressProvider progressProvider,
  ) {
    Color color;
    String text;
    IconData icon;

    if (training.isExercising) {
      color = theme.progressRingColor;
      final exercise = progressProvider.currentExercise;
      if (_isPlanMode && exercise != null) {
        text = context.l10n.trainingExerciseProgress(
          exercise.name,
          progressProvider.currentSetInExercise + 1,
        );
      } else {
        text = context.l10n.trainingSetExercising(training.currentSet);
      }
      icon = Icons.fitness_center;
    } else if (training.isResting) {
      color = theme.progressRingColor;
      final exercise = progressProvider.currentExercise;
      if (_isPlanMode && exercise != null) {
        text = context.l10n.trainingExerciseRest(
          exercise.name,
          progressProvider.currentSetInExercise,
        );
      } else {
        text = context.l10n.trainingSetRest(training.currentSet);
      }
      icon = Icons.self_improvement;
    } else if (training.isCompleted) {
      color = theme.progressRingColor;
      text = context.l10n.trainingCompleted;
      icon = Icons.emoji_events;
    } else if (training.isExercisePaused) {
      color = theme.progressRingColor;
      text = context.l10n.trainingSetPaused(training.currentSet);
      icon = Icons.pause_circle_outline;
    } else {
      color = theme.secondaryTextColor;
      final selectedPlan = _selectedPlan;
      if (_isPlanMode && selectedPlan != null) {
        text = context.l10n.trainingPlanReady(selectedPlan.name);
      } else {
        text = context.l10n.trainingReady;
      }
      icon = Icons.play_circle_outline;
    }

    // 完成状态：训练完成 + 组数 + 总时长 三徽章一行
    if (training.isCompleted) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            StatusBadge(
              text: context.l10n.trainingCompleted,
              color: theme.progressRingColor,
              icon: Icons.emoji_events,
            ),
            const SizedBox(width: 10),
            StatusBadge(
              text: context.l10n.trainingSetCount(training.currentSet),
              color: theme.progressRingColor,
              icon: Icons.fitness_center,
            ),
            const SizedBox(width: 10),
            StatusBadge(
              text: _formatTime(training.sessionDuration),
              color: theme.progressRingColor,
              icon: Icons.timer_outlined,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: StatusBadge(text: text, color: color, icon: icon),
    );
  }

  /// 按钮区域 - 主按钮在右侧
  Widget _buildButtonArea(
    BuildContext context,
    TrainingProvider training,
    AppThemeData theme,
    TrainingProgressProvider progressProvider,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: _buildButtonsForState(context, training, theme, progressProvider),
    );
  }

  /// 开始运动。先申请通知权限——权限必须在用户触发对应功能时申请
  /// （应用商店上架要求），所以放在这里而不是启动阶段；拒绝或出错都照常开始。
  Future<void> _startExercise(
    BuildContext context,
    TrainingProvider training,
    TrainingProgressProvider progressProvider,
  ) async {
    await training.requestNotificationPermission();
    // 系统权限弹窗期间页面可能已被销毁。
    if (!context.mounted) return;

    training.startExercise();
    final selectedPlan = _selectedPlan;
    if (_isPlanMode &&
        selectedPlan != null &&
        progressProvider.startTime == null) {
      progressProvider.startPlan(selectedPlan);
    }
  }

  /// 根据状态构建按钮
  Widget _buildButtonsForState(
    BuildContext context,
    TrainingProvider training,
    AppThemeData theme,
    TrainingProgressProvider progressProvider,
  ) {
    // 空闲状态：设置按钮 | 开始(主按钮)
    if (training.isIdle) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularControlButton(
            icon: Icons.timer_outlined,
            semanticLabel: context.l10n.trainingRestDuration,
            onPressed: () => _showDurationPicker(context, training),
          ),
          const SizedBox(width: 16),
          PrimaryActionButton(
            label: context.l10n.trainingStartExercise,
            icon: Icons.play_arrow_rounded,
            onPressed: () =>
                _startExercise(context, training, progressProvider),
          ),
        ],
      );
    }

    // 运动中：暂停 + 结束 | 休息(主按钮)
    if (training.isExercising) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularControlButton(
            icon: Icons.pause,
            semanticLabel: context.l10n.semanticPause,
            onPressed: training.pauseExercise,
          ),
          const SizedBox(width: 12),
          CircularControlButton(
            icon: Icons.stop,
            iconColor: theme.errorColor,
            semanticLabel: context.l10n.semanticEndWorkout,
            onPressed: () {
              final completedExercise = progressProvider.currentExercise;
              if (_isPlanMode && completedExercise != null) {
                final completedSetNumber =
                    progressProvider.currentSetInExercise + 1;
                progressProvider.completeSet();
                _showSetRecordDialogAndEndWorkout(
                  context,
                  training,
                  progressProvider,
                  completedExercise,
                  completedSetNumber,
                );
              } else {
                if (_isPlanMode) {
                  progressProvider.completeSet();
                }
                training.endWorkout();
              }
            },
          ),
          const SizedBox(width: 16),
          PrimaryActionButton(
            label: context.l10n.trainingRest,
            icon: Icons.self_improvement,
            onPressed: () {
              if (_isPlanMode) {
                // 在 completeSet 之前捕获当前动作和组号（刚完成的）
                final completedExercise = progressProvider.currentExercise;
                final completedSetNumber =
                    progressProvider.currentSetInExercise + 1;

                progressProvider.completeSet();

                if (progressProvider.isAllExercisesComplete) {
                  // 最后一组：弹出记录对话框后结束训练（不开始休息，保持 exercising 状态）
                  if (completedExercise != null) {
                    _showSetRecordDialogAndEndWorkout(
                      context,
                      training,
                      progressProvider,
                      completedExercise,
                      completedSetNumber,
                    );
                  } else {
                    training.endWorkout();
                  }
                  return;
                }
                training.startRest();
                // 计划模式：休息开始时弹出记录对话框（传入刚完成的动作信息）
                if (completedExercise != null) {
                  _showSetRecordDialog(
                    context,
                    training,
                    progressProvider,
                    completedExercise,
                    completedSetNumber,
                  );
                }
              } else {
                training.startRest();
              }
            },
          ),
        ],
      );
    }

    // 暂停：结束 | 继续(主按钮)
    if (training.isExercisePaused) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularControlButton(
            icon: Icons.stop,
            iconColor: theme.errorColor,
            semanticLabel: context.l10n.semanticEndWorkout,
            onPressed: () {
              final completedExercise = progressProvider.currentExercise;
              if (_isPlanMode && completedExercise != null) {
                final completedSetNumber =
                    progressProvider.currentSetInExercise + 1;
                progressProvider.completeSet();
                _showSetRecordDialogAndEndWorkout(
                  context,
                  training,
                  progressProvider,
                  completedExercise,
                  completedSetNumber,
                );
              } else {
                if (_isPlanMode) {
                  progressProvider.completeSet();
                }
                training.endWorkout();
              }
            },
          ),
          const SizedBox(width: 16),
          PrimaryActionButton(
            label: context.l10n.trainingContinue,
            icon: Icons.play_arrow,
            onPressed: training.resumeFromPause,
          ),
        ],
      );
    }

    // 休息中：跳过休息(主按钮，居中)
    if (training.isResting) {
      return PrimaryActionButton(
        label: context.l10n.trainingSkipRest,
        icon: Icons.skip_next,
        onPressed: training.skipRest,
      );
    }

    // 完成状态：删除 + 继续 | 保存(主按钮)
    if (training.isCompleted) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularControlButton(
            icon: Icons.delete_outline,
            iconColor: theme.errorColor,
            semanticLabel: context.l10n.semanticDeleteWorkout,
            onPressed: () =>
                _confirmDiscard(context, training, progressProvider),
          ),
          const SizedBox(width: 12),
          CircularControlButton(
            icon: Icons.play_arrow,
            semanticLabel: context.l10n.trainingContinue,
            onPressed: () {
              training.resumeExercise();
            },
          ),
          const SizedBox(width: 16),
          PrimaryActionButton(
            label: context.l10n.trainingSave,
            icon: Icons.save,
            onPressed: () =>
                _saveWorkout(context, training, theme, progressProvider),
          ),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  /// 完成态删除需确认——误触不能直接丢掉整场训练。
  Future<void> _confirmDiscard(
    BuildContext context,
    TrainingProvider training,
    TrainingProgressProvider progressProvider,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.trainingDiscardTitle),
        content: Text(l10n.trainingDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.widgetCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.recDetailDeleteAction),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      training.resetWorkout();
      if (_isPlanMode) {
        progressProvider.endPlan();
      }
    }
  }

  /// 显示计划选择器
  void _showPlanSelector(
    AppThemeData theme,
    PlanProvider planProvider,
    TrainingProgressProvider progressProvider,
  ) {
    _markPlanSelectorOpened();
    final plans = planProvider.plans;

    if (plans.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.trainingNoPlan),
          action: SnackBarAction(
            label: context.l10n.trainingNoPlanAction,
            onPressed: () => MainNavigation.switchToTab(0),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: theme.surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppDimensions.radiusSheet),
        ),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.dividerColor,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusXxs),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  context.l10n.trainingSelectPlan,
                  style: context.headlineMedium,
                ),
                if (_isPlanMode)
                  TextButton(
                    onPressed: () {
                      progressProvider.endPlan();
                      Navigator.pop(context);
                    },
                    child: Text(
                      context.l10n.trainingCancelPlan,
                      style: TextStyle(color: theme.errorColor),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: plans.length,
                itemBuilder: (context, index) {
                  final plan = plans[index];
                  final isSelected = _selectedPlan?.id == plan.id;
                  return ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? theme.accentColor
                            : theme.accentColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusMd,
                        ),
                      ),
                      child: Icon(
                        Icons.fitness_center,
                        color: isSelected
                            ? theme.onAccentColor
                            : theme.accentColor,
                      ),
                    ),
                    title: Text(plan.name),
                    subtitle: Text(
                      localizedMuscleList(context, plan.targetMuscles),
                    ),
                    trailing: Text(
                      context.l10n.trainingPlanSummary(
                        plan.exerciseCount,
                        plan.totalSets,
                      ),
                    ),
                    selected: isSelected,
                    onTap: () async {
                      // 运动中切计划会清空进度，先确认（与计划详情入口同一守卫）。
                      final training = context.read<TrainingProvider>();
                      final navigator = Navigator.of(context);
                      final confirmed = await confirmSwitchPlanWhileActive(
                        context,
                        training,
                      );
                      if (!confirmed) return;
                      navigator.pop();
                      if (training.isExercising || training.isResting) {
                        training.resetWorkout();
                      }
                      progressProvider.startPlan(plan);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 显示单组数据记录对话框（休息开始时弹出，休息期间记录）
  Future<void> _showSetRecordDialog(
    BuildContext context,
    TrainingProvider training,
    TrainingProgressProvider progressProvider,
    PlanExercise completedExercise,
    int completedSetNumber,
  ) async {
    // 获取之前保存的数据（如果有）
    final existingData = progressProvider.getExerciseSetsData(
      completedExercise.exerciseId,
    );
    SetData? lastSetData;
    if (existingData.isNotEmpty) {
      lastSetData = existingData.last;
    }

    if (!context.mounted) return;

    if (training.isResting) {
      training.pauseRest();
    }

    final setData = await SetRecordDialog.show(
      context,
      exerciseName: completedExercise.name,
      setNumber: completedSetNumber,
      initialReps: lastSetData?.reps,
      initialWeight: lastSetData?.weight,
      exercise: completedExercise.exercise,
    );

    if (training.isRestPaused) {
      training.resumeRest();
    }

    if (setData != null && context.mounted) {
      progressProvider.addSetData(completedExercise.exerciseId, setData);
    }
  }

  /// 显示最后一组的记录对话框，关闭后结束训练
  Future<void> _showSetRecordDialogAndEndWorkout(
    BuildContext context,
    TrainingProvider training,
    TrainingProgressProvider progressProvider,
    PlanExercise completedExercise,
    int completedSetNumber,
  ) async {
    final existingData = progressProvider.getExerciseSetsData(
      completedExercise.exerciseId,
    );
    SetData? lastSetData;
    if (existingData.isNotEmpty) {
      lastSetData = existingData.last;
    }

    if (!context.mounted) return;

    final setData = await SetRecordDialog.show(
      context,
      exerciseName: completedExercise.name,
      setNumber: completedSetNumber,
      initialReps: lastSetData?.reps,
      initialWeight: lastSetData?.weight,
      exercise: completedExercise.exercise,
    );

    if (setData != null && context.mounted) {
      progressProvider.addSetData(completedExercise.exerciseId, setData);
    }

    // 对话框关闭后结束训练
    if (context.mounted) {
      training.endWorkout();
    }
  }

  /// 显示时长选择器
  void _showDurationPicker(BuildContext context, TrainingProvider training) {
    DurationPicker.show(
      context,
      initialDurationSeconds: training.restDuration,
      onDurationSelected: (seconds) {
        training.setRestDuration(seconds);
      },
    );
  }

  /// 保存训练记录
  Future<void> _saveWorkout(
    BuildContext context,
    TrainingProvider training,
    AppThemeData theme,
    TrainingProgressProvider progressProvider,
  ) async {
    try {
      // 方案 B：时长异常时先弹修正对话框（忘记停止导致计时器空转）
      if (training.hasAbnormalDuration) {
        final corrected = await _showDurationCorrectionDialog(
          context,
          training,
          theme,
        );
        if (corrected == null) return; // 用户关闭对话框，取消保存
        if (corrected > 0) {
          training.correctSessionDuration(corrected);
        }
        if (!context.mounted) return;
      }

      final selectedPlan = _selectedPlan;
      if (_isPlanMode && selectedPlan != null) {
        // 计划模式：先显示批量数据输入对话框
        if (_detailedRecordingEnabled) {
          final exerciseData = await showDialog<Map<String, List<SetData>>?>(
            context: context,
            builder: (context) => BulkExerciseDataDialog(
              exercises: selectedPlan.exercises,
              completedSets: progressProvider.completedSets,
              prePopulatedData: progressProvider.exerciseSetsData.isNotEmpty
                  ? progressProvider.exerciseSetsData
                  : null,
            ),
          );

          // 如果用户输入了数据，替换 progressProvider 中的数据（而非追加，避免重复）
          if (exerciseData != null) {
            for (final entry in exerciseData.entries) {
              progressProvider.replaceSetsData(entry.key, entry.value);
            }
          }
        }

        // 保存带详细动作的记录
        if (!context.mounted) return;
        final recordProvider = context.read<RecordProvider>();
        final record = progressProvider.generateRecord();
        await recordProvider.saveRecord(record);

        training.resetWorkout();
        progressProvider.endPlan();

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.l10n.trainingSavedDetail(
                  record.totalSets,
                  record.durationText(context.l10n),
                ),
              ),
              backgroundColor: theme.progressRingColor,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        // 自由模式：保存简单记录
        final repository = WorkoutRepository();
        final data = training.getWorkoutData();

        await repository.saveSession(
          data['totalSets'],
          data['sessionDurationMs'],
        );

        training.resetWorkout();

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.l10n.trainingSavedCompleted(
                  data['totalSets'] as int,
                  training.sessionDurationFormatted,
                ),
              ),
              backgroundColor: theme.progressRingColor,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e, st) {
      debugPrint('Training save failed: $e\n$st');
      if (context.mounted) {
        // Translate common failure modes to user-facing copy; the raw
        // exception string stays in the dev log, not on the user's screen.
        final l10n = context.l10n;
        final userMessage = translateTrainingSaveError(e, l10n);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessage),
            backgroundColor: theme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// 时长修正对话框（方案 B）。
  ///
  /// 返回值：
  /// - null：对话框被销毁（如页面退出），取消保存
  /// - 0：保持原时长
  /// - >0：用户修正后的时长（秒）
  Future<int?> _showDurationCorrectionDialog(
    BuildContext context,
    TrainingProvider training,
    AppThemeData theme,
  ) {
    final l10n = context.l10n;
    // 估算分钟数（预填值）
    final estimateMinutes = training.estimatedSessionDuration ~/ 60;
    final controller = TextEditingController(text: '$estimateMinutes');

    return showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: theme.surfaceColor,
        title: Text(
          l10n.trainingDurationCorrectionTitle,
          style: TextStyle(color: theme.textColor),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.trainingDurationCorrectionMessage(
                formatTrainingHoursMinutes(training.sessionDuration),
                training.currentSet,
              ),
              style: TextStyle(color: theme.textColor.withValues(alpha: 0.8)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              style: TextStyle(color: theme.textColor),
              decoration: InputDecoration(
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(
                    color: theme.accentColor.withValues(alpha: 0.4),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: theme.accentColor),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(0),
            child: Text(
              l10n.trainingDurationCorrectionKeep,
              style: TextStyle(color: theme.secondaryTextColor),
            ),
          ),
          TextButton(
            onPressed: () {
              final minutes = int.tryParse(controller.text.trim()) ?? 0;
              Navigator.of(dialogContext).pop(minutes > 0 ? minutes * 60 : 0);
            },
            child: Text(
              l10n.trainingDurationCorrectionApply,
              style: TextStyle(
                color: theme.accentColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  /// 把秒数格式化为 "X 小时 Y 分" 或 "Y 分钟"（修正对话框用）
}
