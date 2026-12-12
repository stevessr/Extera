import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/msc4584_soft_ignore.dart';
import 'package:extera_next/widgets/future_loading_dialog.dart';

import '../../widgets/matrix.dart';
import 'settings_soft_ignore_list_view.dart';

class SettingsSoftIgnoreList extends StatefulWidget {
  final String? initialUserId;

  const SettingsSoftIgnoreList({super.key, this.initialUserId});

  @override
  SettingsSoftIgnoreListController createState() =>
      SettingsSoftIgnoreListController();
}

class SettingsSoftIgnoreListController extends State<SettingsSoftIgnoreList> {
  final TextEditingController controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final initialUserId = widget.initialUserId;
    if (initialUserId != null) {
      controller.text = initialUserId;
    }
  }

  String? errorText;

  void softIgnoreUser(BuildContext context) {
    final userId = controller.text.trim();
    if (userId.isEmpty) return;
    if (!userId.isValidMatrixIdStrict() || userId.sigil != '@') {
      setState(() {
        errorText = L10n.of(context).invalidInput;
      });
      return;
    }
    setState(() {
      errorText = null;
    });

    showFutureLoadingDialog(
      context: context,
      future: () => Matrix.of(context).client.addSoftIgnoreUser(userId),
    );
    controller.clear();
  }

  @override
  Widget build(BuildContext context) => SettingsSoftIgnoreListView(this);
}
