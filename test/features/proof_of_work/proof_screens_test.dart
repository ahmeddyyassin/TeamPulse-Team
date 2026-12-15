import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:teampulse_1/core/services/location_service.dart';
import 'package:teampulse_1/core/services/supabase_service.dart';
import 'package:teampulse_1/features/proof_of_work/screens/proof_map_screen.dart';
import 'package:teampulse_1/features/proof_of_work/screens/review_proofs_screen.dart';
import 'package:teampulse_1/features/proof_of_work/screens/submit_proof_screen.dart';

import '../../helpers/fake_auth.dart';
import 'fakes.dart';

void main() {
  late FakeAuth auth;
  late FakeProofRepository repository;

  setUp(() {
    auth = FakeAuth()..logIn();
    repository = FakeProofRepository();
  });

  /// Opens [screen] on top of a "Home" page, as the app does with push.
  Future<void> open(WidgetTester tester, Widget screen) async {
    // A tall phone-like screen, so the photo doesn't push buttons off it.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Home')),
        ),
        GoRoute(path: '/screen', builder: (_, _) => screen),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SupabaseService>.value(value: auth),
          Provider<LocationService>.value(value: FakeLocationService()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    router.push('/screen');
    await tester.pumpAndSettle();
  }

  group('SubmitProofScreen', () {
    testWidgets('take photo, then submit, then return to the task',
        (tester) async {
      await open(
        tester,
        SubmitProofScreen(
          taskId: 't1',
          repository: repository,
          takePhoto: () async => Uint8List.fromList(_tinyPng),
        ),
      );

      final submit = find.widgetWithText(FilledButton, 'Submit proof');
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();
      expect(find.text('Location added'), findsOneWidget);

      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(repository.submitted, hasLength(1));
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Proof submitted for review.'), findsOneWidget);
    });

    testWidgets('a task assigned to someone else shows why', (tester) async {
      repository.task = makeTask(assigneeId: 'someone-else');
      await open(
        tester,
        SubmitProofScreen(taskId: 't1', repository: repository),
      );
      expect(find.textContaining('Only the person this task is assigned to'),
          findsOneWidget);
      expect(find.text('Take photo'), findsNothing);
    });
  });

  group('ReviewProofsScreen', () {
    testWidgets('members see "no access"', (tester) async {
      repository.leader = false;
      await open(
        tester,
        ReviewProofsScreen(projectId: 'p1', repository: repository),
      );
      expect(find.text('Only project leaders can review proofs.'),
          findsOneWidget);
    });

    testWidgets('rejecting needs a reason', (tester) async {
      repository.projectProofs = [makeProjectProof()];
      await open(
        tester,
        ReviewProofsScreen(projectId: 'p1', repository: repository),
      );
      expect(find.text('Paint the wall'), findsOneWidget);
      expect(find.textContaining('Sara Ali'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Reject'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
      await tester.pumpAndSettle();
      expect(find.text('Reason is required'), findsOneWidget);
      expect(repository.reviews, isEmpty);

      await tester.enterText(find.byType(TextFormField), 'Too dark');
      await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
      await tester.pumpAndSettle();
      expect(repository.reviews.single['note'], 'Too dark');
      expect(find.text('No proofs are waiting for review.'), findsOneWidget);
    });

    testWidgets('approve', (tester) async {
      repository.projectProofs = [makeProjectProof()];
      await open(
        tester,
        ReviewProofsScreen(projectId: 'p1', repository: repository),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
      await tester.pumpAndSettle();
      expect(repository.reviews.single['approve'], isTrue);
      expect(find.textContaining('approved: the task is done'), findsOneWidget);
    });
  });

  group('Proof map', () {
    testWidgets('no proofs: explains instead of an empty map', (tester) async {
      await open(
        tester,
        ProofMapScreen(projectId: 'p1', repository: repository),
      );
      expect(find.textContaining('No proofs yet'), findsOneWidget);
    });

    test('fits every proof; a single place needs no bounds', () {
      expect(ProofMap.boundsOf([makeProjectProof()]), isNull);

      final bounds = ProofMap.boundsOf([
        makeProjectProof(id: 'a', latitude: 30),
        makeProjectProof(id: 'b', latitude: 31),
      ])!;
      expect(bounds.southwest, const LatLng(30, 31.2357));
      expect(bounds.northeast, const LatLng(31, 31.2357));
    });
  });
}

/// A 1×1 transparent PNG, so Image.memory has a real image to decode.
const _tinyPng = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];
