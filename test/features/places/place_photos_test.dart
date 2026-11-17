import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/core/utils/either_x.dart';
import 'package:smart_travel_journal/features/places/data/place_photo_remote.dart';
import 'package:smart_travel_journal/features/places/domain/entities/place_photo.dart';
import 'package:smart_travel_journal/features/places/presentation/cubit/place_photos_cubit.dart';
import 'package:smart_travel_journal/features/places/presentation/widgets/place_photo_view.dart';

import '../../helpers/place_event_test_data.dart';

const PlacePhoto photo = PlacePhoto(
  thumbUrl: 'https://upload.wikimedia.org/a.jpg',
  pageUrl: 'https://commons.wikimedia.org/wiki/File:A.jpg',
  license: 'CC BY-SA 4.0',
  author: 'Nguyễn A',
  attribution: 'Ảnh: Nguyễn A · CC BY-SA 4.0 · Wikimedia Commons',
);

Map<String, Object?> photoJson([String thumb = 'https://upload.wikimedia.org/a.jpg']) =>
    <String, Object?>{
      'thumb_url': thumb,
      'page_url': 'https://commons.wikimedia.org/wiki/File:A.jpg',
      'license': 'CC BY-SA 4.0',
      'author': 'Nguyễn A',
      'attribution': 'Ảnh: Nguyễn A · CC BY-SA 4.0 · Wikimedia Commons',
      'method': 'commons_tag',
    };

Either<Failure, PlacePhotosResult> ok(
  Map<String, PlacePhoto?> photos, {
  List<String> pending = const <String>[],
  bool enabled = true,
}) =>
    Right<Failure, PlacePhotosResult>(
      PlacePhotosResult(photos: photos, pending: pending, enabled: enabled),
    );

class FakeSource implements PlacePhotoSource {
  FakeSource(this.handler);

  final FutureOr<Either<Failure, PlacePhotosResult>> Function(List<String> ids, int call) handler;
  final List<List<String>> calls = <List<String>>[];

  @override
  Future<Either<Failure, PlacePhotosResult>> fetch(List<String> ids) async {
    calls.add(List<String>.of(ids));
    return handler(ids, calls.length);
  }
}

class _NoSource implements PlacePhotoSource {
  @override
  Future<Either<Failure, PlacePhotosResult>> fetch(List<String> ids) async =>
      const Right<Failure, PlacePhotosResult>(PlacePhotosResult(photos: <String, PlacePhoto?>{}));
}

class _SeededCubit extends PlacePhotosCubit {
  _SeededCubit(Map<String, PlacePhoto?> resolved) : super(source: _NoSource()) {
    emit(PlacePhotosState(resolved: resolved));
  }
}

