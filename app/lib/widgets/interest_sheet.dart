import 'package:flutter/material.dart';

import '../services/settings_service.dart';
import '../theme/x_theme.dart';

/// Bottom sheet for picking interest categories (onboarding + settings).
class InterestSheet extends StatefulWidget {
  final SettingsService settings;
  final bool onboarding;

  const InterestSheet({
    super.key,
    required this.settings,
    this.onboarding = false,
  });

  static Future<void> show(
    BuildContext context,
    SettingsService settings, {
    bool onboarding = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: !onboarding,
      enableDrag: !onboarding,
      builder: (_) => InterestSheet(settings: settings, onboarding: onboarding),
    );
  }

  @override
  State<InterestSheet> createState() => _InterestSheetState();
}

class _InterestSheetState extends State<InterestSheet> {
  late Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.settings.interests.toSet();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final safeBottom = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(22, 20, 22, 20 + bottomInset + safeBottom),
      decoration: BoxDecoration(
        color: xc.cell,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: xc.separator,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            widget.onboarding ? '选择你感兴趣的方向' : '兴趣偏好',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: xc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '我们会优先为你推荐这些方向的项目，之后可在「我的」中随时修改。',
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: xc.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final option in SettingsService.interestOptions)
                _chip(
                  xc,
                  option,
                  _selected.contains(option),
                  () {
                    setState(() {
                      if (_selected.contains(option)) {
                        _selected.remove(option);
                      } else {
                        _selected.add(option);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              if (widget.onboarding) ...[
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: () async {
                        await widget.settings.skipInterestsChoice();
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: xc.textSecondary,
                        side: BorderSide(color: xc.separator),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('跳过'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () async {
                      await widget.settings.setInterests(_selected);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: xc.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      widget.onboarding ? '开始探索' : '保存',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(XColors xc, String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: active ? xc.textPrimary : xc.fill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 15,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? xc.bg : xc.textPrimary,
          ),
        ),
      ),
    );
  }
}
