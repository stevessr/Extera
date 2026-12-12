// MSC4544 rich presence data transport: a local WebSocket server that
// companion apps push presence updates to.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:matrix/matrix.dart';

import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/utils/platform_infos.dart';
import 'package:extera_next/utils/rich_presence.dart';

class RichPresenceAppPolicy {
  final String appId;
  final String name;
  bool allow;

  RichPresenceAppPolicy({
    required this.appId,
    required this.name,
    required this.allow,
  });

  factory RichPresenceAppPolicy.fromJson(Map<String, Object?> json) =>
      RichPresenceAppPolicy(
        appId: json['id'] is String ? json['id'] as String : '',
        name: json['name'] is String ? json['name'] as String : '',
        allow: json['allow'] == true,
      );

  Map<String, Object?> toJson() => {'name': name, 'allow': allow};
}

class RichPresenceAppPolicies {
  RichPresenceAppPolicies._();

  static Map<String, RichPresenceAppPolicy> readAll() {
    Map<String, Object?> decoded;
    try {
      final dynamic json = jsonDecode(
        AppSettings.richPresenceAppPolicies.value,
      );
      if (json is Map<String, Object?>) {
        decoded = json;
      } else if (json is Map) {
        decoded = Map<String, Object?>.from(json);
      } else {
        return {};
      }
    } on FormatException {
      return {};
    }
    final policies = <String, RichPresenceAppPolicy>{};
    for (final entry in decoded.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      policies[entry.key] = RichPresenceAppPolicy.fromJson({
        'id': entry.key,
        'name': value['name'],
        'allow': value['allow'],
      });
    }
    return policies;
  }

  static RichPresenceAppPolicy? read(String appId) => readAll()[appId];

  static Future<void> update(RichPresenceAppPolicy policy) async {
    final policies = readAll();
    policies[policy.appId] = policy;
    await _save(policies);
  }

  static Future<void> recordSeen(String appId, String name) async {
    final policies = readAll();
    if (policies.containsKey(appId)) return;
    policies[appId] = RichPresenceAppPolicy(
      appId: appId,
      name: name,
      allow: false,
    );
    await _save(policies);
  }

  static Future<void> _save(Map<String, RichPresenceAppPolicy> policies) async {
    final encoded = <String, Object?>{};
    for (final entry in policies.entries) {
      encoded[entry.key] = entry.value.toJson();
    }
    await AppSettings.richPresenceAppPolicies.setItem(jsonEncode(encoded));
  }
}

class RichPresenceServer {
  RichPresenceServer._();
  static final RichPresenceServer instance = RichPresenceServer._();

  static const int minPort = 44190;
  static const int maxPort = 45190;

  static const int _maxEntries = 4;
  static const int _maxButtons = 3;
  static const int _maxIconBytes = 32 * 1024;
  static const int _maxProfileFieldBytes = 60 * 1024;
  static const List<String> _iconFields = [
    'large_icon_url',
    'small_icon_url',
    'cover_url',
  ];
  static final RegExp _dataImageUrlPattern = RegExp(
    r'^data:image/(png|jpeg|gif|webp);base64,(.*)$',
  );

  Client? _client;
  HttpServer? _server;
  int? _port;
  int? get port => _port;
  bool get isRunning => _server != null;

  // entryId -> stored presence data map (`data` from add_presence),
  // insertion-ordered
  final Map<String, Map<String, Object?>> _entries = {};
  // entryId -> appId that added it
  final Map<String, String> _entryApp = {};
  // data-url -> uploaded mxc url
  final Map<String, String> _mediaCache = {};
  Timer? _expiryTimer;
  bool _writeInFlight = false;
  bool _writePending = false;

  Future<void> updateFromSettings(Client client) async {
    _client = client;
    if (AppSettings.richPresenceEnabled.value &&
        (PlatformInfos.isAndroid || PlatformInfos.isLinux) &&
        client.isLogged()) {
      await start();
    } else {
      // removing shared activity when disabled
      _entries.clear();
      _entryApp.clear();
      final c = _client;
      if (c != null && c.isLogged()) {
        try {
          await c.deleteProfileField(c.userID!, RichPresenceEntry.profileField);
        } catch (_) {}
      }
      await stop();
    }
  }

