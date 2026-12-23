import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../models/text_analysis_request_model.dart';

class IllustrationApi {
  const IllustrationApi(this._dio);

  final Dio _dio;
  static const _path = '/api/v1/illustrations';

  Future<Uint8List> generate(
    TextAnalysisRequestModel request,
    CancelToken cancel, {
    required void Function(String) onStatus,
  }) async {
    final selection = request.selectedText.replaceAll(RegExp(r'\s+'), ' ').trim();
    final index = request.context.indexOf(selection);
    final passage = index < 0
        ? selection
        : request.context.substring(0, index + selection.length);
    var response = await _dio.post<dynamic>(
      _path,
      data: {
        ...request.toJson(),
        'context': passage,
        'style': 'BOOK',
        'size': 'SQUARE',
      },
      cancelToken: cancel,
    );
    final location = response.headers.value('location');
    final id = response.data?['id'] ?? Uri.tryParse(location ?? '')?.pathSegments.lastOrNull;
    if (id is! String || !RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(id)) {
      throw const FormatException('Некорректный ответ сервера');
    }
    final path = '$_path/$id';
    final timer = Stopwatch()..start();
    while (true) {
      final status = response.data?['status'];
      if (status == 'READY') break;
      if (status == 'FAILED') {
        throw const FormatException('Сервер не смог создать иллюстрацию');
      }
      if (status != 'QUEUED' && status != 'GENERATING' &&
          !(status == null && response.statusCode == 202)) {
        throw const FormatException('Неизвестный статус иллюстрации');
      }
      if (timer.elapsed >= const Duration(minutes: 3)) {
        throw const FormatException('Генерация ещё идёт. Проверьте позже');
      }
      onStatus(status == 'GENERATING' ? 'Создаём иллюстрацию…' : 'В очереди…');
      final seconds = int.tryParse(response.headers.value('retry-after') ?? '') ?? 3;
      await Future<void>.delayed(Duration(seconds: seconds.clamp(1, 30)));
      if (cancel.isCancelled) throw cancel.cancelError!;
      response = await _dio.get<dynamic>(path, cancelToken: cancel);
    }
    onStatus('Загружаем иллюстрацию…');
    final image = await _dio.get<List<int>>(
      '$path/image',
      options: Options(responseType: ResponseType.bytes, headers: {'Accept': '*/*'}),
      cancelToken: cancel,
    );
    final bytes = image.data;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('Сервер вернул пустое изображение');
    }
    return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  }
}
