import 'package:chorus_mobile/core/network/chorus_api.dart';
import 'package:chorus_mobile/core/storage/local_database.dart';
import 'package:chorus_mobile/core/storage/session_store.dart';
import 'package:chorus_mobile/features/catalog/score_catalog_screen.dart';
import 'package:chorus_mobile/features/downloads/downloads_screen.dart';
import 'package:chorus_mobile/features/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  ChorusApi fakeApi() => ChorusApi(
    sessionStore: const SessionStore(),
    client: MockClient((_) async => http.Response('{}', 200)),
  );

  testWidgets('HomeScreen cards navigate when tapped', (tester) async {
    var concertsTapped = false;
    final db = LocalDatabase();
    final api = fakeApi();

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          api: api,
          database: db,
          onLogout: () {},
          onPrepareConcerts: () => concertsTapped = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Preparar conciertos'));
    await tester.pump();
    expect(concertsTapped, isTrue);

    await tester.tap(find.text('Trabajar con partituras'));
    await tester.pumpAndSettle();
    expect(find.byType(ScoreCatalogScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    final downloadsCard = find.text('Contenido descargado');
    await tester.ensureVisible(downloadsCard);
    await tester.pumpAndSettle();
    await tester.tap(downloadsCard);
    await tester.pumpAndSettle();
    expect(find.byType(DownloadsScreen), findsOneWidget);
  });
}
