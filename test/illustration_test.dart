import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_reading_app/features/ai_analysis/data/datasources/illustration_api.dart';
import 'package:interactive_reading_app/features/ai_analysis/data/models/text_analysis_request_model.dart';
import 'package:interactive_reading_app/features/ai_analysis/presentation/widgets/illustration_panel.dart';

void main() {
  const request = TextAnalysisRequestModel(
    selectedText: 'a fox', context: 'I saw a fox. Later it ran away.', book: 'Book',
  );

  testWidgets('polls the same job, excludes later text and displays image', (tester) async {
    final dio = Dio();
    final calls = <String>[];
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIW2P4//8/AwAI/AL+KDvqeAAAAABJRU5ErkJggg==',
    );
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      calls.add('${options.method} ${options.path}');
      if (options.method == 'POST') {
        expect(options.data['context'], 'I saw a fox');
        expect(options.data['selectedText'], 'a fox');
      }
      if (options.path.endsWith('/image')) {
        expect(options.responseType, ResponseType.bytes);
        handler.resolve(Response<Uint8List>(requestOptions: options, data: bytes, statusCode: 200));
        return;
      }
      handler.resolve(Response(requestOptions: options,
          statusCode: calls.length == 1 ? 202 : 200,
          data: {'id': 'abc', 'status': calls.length == 1 ? 'QUEUED' : 'READY'}));
    }));
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: IllustrationPanel(api: IllustrationApi(dio), request: request),
    )));
    expect(calls, isEmpty);
    await tester.tap(find.text('Create illustration'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Queued…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, [
      'POST /api/v1/illustrations',
      'GET /api/v1/illustrations/abc',
      'GET /api/v1/illustrations/abc/image',
    ]);
    expect(find.byType(Image), findsOneWidget);
  });

  test('failed job stops without fetching an image', () async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      expect(options.method, 'POST');
      handler.resolve(Response(requestOptions: options, statusCode: 200,
          data: {'id': 'abc', 'status': 'FAILED'}));
    }));
    await expectLater(IllustrationApi(dio).generate(request, CancelToken(),
        onStatus: (_) {}), throwsFormatException);
  });
}