  Future<void> start() async {
    if (isRunning) return;
    for (var port = minPort; port <= maxPort; port++) {
      try {
        final server = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          port,
        );
        _server = server;
        _port = port;
        Logs().i('Rich presence server listening on port $port');
        server.listen(_handleRequest);
        return;
      } catch (_) {
        // port is in use, try the next one
      }
    }
    Logs().w('Rich presence server: no available port in $minPort..$maxPort');
  }

  Future<void> stop() async {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    final server = _server;
    _server = null;
    _port = null;
    if (server == null) return;
    await server.close(force: true);
  }

  void _handleRequest(HttpRequest request) {
    if (request.uri.path != '/presence') {
      request.response.statusCode = HttpStatus.notFound;
      unawaited(request.response.close());
      return;
    }
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.badRequest;
      unawaited(request.response.close());
      return;
    }
    WebSocketTransformer.upgrade(request).then((socket) {
      socket.listen(_handleSocketData, onError: (_) {}, cancelOnError: false);
    });
  }

  void _handleSocketData(Object? raw) {
    unawaited(_processMessage(raw.toString()));
  }

  Future<void> _processMessage(String raw) async {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return;
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;
    final type = decoded['type'];
    if (type is! String) return;
    final app = decoded['app_id'];
    if (app is! Map) return;
    final appId = app['id'];
    if (appId is! String || appId.isEmpty) return;
    final appName = app['name'] is String ? app['name'] as String : appId;

    final policy = RichPresenceAppPolicies.read(appId);
    final bool allowed;
    if (policy != null) {
      allowed = policy.allow;
    } else {
      await RichPresenceAppPolicies.recordSeen(appId, appName);
      allowed = AppSettings.richPresenceDefaultAllow.value;
    }
    if (!allowed) return;

    final data = decoded['data'];
    if (data is! Map || data['id'] is! String) return;
    final dataId = data['id'] as String;

    var changed = false;
    if (type == 'remove_presence') {
      if (_entryApp[dataId] == appId) {
        _removeEntry(dataId);
        changed = true;
      }
    } else if (type == 'add_presence') {
      final expiry = data['expiry'];
      if (expiry is num) {
        data['expiry'] = expiry.toInt();
      }
      if (!_isValidPresenceData(data)) {
        Logs().w('Rich presence: invalid data type from app $appId');
        return;
      }
      _clampButtons(data);
      if (!_entries.containsKey(dataId)) {
        while (_entries.length >= _maxEntries) {
          _removeEntry(_entries.keys.first);
        }
      }
      _entries[dataId] = Map<String, Object?>.from(data);
      _entryApp[dataId] = appId;
      changed = true;
    }
    if (!changed) return;
    _requestProfileWrite();
    _refreshExpiryTimer();
  }

  bool _isValidPresenceData(Map<Object?, Object?> data) {
    final dataType = data['type'];
    if (dataType == RichPresenceEntry.activityType) {
      return data['name'] is String;
    }
    if (dataType == RichPresenceEntry.musicType) {
      return data['track'] is String;
    }
    return false;
  }

  void _clampButtons(Map<Object?, Object?> data) {
    final rawButtons = data['buttons'];
    if (rawButtons is! List) return;
    final buttons = <Map<String, Object?>>[];
    for (final button in rawButtons) {
      if (buttons.length >= _maxButtons) break;
      if (button is! Map) continue;
      final label = button['label'];
      final url = button['url'];
      if (label is! String || url is! String) continue;
      buttons.add(Map<String, Object?>.from(button));
    }
    data['buttons'] = buttons;
  }

  void _removeEntry(String entryId) {
    _entries.remove(entryId);
    _entryApp.remove(entryId);
  }

  void _refreshExpiryTimer() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    final now = DateTime.now().millisecondsSinceEpoch;
    int? nearest;
    for (final entry in _entries.values) {
      final expiry = entry['expiry'];
      if (expiry is int &&
          expiry > now &&
          (nearest == null || expiry < nearest)) {
        nearest = expiry;
      }
    }
    if (nearest == null) return;
    _expiryTimer = Timer(Duration(milliseconds: nearest - now), () {
      _pruneExpired();
      _requestProfileWrite();
      _refreshExpiryTimer();
    });
  }

  void _pruneExpired() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final expired = <String>[];
    for (final entry in _entries.entries) {
      final expiry = entry.value['expiry'];
      if (expiry is int && expiry <= now) expired.add(entry.key);
    }
    for (final entryId in expired) {
      _removeEntry(entryId);
    }
  }

  void _requestProfileWrite() {
    if (_writeInFlight) {
      _writePending = true;
    } else {
      unawaited(_writeProfile());
    }
  }

  Future<void> _writeProfile() async {
    _writeInFlight = true;
    try {
      await _writeProfileOnce();
    } catch (e) {
      Logs().w('Failed to write rich presence profile field', e);
    }
    _writeInFlight = false;
    if (_writePending) {
      _writePending = false;
      _requestProfileWrite();
    }
  }

  Future<void> _writeProfileOnce() async {
    _pruneExpired();
    final client = _client;
    if (client == null || !client.isLogged()) return;
    final field = RichPresenceEntry.profileField;
    if (_entries.isEmpty) {
      await client.deleteProfileField(client.userID!, field);
      return;
    }
    final copies = <Map<String, Object?>>[];
    for (final data in _entries.values) {
      final copy = Map<String, Object?>.from(data);
      copies.add(copy);
      await _resolveMediaFields(copy);
    }
    final entries = _fitEntries(field, copies);
    if (entries == null) return;
    await client.setProfileField(client.userID!, field, {field: entries});
  }

  List<Map<String, Object?>>? _fitEntries(
    String field,
    List<Map<String, Object?>> copies,
  ) {
    if (_encodedSize(field, copies) <= _maxProfileFieldBytes) return copies;
    for (final copy in copies) {
      for (final iconField in _iconFields) {
        copy.remove(iconField);
      }
    }
    var entries = copies;
    while (entries.length > 1 &&
        _encodedSize(field, entries) > _maxProfileFieldBytes) {
      entries = entries.sublist(1);
    }
    if (_encodedSize(field, entries) > _maxProfileFieldBytes) return null;
    return entries;
  }

  int _encodedSize(String field, List<Map<String, Object?>> entries) =>
      utf8.encode(jsonEncode({field: entries})).length;

  Future<void> _resolveMediaFields(Map<String, Object?> entry) async {
    for (final field in _iconFields) {
      final value = entry[field];
      if (value is! String) {
        entry.remove(field);
        continue;
      }
      if (value.startsWith('mxc://')) continue;
      final match = _dataImageUrlPattern.firstMatch(value);
      if (match == null) {
        entry.remove(field);
        continue;
      }
      final cached = _mediaCache[value];
      if (cached != null) {
        entry[field] = cached;
        continue;
      }
      final Uint8List bytes;
      try {
        bytes = base64Decode(match.group(2)!);
      } catch (_) {
        entry.remove(field);
        continue;
      }
      if (bytes.lengthInBytes > _maxIconBytes) {
        Logs().w('Rich presence icon too large: ${bytes.lengthInBytes} bytes');
        entry.remove(field);
        continue;
      }
      final client = _client;
      if (client == null) {
        entry.remove(field);
        continue;
      }
      final mimeGroup = match.group(1)!;
      final ext = mimeGroup == 'jpeg' ? 'jpg' : mimeGroup;
      try {
        final uri = await client.uploadContent(
          bytes,
          filename: 'presence_icon.$ext',
          contentType: 'image/$mimeGroup',
        );
        final mxc = uri.toString();
        _mediaCache[value] = mxc;
        entry[field] = mxc;
      } catch (e) {
        Logs().w('Failed to upload rich presence icon', e);
        entry.remove(field);
      }
    }
  }
}
