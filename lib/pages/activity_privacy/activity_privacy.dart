import 'package:material_ui/material_ui.dart';

import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/pages/activity_privacy/activity_privacy_view.dart';
import 'package:extera_next/utils/rich_presence_server.dart';
import 'package:extera_next/widgets/matrix.dart';

class ActivityPrivacy extends StatefulWidget {
  const ActivityPrivacy({super.key});

  @override
  ActivityPrivacyController createState() => ActivityPrivacyController();
}

class ActivityPrivacyController extends State<ActivityPrivacy> {
  bool get enabled => AppSettings.richPresenceEnabled.value;
  bool get defaultAllow => AppSettings.richPresenceDefaultAllow.value;
  Map<String, RichPresenceAppPolicy> get apps =>
      RichPresenceAppPolicies.readAll();
  int? get serverPort => RichPresenceServer.instance.port;

  Future<void> toggleEnabled(bool value) async {
    // SettingsSwitchListTile fires onChanged before persisting, so write the
    // value here first to keep updateFromSettings consistent
    await AppSettings.richPresenceEnabled.setItem(value);
    await RichPresenceServer.instance.updateFromSettings(
      Matrix.of(context).client,
    );
    setState(() {});
  }

  Future<void> toggleDefaultAllow(bool value) async => setState(() {});

  Future<void> setAppAllow(String appId, bool allow) async {
    final policy = RichPresenceAppPolicies.read(appId);
    if (policy == null) return;
    policy.allow = allow;
    await RichPresenceAppPolicies.update(policy);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => ActivityPrivacyView(this);
}
