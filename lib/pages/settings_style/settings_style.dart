import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/chat/events/message.dart';
import 'package:extera_next/pages/chat/events/read_receipt_style.dart';
import 'package:extera_next/utils/adaptive_bottom_sheet.dart';
import 'package:extera_next/utils/file_selector.dart';
import 'package:extera_next/utils/noto_emoji_font.dart';
import 'package:extera_next/utils/wallpaper.dart';
import 'package:extera_next/widgets/adaptive_dialogs/show_list_choose_dialog.dart';
import 'package:extera_next/widgets/adaptive_dialogs/show_text_input_dialog.dart';
import 'package:extera_next/widgets/future_loading_dialog.dart';
import 'package:extera_next/widgets/theme_builder.dart';

import 'settings_style_view.dart';

class SettingsStyle extends StatefulWidget {
  const SettingsStyle({super.key});

  @override
  SettingsStyleController createState() => SettingsStyleController();
}

class SettingsStyleController extends State<SettingsStyle> {
  void setChatColor(Color? color) async {
    ThemeController.of(context).setPrimaryColor(color);
  }

  String? _wallpaperPath;
  String? get wallpaperPath => _wallpaperPath;

  @override
  void initState() {
    super.initState();
    _loadWallpaperConfig();
    _loadMessageStyleSetting();
  }

  void _loadMessageStyleSetting() {
    _messageStyle = switch (AppSettings.messageStyle.value) {
      'bubbles' => .bubbles,
      'bubbles_legacy' => .bubblesLegacy,
      'modern' => .modern,
      _ => .bubbles,
    };
  }

  Future<void> _loadWallpaperConfig() async {
    final path = AppSettings.wallpaperPath.value;
    setState(() {
      _wallpaperPath = path.isEmpty ? null : path;
      _wallpaperOpacity = AppSettings.wallpaperOpacity.value;
      _wallpaperBlur = AppSettings.wallpaperBlur.value;
    });
  }

  void setWallpaper() async {
    final pickedFile = await selectFile(context, type: FileType.image);
    if (pickedFile == null) return;

    await showFutureLoadingDialog(
      context: context,
      future: () async {
        final rawBytes = await pickedFile.readAsBytes();
        final compressed = await compressWallpaperBytes(rawBytes);
        await saveWallpaper(roomId: null, bytes: compressed);
        if (mounted) _loadWallpaperConfig();
      },
    );
  }

  double get wallpaperOpacity => _wallpaperOpacity ?? 0.5;

  double? _wallpaperOpacity;

