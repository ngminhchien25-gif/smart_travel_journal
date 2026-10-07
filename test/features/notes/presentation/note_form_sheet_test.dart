import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

import 'package:smart_travel_journal/core/error/failures.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note.dart';
import 'package:smart_travel_journal/features/notes/domain/entities/note_category.dart';
import 'package:smart_travel_journal/features/notes/domain/services/note_image_service.dart';
import 'package:smart_travel_journal/features/notes/domain/usecases/create_note.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_cubit.dart';
import 'package:smart_travel_journal/features/notes/presentation/cubit/notes_state.dart';
import 'package:smart_travel_journal/features/notes/presentation/widgets/note_form_sheet.dart';

class MockNotesCubit extends MockCubit<NotesState> implements NotesCubit {}

class FakeNoteImageService implements NoteImageService {
  FakeNoteImageService(this.toPick);

  final List<String> toPick;
  final List<String> deleted = <String>[];

  @override
  Future<Either<Failure, String?>> pick(ImageSourceKind source) async =>
      Right<Failure, String?>(toPick.isEmpty ? null : toPick.removeAt(0));

  @override
  Future<void> delete(String path) async => deleted.add(path);
}

Note buildNote({List<String> images = const <String>[]}) {
  final DateTime t = DateTime.utc(2026, 10, 4);
  return Note(
    id: 'n1',
    title: 'Cà phê muối',
    content: 'Ngon',
    category: NoteCategory.cafe,
    rating: 4,
    position: const LatLng(10.7769, 106.7009),
    imagePaths: images,
    createdAt: t,
    updatedAt: t,
  );
}

