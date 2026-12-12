class PollEvents {
  static const String pollStart = 'm.poll.start';
  static const String typeDisclosed = 'm.disclosed';
  static const String typeUndisclosed = 'm.undisclosed';

  // Legacy MSC3381 type, still accepted for polls sent by older clients
  static const String pollStartUnstable = 'org.matrix.msc3381.poll.start';

  static bool isPollStart(String type) =>
      type == pollStart || type == pollStartUnstable;
}
