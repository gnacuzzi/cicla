import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_controller.dart';
import 'package:cicla_mobile/src/history/medical_history_state.dart';
import 'package:cicla_mobile/src/history/paged_studies_view.dart';
import 'package:cicla_mobile/src/history/study_page_controller.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('pages preserve filters, server totals and result counts with one request in flight', () async {
    final requests = <http.Request>[];
    final pending = Completer<http.Response>();
    final api = client((r) {
      requests.add(r);
      return requests.length == 1
          ? page([1, 2], next: 'next', total: 40)
          : pending.future;
    });
    final c = StudyPageController(apiClient: api);
    addTearDown(c.dispose);
    final filters = MedicalHistoryFilters(
      dateRange: MedicalHistoryDateRange(
        from: DateTime(2026, 9, 1),
        to: DateTime(2026, 9, 30),
      ),
      studyCategories: {MedicalHistoryStudyCategory.bloodAnalysis},
    );
    await c.load(filters);
    final first = c.loadMore();
    await c.loadMore();
    await Future<void>.delayed(Duration.zero);
    expect(requests, hasLength(2));
    expect(c.items.map((r) => r.id), [1, 2]);
    expect(c.total, 40);
    expect(c.items.first.meta, contains('15 resultados'));
    expect(requests.last.url.path, '/api/medical-history/studies');
    expect(requests.last.url.queryParameters, {
      'from': '2026-09-01',
      'to': '2026-09-30',
      'categories': 'BLOOD_ANALYSIS',
      'limit': '20',
      'cursor': 'next',
    });
    expect(requests.last.headers['Authorization'], 'Bearer synthetic-session');
    pending.complete(page([3], total: 40));
    await first;
    expect(c.items.map((r) => r.id), [1, 2, 3]);
    expect(c.total, 40); // Never replaced by loaded length.
    await c.loadMore();
    expect(requests, hasLength(2));
  });

  test(
    'load-more failure retains rows and retries the same continuation',
    () async {
      var calls = 0;
      final cursors = <String?>[];
      final c = StudyPageController(
        apiClient: client((r) {
          calls++;
          cursors.add(r.url.queryParameters['cursor']);
          return calls == 1
              ? page([1], next: 'same', total: 2)
              : calls == 2
              ? http.Response('', 500)
              : page([2], total: 2);
        }),
      );
      addTearDown(c.dispose);
      await c.load();
      await c.loadMore();
      expect(c.items.single.id, 1);
      expect(c.moreFailed, isTrue);
      await c.loadMore();
      expect(c.items.map((r) => r.id), [1, 2]);
      expect(c.moreFailed, isFalse);
      expect(cursors, [null, 'same', 'same']);
    },
  );

  for (final fail in [true, false]) {
    test(
      'a stale ${fail ? 'failure' : 'success'} cannot replace a changed filter',
      () async {
        final old = Completer<http.Response>();
        var calls = 0;
        final c = StudyPageController(
          apiClient: client(
            (r) => ++calls == 1 ? old.future : page([9], total: 1),
          ),
        );
        addTearDown(c.dispose);
        final previous = c.load();
        await c.load(
          MedicalHistoryFilters(
            studyCategories: {MedicalHistoryStudyCategory.ultrasound},
          ),
        );
        old.complete(
          fail ? http.Response('', 500) : page([1], next: 'old', total: 100),
        );
        await previous;
        expect(c.items.single.id, 9);
        expect(c.total, 1);
        expect(c.failed, isFalse);
        expect(c.nextCursor, isNull);
      },
    );
  }

  test(
    'session replacement clears loaded data and rejects the old response',
    () async {
      final old = Completer<http.Response>();
      var calls = 0;
      final api = client(
        (r) => ++calls == 1
            ? page([1], next: 'old', total: 10)
            : calls == 2
            ? old.future
            : page([99], total: 1),
      );
      final c = StudyPageController(apiClient: api);
      addTearDown(c.dispose);
      await c.load();
      final pending = c.loadMore();
      api.setAccessToken('new-synthetic-session');
      expect(c.items, isEmpty);
      expect(c.total, 0);
      expect(c.nextCursor, isNull);
      await c.load();
      old.complete(page([2], total: 10));
      await pending;
      expect(c.items.single.id, 99);
      expect(c.total, 1);
    },
  );

  test(
    'refresh reflects edits and deletion and preserves selected filters',
    () async {
      var values = [3, 2, 1];
      final c = StudyPageController(
        apiClient: client((r) => page(values, total: values.length)),
      );
      addTearDown(c.dispose);
      final filters = MedicalHistoryFilters(
        studyCategories: {MedicalHistoryStudyCategory.bloodAnalysis},
      );
      await c.load(filters);
      values = [
        1,
        3,
      ]; // The server reordered an edited study and removed another one.
      await c.load();
      expect(c.filters, same(filters));
      expect(c.items.map((r) => r.id), [1, 3]);
      expect(c.total, 2);
    },
  );

  test(
    'identical first loads are deduplicated and dispose ignores completion',
    () async {
      final response = Completer<http.Response>();
      var calls = 0;
      final c = StudyPageController(
        apiClient: client((r) {
          calls++;
          return response.future;
        }),
      );
      final first = c.load();
      final second = c.load();
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1);
      c.dispose();
      response.complete(page([1], total: 1));
      await Future.wait([first, second]);
      expect(c.items, isEmpty);
    },
  );

  test('summary uses three projected studies while retaining full clinical data and totals', () async {
    final requests = <http.Request>[];
    final api = client((r) {
      requests.add(r);
      return response({
        'currentContraceptive': null,
        'menstruations': [],
        'biomarkers': [],
        'studySummaries': [
          for (final id in [3, 2, 1]) row(id),
        ],
        'studyCount': 100,
        'pendingCount': 4,
      });
    });
    final c = MedicalHistoryController(apiClient: api);
    addTearDown(c.dispose);
    await c.load();
    expect(requests.single.url.path, '/api/medical-history/summary');
    expect(c.state.view!.studies, hasLength(3));
    expect(c.state.view!.studyCount, 100);
    api.setAccessToken(null);
    expect(c.state.view, isNull);
  });

  test('API preserves pagination validation codes and supports server-side evolution dates', () async {
    final api = client(
      (r) => response({
        'code': 'INVALID_REQUEST',
        'message': 'Invalid cursor',
        'fieldErrors': {},
      }, status: 400),
    );
    await expectLater(
      api.getStudyPage(cursor: 'bad'),
      throwsA(
        isA<CiclaApiException>()
            .having((e) => e.errorCode, 'code', 'INVALID_REQUEST')
            .having((e) => e.statusCode, 'status', 400),
      ),
    );
    late http.Request captured;
    final filtered = client((r) {
      captured = r;
      return response({
        'biomarker': {'code': 'G', 'displayName': 'G'},
        'measurements': [],
        'series': [],
      });
    });
    await filtered.getBiomarkerEvolution(
      'G',
      from: DateTime(2026, 9, 1),
      to: DateTime(2026, 9, 30),
    );
    expect(captured.url.queryParameters, {
      'from': '2026-09-01',
      'to': '2026-09-30',
    });
  });

  testWidgets(
    'scroll loads more, exposes a retry without clearing rows, and reloads after opening a study',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var calls = 0;
      var firstRows = List.generate(20, (i) => 20 - i);
      final c = StudyPageController(
        apiClient: client((r) {
          calls++;
          if (r.url.queryParameters['cursor'] == null) {
            return page(
              firstRows,
              next: firstRows.length > 2 ? 'more' : null,
              total: firstRows.length > 2 ? 22 : 2,
            );
          }
          return calls == 2
              ? http.Response('', 500)
              : page([22, 21], total: 22);
        }),
      );
      addTearDown(c.dispose);
      await c.load();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildCiclaTheme(),
          home: Scaffold(
            body: PagedStudiesView(
              controller: c,
              header: () => [Text('${c.total} estudios')],
              onOpen: (entry) async {
                firstRows = [19, 18];
              },
            ),
          ),
        ),
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(c.items, hasLength(20));
      expect(c.moreFailed, isTrue);
      await tester.ensureVisible(find.byKey(const Key('retry-more-studies')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('retry-more-studies')));
      await tester.pumpAndSettle();
      expect(c.items, hasLength(22));
      expect(c.nextCursor, isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 5000));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('blood-analysis-20')));
      await tester.pumpAndSettle();
      expect(c.items.map((r) => r.id), [19, 18]);
      expect(tester.takeException(), isNull);
    },
  );
}

CiclaApiClient client(FutureOr<http.Response> Function(http.Request) reply) =>
    CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((r) async => reply(r)),
    )..setAccessToken('synthetic-session');
http.Response response(Object data, {int status = 200}) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
http.Response page(List<int> ids, {String? next, int? total}) => response({
  'items': ids.map(row).toList(),
  'total': total ?? ids.length,
  'nextCursor': next,
  'pendingCount': 2,
});
Map<String, dynamic> row(int id) => {
  'type': 'BLOOD_ANALYSIS',
  'id': id,
  'date': '2026-09-01',
  'document': {
    'id': id,
    'fileName': 'synthetic.pdf',
    'contentType': 'application/pdf',
    'sizeBytes': 6,
  },
  'resultCount': 15,
  'otherStudy': null,
};