void main() {
  late MockNotesCubit cubit;
  late FakeNoteImageService images;

  setUpAll(() {
    registerFallbackValue(const CreateNoteParams(
      title: 'x',
      category: NoteCategory.other,
      position: LatLng(0, 0),
    ));
    registerFallbackValue(buildNote());
  });

  setUp(() {
    cubit = MockNotesCubit();
    whenListen(cubit, const Stream<NotesState>.empty(),
        initialState: const NotesState());
    when(() => cubit.create(any())).thenAnswer((_) async => null);
    when(() => cubit.update(any())).thenAnswer((_) async => null);
  });

  Future<void> pumpForm(
    WidgetTester tester, {
    Note? note,
    List<String> toPick = const <String>[],
    String? journeyId,
  }) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    images = FakeNoteImageService(List<String>.of(toPick));
    await tester.pumpWidget(MaterialApp(
      home: RepositoryProvider<NoteImageService>.value(
        value: images,
        child: BlocProvider<NotesCubit>.value(
          value: cubit,
          child: Scaffold(
            body: NoteFormSheet(
              position: const LatLng(10.7769, 106.7009),
              note: note,
              journeyId: journeyId,
            ),
          ),
        ),
      ),
    ));
  }

  Future<void> addImageFromGallery(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Thêm ảnh'));
    await tester.pumpAndSettle(); 
    await tester.tap(find.text('Thư viện'));
    await tester.pumpAndSettle(); 
  }

  Future<void> tapSave(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Lưu'));
    await tester.tap(find.text('Lưu'));
    await tester.pump();
  }

  group('tạo mới', () {
    testWidgets('hiện tiêu đề "Ghi chú mới" và chưa có ảnh', (tester) async {
      await pumpForm(tester);
      expect(find.text('Ghi chú mới'), findsOneWidget);
      expect(find.byTooltip('Xóa ảnh'), findsNothing);
      expect(find.byTooltip('Thêm ảnh'), findsOneWidget);
    });

    testWidgets('chọn ảnh rồi lưu: create nhận đúng imagePaths', (tester) async {
      await pumpForm(tester, toPick: <String>['/data/note_images/a.jpg']);

      await tester.enterText(find.byType(TextField).first, 'Quán A');
      await addImageFromGallery(tester);
      expect(find.byTooltip('Xóa ảnh'), findsOneWidget);

      await tapSave(tester);

      final CreateNoteParams p =
          verify(() => cubit.create(captureAny())).captured.single
              as CreateNoteParams;
      expect(p.title, 'Quán A');
      expect(p.imagePaths, <String>['/data/note_images/a.jpg']);
      expect(images.deleted, isEmpty);
    });

    testWidgets('người dùng hủy chọn ảnh: không thêm gì', (tester) async {
      await pumpForm(tester); 
      await addImageFromGallery(tester);
      expect(find.byTooltip('Xóa ảnh'), findsNothing);
    });

    testWidgets('gỡ ảnh vừa chọn: file bị xóa ngay', (tester) async {
      await pumpForm(tester, toPick: <String>['/data/note_images/a.jpg']);
      await addImageFromGallery(tester);

      await tester.tap(find.byTooltip('Xóa ảnh'));
      await tester.pump();

      expect(images.deleted, <String>['/data/note_images/a.jpg']);
      expect(find.byTooltip('Xóa ảnh'), findsNothing);
    });

    testWidgets('đóng form không lưu: dọn ảnh vừa chọn', (tester) async {
      await pumpForm(tester, toPick: <String>['/data/note_images/a.jpg']);
      await addImageFromGallery(tester);

      await tester.pumpWidget(const SizedBox.shrink());

      expect(images.deleted, <String>['/data/note_images/a.jpg']);
    });

    testWidgets('create trả lỗi: hiện thông báo, giữ form, không xóa ảnh',
        (tester) async {
      when(() => cubit.create(any()))
          .thenAnswer((_) async => 'Tiêu đề không được để trống');
      await pumpForm(tester, toPick: <String>['/data/note_images/a.jpg']);
      await addImageFromGallery(tester);

      await tapSave(tester);
      await tester.pump();

      expect(find.text('Tiêu đề không được để trống'), findsOneWidget);
      expect(images.deleted, isEmpty);
    });

    testWidgets('đang ghi hành trình: hiện gợi ý và create nhận journeyId',
        (tester) async {
      await pumpForm(tester, journeyId: 'j1');
      expect(find.text('Sẽ gắn vào hành trình đang ghi'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Quán A');
      await tapSave(tester);

      final CreateNoteParams p =
          verify(() => cubit.create(captureAny())).captured.single
              as CreateNoteParams;
      expect(p.journeyId, 'j1');
    });

    testWidgets('không có hành trình: không hiện gợi ý, journeyId null',
        (tester) async {
      await pumpForm(tester);
      expect(find.text('Sẽ gắn vào hành trình đang ghi'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'Quán A');
      await tapSave(tester);

      final CreateNoteParams p =
          verify(() => cubit.create(captureAny())).captured.single
              as CreateNoteParams;
      expect(p.journeyId, isNull);
    });
  });

  group('sửa', () {
    testWidgets('điền sẵn dữ liệu của ghi chú', (tester) async {
      await pumpForm(tester, note: buildNote());

      expect(find.text('Sửa ghi chú'), findsOneWidget);
      expect(find.text('Cà phê muối'), findsOneWidget);
      expect(find.text('Ngon'), findsOneWidget);
    });

    testWidgets('lưu gọi update với tiêu đề mới, giữ id', (tester) async {
      await pumpForm(tester, note: buildNote());

      await tester.enterText(find.byType(TextField).first, 'Tên mới');
      await tapSave(tester);

      final Note n =
          verify(() => cubit.update(captureAny())).captured.single as Note;
      expect(n.id, 'n1');
      expect(n.title, 'Tên mới');
      verifyNever(() => cubit.create(any()));
    });

    testWidgets('xóa nội dung -> content = null', (tester) async {
      await pumpForm(tester, note: buildNote());

      await tester.enterText(find.byType(TextField).at(1), '   ');
      await tapSave(tester);

      final Note n =
          verify(() => cubit.update(captureAny())).captured.single as Note;
      expect(n.content, isNull);
    });

    testWidgets('gỡ ảnh gốc: chỉ xóa file SAU khi lưu thành công',
        (tester) async {
      await pumpForm(tester, note: buildNote(images: <String>['/data/a.jpg']));

      await tester.tap(find.byTooltip('Xóa ảnh'));
      await tester.pump();
      expect(images.deleted, isEmpty, reason: 'chưa lưu thì chưa được xóa file');

      await tapSave(tester);
      await tester.pump();

      expect(images.deleted, <String>['/data/a.jpg']);
    });

    testWidgets('gỡ ảnh gốc rồi hủy form: ảnh gốc còn nguyên', (tester) async {
      await pumpForm(tester, note: buildNote(images: <String>['/data/a.jpg']));

      await tester.tap(find.byTooltip('Xóa ảnh'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());

      expect(images.deleted, isEmpty);
    });

    testWidgets('đủ 5 ảnh: ẩn nút thêm ảnh', (tester) async {
      await pumpForm(
        tester,
        note: buildNote(
          images: List<String>.generate(5, (int i) => '/data/$i.jpg'),
        ),
      );
      expect(find.byTooltip('Thêm ảnh'), findsNothing);
      expect(find.byTooltip('Xóa ảnh'), findsNWidgets(5));
    });
  });
}