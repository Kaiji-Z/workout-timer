import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../animations/page_transitions.dart';
import '../l10n/context_l10n.dart';
import '../screens/privacy_policy_screen.dart';
import '../services/privacy_consent_service.dart';
import '../theme/build_context_text_styles.dart';
import '../theme/theme_provider.dart';
import '../utils/dimensions.dart';

/// 首次启动隐私政策同意门禁弹窗。
///
/// 不可点击遮罩关闭、不可用系统返回关闭；点击「同意」写入本地标记并
/// 返回 `true`；点击「不同意」不写标记并调用 `SystemNavigator.pop()`
/// 退出应用；点击《隐私政策》在应用内直接打开全文页。
Future<bool> showPrivacyConsentDialog(BuildContext context) async {
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _PrivacyConsentDialog(),
  );
  return accepted ?? false;
}

class _PrivacyConsentDialog extends StatefulWidget {
  const _PrivacyConsentDialog();

  @override
  State<_PrivacyConsentDialog> createState() => _PrivacyConsentDialogState();
}

class _PrivacyConsentDialogState extends State<_PrivacyConsentDialog> {
  bool _submitting = false;

  Future<void> _accept() async {
    if (_submitting) return;
    _submitting = true;
    await PrivacyConsent.accept();
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  void _decline() {
    if (_submitting) return;
    SystemNavigator.pop();
  }

  void _openFullPolicy() {
    Navigator.of(context).push(
      FadeUpPageRoute(page: const PrivacyPolicyScreen(allowWithdraw: false)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().currentTheme;
    final l10n = context.l10n;

    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: theme.surfaceColorOverlay,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.radiusSheet),
        ),
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.spacingXxl,
          vertical: AppDimensions.spacingXxl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppDimensions.spacingXxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppDimensions.spacingSm),
                      decoration: BoxDecoration(
                        color: theme.accentColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusLg,
                        ),
                      ),
                      child: Icon(
                        Icons.verified_user_outlined,
                        color: theme.accentColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spacingMd),
                    Expanded(
                      child: Text(
                        l10n.privacyConsentTitle,
                        style: context.headlineMedium.copyWith(
                          color: theme.textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.spacingLg),
                Text(
                  l10n.privacyConsentIntro,
                  style: context.bodyMedium.copyWith(
                    color: theme.textColor,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: AppDimensions.spacingMd),
                Container(
                  padding: const EdgeInsets.all(AppDimensions.spacingMd),
                  decoration: BoxDecoration(
                    color: theme.accentColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.privacyConsentBulletOffline,
                        style: context.bodySmall.copyWith(
                          color: theme.textColor,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.spacingSm),
                      Text(
                        l10n.privacyConsentBulletNoSdk,
                        style: context.bodySmall.copyWith(
                          color: theme.textColor,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.spacingSm),
                      Text(
                        l10n.privacyConsentBulletPermissions,
                        style: context.bodySmall.copyWith(
                          color: theme.textColor,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppDimensions.spacingMd),
                Text(
                  '${l10n.privacyConsentReadPrefix}'
                  '${l10n.privacyConsentReadLink}'
                  '${l10n.privacyConsentReadSuffix}',
                  style: context.bodySmall.copyWith(
                    color: theme.secondaryTextColor,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: AppDimensions.spacingXs),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('privacy-policy-link'),
                    onPressed: _openFullPolicy,
                    style: TextButton.styleFrom(
                      foregroundColor: theme.accentColor,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimensions.spacingXs,
                        vertical: AppDimensions.spacingSm,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: Text(
                      l10n.privacyConsentReadLink,
                      style: context.labelLarge.copyWith(
                        color: theme.accentColor,
                        decoration: TextDecoration.underline,
                        decorationColor: theme.accentColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppDimensions.spacingXl),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('privacy-consent-decline'),
                        onPressed: _decline,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.secondaryTextColor,
                          side: BorderSide(color: theme.dividerColor),
                          minimumSize: const Size.fromHeight(
                            AppDimensions.minTouchTarget,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusPill,
                            ),
                          ),
                        ),
                        child: Text(
                          l10n.privacyConsentDecline,
                          style: context.labelLarge.copyWith(
                            color: theme.secondaryTextColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spacingMd),
                    Expanded(
                      child: FilledButton(
                        key: const Key('privacy-consent-agree'),
                        onPressed: _accept,
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.accentColor,
                          foregroundColor: theme.onAccentColor,
                          minimumSize: const Size.fromHeight(
                            AppDimensions.minTouchTarget,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusPill,
                            ),
                          ),
                        ),
                        child: Text(
                          l10n.privacyConsentAgree,
                          style: context.labelLarge.copyWith(
                            color: theme.onAccentColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
