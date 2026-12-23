import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../../app/strings.dart';

import '../../data/datasources/illustration_api.dart';
import '../../data/models/text_analysis_request_model.dart';

class IllustrationPanel extends StatefulWidget {
  const IllustrationPanel({super.key, required this.api, required this.request});

  final IllustrationApi api;
  final TextAnalysisRequestModel request;

  @override
  State<IllustrationPanel> createState() => _IllustrationPanelState();
}

class _IllustrationPanelState extends State<IllustrationPanel> {
  CancelToken? _active;
  Uint8List? _image;
  String? _error;
  String _status = '';

  @override
  void dispose() {
    _active?.cancel();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_active != null) return;
    final token = CancelToken();
    setState(() {
      _active = token;
      _error = null;
      _image = null;
      _status = 'Запрашиваем иллюстрацию…';
    });
    try {
      _image = await widget.api.generate(widget.request, token, onStatus: (status) {
        if (mounted) setState(() => _status = status);
      });
    } on FormatException catch (error) {
      _error = error.message;
    } on DioException catch (error) {
      _error = switch (error.response?.statusCode) {
        429 => 'Лимит иллюстраций исчерпан. Попробуйте позже',
        401 || 403 => 'Сервер отклонил сессию. Повторите запрос',
        400 => 'Сервер отклонил фрагмент. Попробуйте другое выделение',
        _ => 'Не удалось загрузить иллюстрацию',
      };
    } catch (_) {
      _error = 'Не удалось создать иллюстрацию';
    } finally {
      if (mounted) setState(() => _active = null);
    }
  }

  Widget _retry(String message) => Column(
    children: [
      Text(context.uiMessage(message)),
      TextButton.icon(onPressed: _generate, icon: const Icon(Icons.refresh),
          label: Text(context.tr('Повторить'))),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (_active != null) {
      return Column(children: [
        const LinearProgressIndicator(),
        const SizedBox(height: 8),
        Text(context.uiMessage(_status)),
      ]);
    }
    if (_error != null) return _retry(_error!);
    final image = _image;
    if (image == null) {
      return OutlinedButton.icon(
        onPressed: _generate,
        icon: const Icon(Icons.auto_awesome_outlined),
        label: Text(context.tr('Создать иллюстрацию')),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.memory(
        image,
        width: double.infinity,
        fit: BoxFit.contain,
        semanticLabel: context.tr('Иллюстрация к выделенному фрагменту'),
        errorBuilder: (context, error, stack) => _retry(context.tr('Не удалось открыть изображение')),
      ),
    );
  }
}
