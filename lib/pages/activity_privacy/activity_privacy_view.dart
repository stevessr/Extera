import 'package:material_ui/material_ui.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/activity_privacy/activity_privacy.dart';
import 'package:extera_next/widgets/layouts/max_width_body.dart';
import 'package:extera_next/widgets/list_divider.dart';
import 'package:extera_next/widgets/settings_switch_list_tile.dart';

class ActivityPrivacyView extends StatelessWidget {
  final ActivityPrivacyController controller;

  const ActivityPrivacyView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = BorderRadius.circular(AppConfig.borderRadius);
    final apps = controller.apps.entries.toList()
      ..sort((a, b) => a.value.name.compareTo(b.value.name));
    final port = controller.serverPort;

    return Scaffold(
      appBar: AppBar(title: Text(L10n.of(context).activityPrivacy)),
      backgroundColor: theme.scaffoldBackgroundColor,
      body: MaxWidthBody(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              Material(
                clipBehavior: Clip.hardEdge,
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: borderRadius,
                child: Column(
                  children: [
                    SettingsSwitchListTile.adaptive(
                      title: L10n.of(context).shareActivity,
                      subtitle: L10n.of(context).shareActivityDescription,
                      setting: AppSettings.richPresenceEnabled,
                      onChanged: controller.toggleEnabled,
                    ),
                    if (controller.enabled && port != null)
                      ListTile(
                        dense: true,
                        title: Text(
                          L10n.of(context).richPresenceServerPort(port),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Material(
                clipBehavior: Clip.hardEdge,
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: borderRadius,
                child: Column(
                  children: [
                    ListTile(
                      title: Text(
                        L10n.of(context).richPresenceApps,
                        style: TextStyle(
                          color: theme.colorScheme.secondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SettingsSwitchListTile.adaptive(
                      title: L10n.of(context).richPresenceDefaultAllowNew,
                      subtitle: L10n.of(
                        context,
                      ).richPresenceDefaultAllowDescription,
                      setting: AppSettings.richPresenceDefaultAllow,
                      onChanged: controller.toggleDefaultAllow,
                    ),
                    const ListDivider(),
                    if (apps.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          L10n.of(context).richPresenceNoApps,
                          style: TextStyle(color: theme.colorScheme.outline),
                        ),
                      )
                    else
                      ...apps.map(
                        (entry) => ListTile(
                          title: Text(entry.value.name),
                          subtitle: Text(
                            entry.key,
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: AppSettings.monospaceFont.value,
                              color: theme.colorScheme.outline,
                            ),
                          ),
                          trailing: Switch.adaptive(
                            value: entry.value.allow,
                            onChanged: (value) =>
                                controller.setAppAllow(entry.key, value),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
