import 'package:flutter/material.dart';
import '../../../../app/strings.dart';

import '../../domain/repositories/translation_repository.dart';

class TranslationHeart extends StatefulWidget {
  const TranslationHeart({super.key, required this.repository, required this.phrase});
  final TranslationRepository repository;
  final Phrase phrase;

  @override
  State<TranslationHeart> createState() => _TranslationHeartState();
}

class _TranslationHeartState extends State<TranslationHeart> {
  SavedPhrase? _saved;
  bool _busy = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _update(false);
  }

  Future<void> _update(bool toggle) async {
    final repo = widget.repository;
    final phrase = widget.phrase;
    final saved = _saved;
    setState(() => _busy = true);
    try {
      if (!toggle || _failed) {
        final items = await repo.list(refresh: _failed);
        _saved = items.where((e) => matches(e.phrase, phrase)).firstOrNull;
      } else if (saved == null) {
        _saved = await repo.save(phrase);
      } else {
        await repo.remove(saved);
        _saved = null;
      }
      _failed = false;
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: _busy ? null : () => _update(true),
    icon: _busy
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : Icon(_failed ? Icons.refresh : _saved == null ? Icons.favorite_border : Icons.favorite),
    label: Text(_failed ? context.tr('Обновить словарь') : _busy ? context.tr('Словарь…')
        : _saved != null ? context.tr('В словаре') : widget.repository.guest
            ? context.tr('Сохранить на устройстве') : context.tr('В словарь')),
  );
}
