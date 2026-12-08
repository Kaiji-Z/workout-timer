import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/context_l10n.dart';
import '../services/privacy_consent_service.dart';
import '../theme/app_theme.dart';
import '../theme/build_context_text_styles.dart';
import '../theme/theme_provider.dart';
import '../utils/dimensions.dart';

/// 应用内完整隐私政策页。
///
/// 两个入口共用同一份全文：
/// - 首次启动隐私弹窗点《隐私政策》进入（[allowWithdraw] = false）
/// - 设置页点「隐私政策」进入（[allowWithdraw] = true），页底提供
///   「撤回同意」按钮；确认撤回后返回 `true`，由调用方重新弹出隐私弹窗。
class PrivacyPolicyScreen extends StatelessWidget {
  final bool allowWithdraw;

  const PrivacyPolicyScreen({super.key, this.allowWithdraw = false});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().currentTheme;
    final l10n = context.l10n;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [theme.backgroundColor, theme.backgroundGradientEnd],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: IconThemeData(color: theme.textColor),
          title: Text(
            l10n.settingsPrivacyPolicy,
            style: context.headlineMedium.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: theme.textColor,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppDimensions.screenPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSummaryCard(context, theme),
                const SizedBox(height: AppDimensions.spacingLg),
                _buildPolicyCard(context, theme),
                const SizedBox(height: AppDimensions.spacingLg),
                _buildOnlineLinkCard(context, theme),
                if (allowWithdraw) ...[
                  const SizedBox(height: AppDimensions.spacingXxl),
                  _buildWithdrawButton(context, theme),
                ],
                const SizedBox(height: AppDimensions.spacingXxl),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context, AppThemeData theme) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.screenPadding),
      decoration: BoxDecoration(
        color: theme.surfaceColorRaised,
        borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
        boxShadow: AppElevation.resting(theme.shadowColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppDimensions.spacingSm),
                decoration: BoxDecoration(
                  color: theme.accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
                ),
                child: Icon(
                  Icons.verified_user_outlined,
                  color: theme.accentColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: AppDimensions.spacingMd),
              Expanded(
                child: Text(
                  l10n.settingsPrivacyHeadline,
                  style: context.titleLarge.copyWith(
                    color: theme.accentColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.spacingMd),
          Text(
            l10n.privacyPolicyEffectiveDate,
            style: context.bodySmall.copyWith(color: theme.secondaryTextColor),
          ),
        ],
      ),
    );
  }

  Widget _buildPolicyCard(BuildContext context, AppThemeData theme) {
    final l10n = context.l10n;
    final permissionsBody = [
      l10n.settingsPrivacyPermNotifications,
      l10n.settingsPrivacyPermVibration,
      l10n.settingsPrivacyPermForegroundService,
      l10n.settingsPrivacyPermNetwork,
      l10n.settingsPrivacyPermBoot,
      l10n.settingsPrivacyPermBatteryExempt,
    ].join('\n');

    final sections = <(String, String)>[
      (l10n.privacyPolicyDataCollection, l10n.privacyPolicyDataCollectionBody),
      (l10n.settingsPrivacyDataStorage, l10n.settingsPrivacyDataStorageBody),
      (l10n.settingsPrivacyPermissions, permissionsBody),
      (l10n.settingsPrivacyThirdParty, l10n.settingsPrivacyThirdPartyBody),
      (l10n.privacyPolicyChildren, l10n.privacyPolicyChildrenBody),
      (l10n.privacyPolicyExport, l10n.privacyPolicyExportBody),
      (l10n.privacyPolicyRights, l10n.privacyPolicyRightsBody),
      (l10n.privacyPolicyChanges, l10n.privacyPolicyChangesBody),
      (l10n.privacyPolicyDeveloper, l10n.privacyPolicyDeveloperBody),
    ];

    return Container(
      padding: const EdgeInsets.all(AppDimensions.screenPadding),
      decoration: BoxDecoration(
        color: theme.surfaceColorRaised,
        borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
        boxShadow: AppElevation.resting(theme.shadowColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < sections.length; i++) ...[
            if (i > 0) ...[
              const SizedBox(height: AppDimensions.spacingLg),
              Divider(color: theme.dividerColor, height: 1),
              const SizedBox(height: AppDimensions.spacingLg),
            ],
            Text(
              '${i + 1}. ${sections[i].$1}',
              style: context.titleMedium.copyWith(
                color: theme.textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppDimensions.spacingSm),
            Text(
              sections[i].$2,
              style: context.bodyMedium.copyWith(
                color: theme.secondaryTextColor,
                height: 1.65,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOnlineLinkCard(BuildContext context, AppThemeData theme) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.screenPadding),
      decoration: BoxDecoration(
        color: theme.surfaceColorRaised,
        borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
        boxShadow: AppElevation.resting(theme.shadowColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.settingsPrivacyFullPolicy,
            style: context.bodyMedium.copyWith(
              color: theme.secondaryTextColor,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppDimensions.spacingSm),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                Clipboard.setData(
                  const ClipboardData(text: PrivacyConsent.privacyPolicyUrl),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.settingsPrivacyLinkCopied),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              icon: Icon(
                Icons.content_copy,
                size: 18,
                color: theme.accentColor,
              ),
              label: Text(
                l10n.settingsCopyLink,
                style: context.labelLarge.copyWith(color: theme.accentColor),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWithdrawButton(BuildContext context, AppThemeData theme) {
    final l10n = context.l10n;
    return OutlinedButton(
      key: const Key('privacy-withdraw'),
      onPressed: () => _confirmWithdraw(context, theme),
      style: OutlinedButton.styleFrom(
        foregroundColor: theme.errorColor,
        side: BorderSide(color: theme.errorColor),
        minimumSize: const Size.fromHeight(AppDimensions.minTouchTarget),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
        ),
      ),
      child: Text(
        l10n.privacyPolicyWithdraw,
        style: context.labelLarge.copyWith(color: theme.errorColor),
      ),
    );
  }

  Future<void> _confirmWithdraw(
    BuildContext context,
    AppThemeData theme,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: theme.surfaceColorOverlay,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
        ),
        title: Text(
          l10n.privacyPolicyWithdrawTitle,
          style: context.titleLarge.copyWith(color: theme.textColor),
        ),
        content: Text(
          l10n.privacyPolicyWithdrawBody,
          style: context.bodyMedium.copyWith(
            color: theme.secondaryTextColor,
            height: 1.6,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.settingsCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              l10n.privacyPolicyWithdrawConfirm,
              style: TextStyle(color: theme.errorColor),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await PrivacyConsent.withdraw();
    if (!context.mounted) return;
    Navigator.of(context).pop(true);
  }
}