  void setSchemeVariant() async {
    final theme = Theme.of(context);
    final paletteNames = {
      DynamicSchemeVariant.tonalSpot: L10n.of(context).palette_tonalSpot,
      DynamicSchemeVariant.fidelity: L10n.of(context).palette_fidelity,
      DynamicSchemeVariant.monochrome: L10n.of(context).palette_monochrome,
      DynamicSchemeVariant.neutral: L10n.of(context).palette_neutral,
      DynamicSchemeVariant.vibrant: L10n.of(context).palette_vibrant,
      DynamicSchemeVariant.expressive: L10n.of(context).palette_expressive,
      DynamicSchemeVariant.content: L10n.of(context).palette_content,
      DynamicSchemeVariant.rainbow: L10n.of(context).palette_rainbow,
      DynamicSchemeVariant.fruitSalad: L10n.of(context).palette_fruitSalad,
    };

    await showAdaptiveBottomSheet(
      context: context,
      builder: (context) {
        return Scaffold(
          appBar: AppBar(title: Text(L10n.of(context).colorPalette)),
          body: Padding(
            padding: const .all(8),
            child: Material(
              color: theme.colorScheme.surfaceContainerHigh,
              clipBehavior: .hardEdge,
              borderRadius: BorderRadius.circular(AppConfig.borderRadius),
              child: ListView(
                physics: const NeverScrollableScrollPhysics(),
                shrinkWrap: true,
                children: [
                  for (final value in DynamicSchemeVariant.values)
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.primaryContainer,
                        child: Icon(
                          Icons.palette_outlined,
                          color: Theme.of(
                            context,
                          ).colorScheme.onPrimaryContainer,
                        ),
                      ),
                      title: Text(paletteNames[value]!),
                      selected: ThemeController.of(context).variant == value,
                      trailing: ThemeController.of(context).variant == value
                          ? const Icon(Icons.check_circle)
                          : null,
                      onTap: () {
                        ThemeController.of(context).setSchemeVariant(value);
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void saveWallpaperOpacity(double opacity) async {
    await setWallpaperOpacity(roomId: null, opacity: opacity);
    setState(() {
      _wallpaperOpacity = opacity;
    });
  }

  void updateWallpaperOpacity(double opacity) {
    setState(() {
      _wallpaperOpacity = opacity;
    });
  }

  String get titleBarText => AppSettings.appTitleText.value;

  void setTitleBarText(String value) {
    setState(() {
      AppSettings.appTitleText.setItem(value);
    });
  }

  double get wallpaperBlur => _wallpaperBlur ?? 0.0;
  double? _wallpaperBlur;

  void saveWallpaperBlur(double blur) async {
    await setWallpaperBlur(roomId: null, blur: blur);
    setState(() {
      _wallpaperBlur = blur;
    });
  }

  void updateWallpaperBlur(double blur) {
    setState(() {
      _wallpaperBlur = blur;
    });
  }

  void deleteChatWallpaper() async {
    await deleteWallpaper(roomId: null);
    _loadWallpaperConfig();
  }

  ThemeMode get currentTheme => ThemeController.of(context).themeMode;
  Color? get currentColor => ThemeController.of(context).primaryColor;

  void switchTheme(ThemeMode? newTheme) {
    if (newTheme == null) return;
    switch (newTheme) {
      case ThemeMode.light:
        ThemeController.of(context).setThemeMode(ThemeMode.light);
        break;
      case ThemeMode.dark:
        ThemeController.of(context).setThemeMode(ThemeMode.dark);
        break;
      case ThemeMode.system:
        ThemeController.of(context).setThemeMode(ThemeMode.system);
        break;
    }
    setState(() {});
  }

  /// Rebuilds the settings page after a setting changed the set of visible
  /// options.
  void refreshView(bool _) => setState(() {});

  /// The emoji font is fetched on demand (see lib/utils/noto_emoji_font.dart);
  /// loading it here covers the mid-session toggle path.
  void toggleNotoEmoji(bool enabled) {
    setState(() {});
    if (enabled) {
      unawaited(ensureNotoEmojiFontLoaded());
    }
  }

  void changeFontSizeFactor(double d) {
    AppSettings.fontSizeFactor.setItem(d);
    setState(() {});
  }

  void changeAvatarBorderRadius(double d) {
    AppSettings.avatarBorderRadius.setItem(d);
    setState(() {});
  }

  void changeStickerScale(double d) {
    AppSettings.stickerScale.setItem(d);
    setState(() {});
  }

  MessageLayout _messageStyle = .bubbles;
  MessageLayout get messageStyle => _messageStyle;

  void setMessageStyle(MessageLayout value) {
    setState(() {
      AppSettings.messageStyle.setItem(switch (value) {
        .bubbles => 'bubbles',
        .bubblesLegacy => 'bubbles_legacy',
        .modern => 'modern',
      });
      _messageStyle = value;
    });
  }

  String get bubbleSide => AppSettings.bubbleSide.value;

  void setBubbleSide(String value) {
    AppSettings.bubbleSide.setItem(value);
    setState(() {});
  }

  ReadReceiptStyle get readReceiptStyle =>
      AppSettings.readReceiptsStyle.value == 'avatars'
      ? ReadReceiptStyle.avatars
      : ReadReceiptStyle.checkmarks;

  void setReadReceiptStyle(ReadReceiptStyle value) {
    setState(() {
      AppSettings.readReceiptsStyle.setItem(switch (value) {
        .checkmarks => 'checkmarks',
        .avatars => 'avatars',
      });
    });
  }

  void showBubbleSideSheet() async {
    final current = bubbleSide;
    await showAdaptiveBottomSheet(
      context: context,
      builder: (sheetContext) {
        return Scaffold(
          appBar: AppBar(title: Text(L10n.of(context).bubbleSide)),
          body: Padding(
            padding: const EdgeInsets.all(8),
            child: Material(
              color: Theme.of(sheetContext).colorScheme.surfaceContainerHigh,
              clipBehavior: Clip.hardEdge,
              borderRadius: BorderRadius.circular(AppConfig.borderRadius),
              child: ListView(
                physics: const NeverScrollableScrollPhysics(),
                shrinkWrap: true,
                children: [
                  for (final (value, label) in [
                    ('oneSide', L10n.of(context).bubbleSingleSided),
                    ('adaptive', L10n.of(context).bubbleAdaptiveSide),
                    ('both', L10n.of(context).bubbleBothSided),
                  ])
                    ListTile(
                      title: Text(label),
                      selected: current == value,
                      trailing: current == value
                          ? const Icon(Icons.check_circle)
                          : null,
                      onTap: () {
                        setBubbleSide(value);
                        Navigator.of(sheetContext).pop();
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  bool get showSeconds => AppSettings.showSeconds.value;

  void toggleShowSeconds(bool value) {
    AppSettings.showSeconds.setItem(value);
    setState(() {});
  }

  void _refreshTypography() {
    if (!mounted) return;
    ThemeController.of(context).refreshTypography();
    setState(() {});
  }

  void editUIFont() async {
    final newFont = await showTextInputDialog(
      context: context,
      title: L10n.of(context).uiFont,
      maxLines: 1,
      initialText: AppSettings.uiFont.value,
    );
    if (newFont == null) return;
    await AppSettings.uiFont.setItem(newFont);
    _refreshTypography();
  }

  void editMonospaceFont() async {
    final newFont = await showTextInputDialog(
      context: context,
      title: L10n.of(context).monospaceFont,
      maxLines: 1,
      initialText: AppSettings.monospaceFont.value,
    );
    if (newFont == null) return;
    await AppSettings.monospaceFont.setItem(newFont);
    _refreshTypography();
  }

  void editChatFont() async {
    final newFont = await showTextInputDialog(
      context: context,
      title: L10n.of(context).chatFont,
      maxLines: 1,
      initialText: AppSettings.chatFont.value,
    );
    if (newFont == null) return;
    await AppSettings.chatFont.setItem(newFont);
    _refreshTypography();
  }

  void editUIFallbackFonts() async {
    final newFonts = await showListChooseDialog(
      context: context,
      title: L10n.of(context).uiFontFallback,
      initialItems: AppSettings.fallbackFonts.value.split(','),
    );
    if (newFonts == null) return;
    await AppSettings.fallbackFonts.setItem(newFonts.join(','));
    _refreshTypography();
  }

  void editMonospaceFallbackFonts() async {
    final newFonts = await showListChooseDialog(
      context: context,
      title: L10n.of(context).monospaceFontFallback,
      initialItems: AppSettings.monospaceFallbackFonts.value.split(','),
    );
    if (newFonts == null) return;
    await AppSettings.monospaceFallbackFonts.setItem(newFonts.join(','));
    _refreshTypography();
  }

  void editChatFallbackFonts() async {
    final newFonts = await showListChooseDialog(
      context: context,
      title: L10n.of(context).chatFontFallback,
      initialItems: AppSettings.chatFallbackFonts.value.split(','),
    );
    if (newFonts == null) return;
    await AppSettings.chatFallbackFonts.setItem(newFonts.join(','));
    _refreshTypography();
  }

  @override
  Widget build(BuildContext context) => SettingsStyleView(this);
}
