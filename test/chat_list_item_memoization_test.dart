import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/config/localizations.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/chat_list/chat_list_item.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/msc4584_soft_ignore.dart';
import 'package:extera_next/widgets/matrix.dart';

class _FailingDatabase implements DatabaseApi {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('unexpected database call');
}

class _TestClient extends Client {
  _TestClient()
    : super(
        'chat-list-item-test',
        database: _FailingDatabase(),
        httpClient: MockClient((request) async => http.Response('{}', 404)),
      );

  @override
  UserId get userID => const UserId('@self:example.invalid');
}

Room _room(Client client) {
  final room = Room(
    id: RoomId('!room:example.invalid'),
    client: client,
    summary: RoomSummary.fromJson({
      'm.heroes': ['@alice:example.invalid'],
      'm.joined_member_count': 2,
    }),
  );
  // Named room so the hero-user FutureBuilder path stays dormant.
  // ignore: invalid_use_of_internal_member
  room.setState(
    StrippedStateEvent(
      type: EventTypes.RoomName,
      stateKey: '',
      senderId: UserId('@alice:example.invalid'),
      content: {'name': 'Test Room'},
    ),
  );
  return room;
}

Future<void> _pumpItem(WidgetTester tester, Client client, Room room) async {
  final store = await AppSettings.init(loadWebConfigFile: false);
  await tester.pumpWidget(
    Matrix(
      clients: [client],
      store: store,
      child: MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: ChatListItem(room, onTap: () {})),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('reuses the built tile when inputs are unchanged', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final client = _TestClient();
    final room = _room(client);

    await _pumpItem(tester, client, room);
    final tileBefore = tester.widget<ListTile>(find.byType(ListTile));

    // Rebuild the whole host with fresh widget instances; the row's deps
    // snapshot is unchanged so the memoized tile must be reused verbatim.
    await _pumpItem(tester, client, room);
    final tileAfter = tester.widget<ListTile>(find.byType(ListTile));

    expect(identical(tileBefore, tileAfter), isTrue);
  });

  testWidgets('soft ignore invalidates a cached preview', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await AppSettings.init(loadWebConfigFile: false);
    await store.setBool(AppSettings.useSoftIgnores.key, true);
    addTearDown(() => store.remove(AppSettings.useSoftIgnores.key));
    final client = _TestClient();
    final room = _room(client);
    const user = UserId('@alice:example.invalid');
    // ignore: invalid_use_of_internal_member
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomMember,
        stateKey: user,
        senderId: user,
        content: {'membership': 'join', 'displayname': 'Alice'},
      ),
    );
    // ignore: invalid_use_of_internal_member
    room.lastEvent = Event(
      room: room,
      eventId: EventId(r'$preview'),
      senderId: user,
      type: EventTypes.Message,
      originServerTs: DateTime.now(),
      content: {'msgtype': MessageTypes.Text, 'body': 'Preview text'},
    );
    await _pumpItem(tester, client, room);
    expect(find.textContaining('Preview text'), findsOneWidget);
    client.accountData[softIgnoreEventType] = BasicEvent(
      type: softIgnoreEventType,
      content: {
        'users': {user: 'ignore'},
      },
    );
    await _pumpItem(tester, client, room);
    expect(find.textContaining('Preview text'), findsNothing);
  });

  testWidgets('rebuilds the tile when the notification count changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final client = _TestClient();
    final room = _room(client);

    await _pumpItem(tester, client, room);
    final tileBefore = tester.widget<ListTile>(find.byType(ListTile));

    // Simulate an unread-count sync without a homeserver.
    // ignore: invalid_use_of_internal_member
    room.notificationCount += 1;
    await _pumpItem(tester, client, room);
    final tileAfter = tester.widget<ListTile>(find.byType(ListTile));

    expect(identical(tileBefore, tileAfter), isFalse);
  });

  testWidgets('rebuilds the tile when the room is renamed', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = _TestClient();
    final room = _room(client);

    await _pumpItem(tester, client, room);
    expect(find.text('Test Room'), findsOneWidget);
    final tileBefore = tester.widget<ListTile>(find.byType(ListTile));

    // ignore: invalid_use_of_internal_member
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomName,
        stateKey: '',
        senderId: UserId('@alice:example.invalid'),
        content: {'name': 'Renamed Room'},
      ),
    );
    await _pumpItem(tester, client, room);
    final tileAfter = tester.widget<ListTile>(find.byType(ListTile));

    expect(find.text('Renamed Room'), findsOneWidget);
    expect(identical(tileBefore, tileAfter), isFalse);
  });
}
