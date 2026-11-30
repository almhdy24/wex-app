import 'package:flutter/services.dart';

/// System share sheet. Android implements the `wex/share` channel in MainActivity (an ACTION_SEND
/// chooser); anywhere else, or when the call fails, [shareText] returns false and the caller
/// copies the text instead.
abstract interface class ShareService {
  Future<bool> shareText(String text, {String? subject});
}

class ChannelShareService implements ShareService {
  static const _channel = MethodChannel('wex/share');
  const ChannelShareService();

  @override
  Future<bool> shareText(String text, {String? subject}) async {
    try {
      final ok = await _channel
          .invokeMethod<bool>('shareText', {'text': text, 'subject': subject});
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
