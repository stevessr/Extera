import 'package:extera_next/config/app_settings.dart';

enum ReadReceiptStyle { checkmarks, avatars }

ReadReceiptStyle get currentReadReceiptStyle {
  if (AppSettings.messageStyle.value == 'modern') {
    return ReadReceiptStyle.avatars;
  }
  return AppSettings.readReceiptsStyle.value == 'avatars'
      ? ReadReceiptStyle.avatars
      : ReadReceiptStyle.checkmarks;
}