void main() {
  group('PlacePhoto.tryFromJson', () {
    test('đọc đủ các trường', () {
      expect(PlacePhoto.tryFromJson(photoJson()), photo);
    });

    test('chỉ nhận đường dẫn ảnh https', () {
      expect(PlacePhoto.tryFromJson(photoJson('http://u/a.jpg')), isNull);
      expect(PlacePhoto.tryFromJson(photoJson('file:///etc/passwd')), isNull);
      expect(PlacePhoto.tryFromJson(photoJson('')), isNull);
    });

    test('thiếu trường tùy chọn thì để rỗng; không phải đối tượng thì null', () {
      final PlacePhoto? p = PlacePhoto.tryFromJson(<String, Object?>{'thumb_url': 'https://u/a.jpg'});
      expect((p?.license, p?.author, p?.attribution, p?.pageUrl), ('', '', '', ''));
      expect(PlacePhoto.tryFromJson('x'), isNull);
      expect(PlacePhoto.tryFromJson(null), isNull);
    });
  });

  group('PlacePhotoRemote', () {
    test('đọc ảnh, địa điểm không có ảnh, ảnh sai và danh sách đang chờ', () async {
      final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{
            'photos': <String, Object?>{
              'a': photoJson(),
              'b': null,
              'c': photoJson('http://khong-an-toan/c.jpg'),
            },
            'pending': <Object?>['d', 5],
            'enabled': true,
          }));

      final r = await PlacePhotoRemote(api.dio).fetch(<String>['a', 'b', 'c', 'd']);

      final PlacePhotosResult res = r.rightOrNull!;
      expect(res.photos, <String, PlacePhoto?>{'a': photo, 'b': null, 'c': null});
      expect(res.pending, <String>['d']);
      expect(res.enabled, isTrue);
      expect(api.requests.single.path, '/places/photos');
      expect((api.requests.single.data as Map<String, Object?>)['ids'], <String>['a', 'b', 'c', 'd']);
    });

    test('máy chủ chưa cấu hình tìm ảnh (enabled=false)', () async {
      final FakeApi api = FakeApi((_) => jsonBody(<String, Object?>{
            'photos': <String, Object?>{}, 'pending': <Object?>[], 'enabled': false,
          }));

      final r = await PlacePhotoRemote(api.dio).fetch(<String>['a']);

      expect(r.rightOrNull?.enabled, isFalse);
    });

    test('phản hồi sai định dạng thì báo lỗi', () async {
      final FakeApi api = FakeApi((_) => jsonBody(<Object?>[1, 2]));

      final r = await PlacePhotoRemote(api.dio).fetch(<String>['a']);

      expect(r.leftOrNull, isA<ServerFailure>());
    });

    test('chưa đăng nhập và mất mạng đều trả lỗi, không ném ngoại lệ', () async {
      final FakeApi unauthorized = FakeApi((_) => jsonBody(<String, Object?>{}, status: 401));
      final FakeApi offline = FakeApi((RequestOptions o) => throw connectionError(o));

      expect((await PlacePhotoRemote(unauthorized.dio).fetch(<String>['a'])).isLeft(), isTrue);
      expect((await PlacePhotoRemote(offline.dio).fetch(<String>['a'])).leftOrNull, isA<NetworkFailure>());
    });
  });

  group('PlacePhotosCubit', () {
    PlacePhotosCubit build(
      FakeSource source, {
      int batchSize = 12,
      int maxAttempts = 3,
    }) =>
        PlacePhotosCubit(
          source: source,
          batchSize: batchSize,
          maxAttempts: maxAttempts,
          retryDelay: Duration.zero,
        );

    test('ghi nhớ cả ảnh lẫn "không có ảnh", và không hỏi lại những gì đã biết', () async {
      final FakeSource source = FakeSource((_, __) => ok(<String, PlacePhoto?>{'a': photo, 'b': null}));
      final PlacePhotosCubit c = build(source);

      await c.request(<String>['a', 'b']);
      await c.request(<String>['a', 'b']);

      expect(c.state.resolved, <String, PlacePhoto?>{'a': photo, 'b': null});
      expect(source.calls, hasLength(1));
      await c.close();
    });

    test('chia theo lô', () async {
      final FakeSource source = FakeSource(
        (List<String> ids, _) => ok(<String, PlacePhoto?>{for (final String i in ids) i: null}),
      );
      final PlacePhotosCubit c = build(source, batchSize: 2);

      await c.request(<String>['a', 'b', 'c', 'd', 'e']);

      expect(source.calls.map((List<String> l) => l.length).toList(), <int>[2, 2, 1]);
      expect(c.state.resolved.length, 5);
      await c.close();
    });

    test('mã trùng chỉ được hỏi một lần', () async {
      final FakeSource source = FakeSource((_, __) => ok(<String, PlacePhoto?>{'a': null}));
      final PlacePhotosCubit c = build(source);

      await c.request(<String>['a', 'a', 'a']);

      expect(source.calls.single, <String>['a']);
      await c.close();
    });

    test('địa điểm đang được máy chủ tìm ở nền: hỏi lại cho tới khi có kết quả', () async {
      final FakeSource source = FakeSource((_, int call) => call == 1
          ? ok(<String, PlacePhoto?>{'a': photo, 'b': null}, pending: <String>['b'])
          : ok(<String, PlacePhoto?>{'b': photo}));
      final PlacePhotosCubit c = build(source);

      await c.request(<String>['a', 'b']);

      expect(source.calls, <List<String>>[<String>['a', 'b'], <String>['b']]);
      expect(c.state.resolved, <String, PlacePhoto?>{'a': photo, 'b': photo});
      await c.close();
    });

    test('hết số lần hỏi lại mà vẫn chờ thì bỏ, lần xin sau hỏi tiếp', () async {
      final FakeSource source = FakeSource(
        (_, __) => ok(<String, PlacePhoto?>{'a': null}, pending: <String>['a']),
      );
      final PlacePhotosCubit c = build(source, maxAttempts: 3);

      await c.request(<String>['a']);

      expect(source.calls, hasLength(3));
      expect(c.state.resolved.containsKey('a'), isFalse);

      await c.request(<String>['a']);

      expect(source.calls, hasLength(6));
      await c.close();
    });

    test('lỗi mạng: không ném lỗi, không hỏi lại ngay, lần xin sau vẫn được', () async {
      bool offline = true;
      final FakeSource source = FakeSource((_, __) => offline
          ? const Left<Failure, PlacePhotosResult>(NetworkFailure('mất mạng'))
          : ok(<String, PlacePhoto?>{'a': photo}));
      final PlacePhotosCubit c = build(source);

      await c.request(<String>['a']);
      expect(c.state.resolved, isEmpty);
      expect(source.calls, hasLength(1));

      offline = false;
      await c.request(<String>['a']);

      expect(c.state.resolved['a'], photo);
      await c.close();
    });

    test('máy chủ chưa cấu hình tìm ảnh: nhận ảnh đã có rồi ngừng hỏi', () async {
      final FakeSource source = FakeSource(
        (_, __) => ok(<String, PlacePhoto?>{'a': photo}, enabled: false),
      );
      final PlacePhotosCubit c = build(source);

      await c.request(<String>['a']);
      await c.request(<String>['b', 'c']);

      expect(c.state.enabled, isFalse);
      expect(c.state.resolved['a'], photo);
      expect(source.calls, hasLength(1));
      await c.close();
    });

    test('hai lần xin cùng lúc cho cùng một mã chỉ gọi một lần', () async {
      final Completer<Either<Failure, PlacePhotosResult>> gate =
          Completer<Either<Failure, PlacePhotosResult>>();
      final FakeSource source = FakeSource((_, __) => gate.future);
      final PlacePhotosCubit c = build(source);

      final Future<void> first = c.request(<String>['a']);
      await pumpEventQueue();
      await c.request(<String>['a']);
      gate.complete(ok(<String, PlacePhoto?>{'a': photo}));
      await first;

      expect(source.calls, hasLength(1));
      expect(c.state.resolved['a'], photo);
      await c.close();
    });

    test('đóng cubit giữa chừng không gây lỗi', () async {
      final Completer<Either<Failure, PlacePhotosResult>> gate =
          Completer<Either<Failure, PlacePhotosResult>>();
      final PlacePhotosCubit c = build(FakeSource((_, __) => gate.future));

      final Future<void> pending = c.request(<String>['a']);
      await pumpEventQueue();
      await c.close();
      gate.complete(ok(<String, PlacePhoto?>{'a': photo}));

      await pending;
    });
  });

  group('PlacePhotoView', () {
    Future<void> pump(WidgetTester tester, Map<String, PlacePhoto?> resolved) {
      return tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: BlocProvider<PlacePhotosCubit>.value(
            value: _SeededCubit(resolved),
            child: const Center(
              child: PlacePhotoView(placeId: 'a', fallback: Icon(Icons.local_cafe)),
            ),
          ),
        ),
      ));
    }

    testWidgets('chưa có ảnh: hiện hình thay thế, không có dòng ghi công', (WidgetTester tester) async {
      await pump(tester, <String, PlacePhoto?>{});

      expect(find.byIcon(Icons.local_cafe), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('photo_credit')), findsNothing);
    });

    testWidgets('đã biết là không có ảnh: cũng hiện hình thay thế', (WidgetTester tester) async {
      await pump(tester, <String, PlacePhoto?>{'a': null});

      expect(find.byIcon(Icons.local_cafe), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('photo_credit')), findsNothing);
    });

    testWidgets('có ảnh: hiện dòng ghi công giấy phép và nguồn', (WidgetTester tester) async {
      await pump(tester, <String, PlacePhoto?>{'a': photo});

      expect(find.text('CC BY-SA 4.0 · Commons'), findsOneWidget);
    });

    testWidgets('chạm dòng ghi công mở đầy đủ tác giả và trang gốc, đóng được', (WidgetTester tester) async {
      await pump(tester, <String, PlacePhoto?>{'a': photo});

      await tester.tap(find.byKey(const ValueKey<String>('photo_credit')));
      await tester.pumpAndSettle();

      expect(find.text('Nguồn ảnh'), findsOneWidget);
      expect(find.textContaining('Nguyễn A'), findsOneWidget);
      expect(find.textContaining('commons.wikimedia.org'), findsOneWidget);

      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();

      expect(find.text('Nguồn ảnh'), findsNothing);
    });
  });
}
