import 'package:flutter/material.dart';
import '../../../../app/strings.dart';

import '../../domain/repositories/translation_repository.dart';

String _excerpt(Phrase phrase) {
  final spaces = RegExp(r'\s+');
  final text = phrase.context.trim().replaceAll(spaces, ' ');
  final selection = phrase.text.trim().replaceAll(spaces, ' ');
  if (text.isEmpty || text == selection || selection.isEmpty) return '';

  final match = RegExp(RegExp.escape(selection), caseSensitive: false).firstMatch(text);
  if (match == null) {
    final words = text.split(' ');
    return words.length <= 12 ? text : '${words.take(12).join(' ')}…';
  }

  const side = 5;
  final words = RegExp(r'\S+');
  final before = words.allMatches(text.substring(0, match.start)).toList();
  final after = words.allMatches(text, match.end).take(side + 1).toList();
  final start = before.length > side ? before[before.length - side].start : 0;
  final end = after.length > side ? after[side - 1].end : text.length;
  return '${start > 0 ? '…' : ''}${text.substring(start, end)}${end < text.length ? '…' : ''}';
}

class DictionaryPage extends StatefulWidget {
  const DictionaryPage({super.key, required this.repository, required this.local});
  final TranslationRepository repository;
  final TranslationRepository local;

  @override
  State<DictionaryPage> createState() => _DictionaryPageState();
}

class _DictionaryPageState extends State<DictionaryPage> {
  List<SavedPhrase> _items = [];
  List<SavedPhrase> _guest = [];
  String _query = '';
  bool _busy = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([Future<void> Function()? action]) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action?.call();
      _items = await widget.repository.list(refresh: true);
      if (!widget.repository.guest) {
        _guest = await widget.local.list();
      }
      _error = false;
    } catch (_) {
      _error = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(SavedPhrase item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Убрать из словаря?')),
        content: Text(item.phrase.text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('Отмена'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.tr('Убрать'))),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _load(() => widget.repository.remove(item));
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _items.where((item) {
      final p = item.phrase;
      return [p.text, p.translation, p.title, p.author].any(
        (s) => s.toLowerCase().contains(_query),
      );
    }).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Мой словарь')),
        actions: [
          IconButton(onPressed: _busy ? null : () => _load(),
              tooltip: context.tr('Обновить'), icon: const Icon(Icons.refresh)),
        ],
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: visible.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.repository.guest)
                    Text(context.tr('Гостевой словарь хранится на этом устройстве.')),
                  if (_guest.isNotEmpty)
                    ExpansionTile(
                      title: Text(context.tr('Перенести из гостевого словаря ({0})', [_guest.length])),
                      children: [
                        for (final entry in _guest)
                          ListTile(
                            title: Text(entry.phrase.text),
                            subtitle: Text(entry.phrase.translation),
                            trailing: IconButton(
                              tooltip: context.tr('Перенести в аккаунт'),
                              icon: const Icon(Icons.cloud_upload_outlined),
                              onPressed: _busy ? null : () => _load(() async {
                                await widget.repository.save(entry.phrase, fromGuest: entry);
                                await widget.local.remove(entry);
                              }),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: context.tr('Фраза, перевод или книга'),
                    ),
                    onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
                  ),
                  const SizedBox(height: 16),
                  if (_busy) const LinearProgressIndicator()
                  else if (_error)
                    TextButton(onPressed: () => _load(),
                        child: Text(context.tr('Не удалось обновить словарь. Повторить')))
                  else if (visible.isEmpty)
                    Text(_query.isEmpty
                        ? context.tr('Нажмите на сердечко в разборе фразы, чтобы сохранить перевод.')
                        : context.tr('Совпадений нет')),
                ],
              );
            }
            final item = visible[index - 1];
            final phrase = item.phrase;
            final excerpt = _excerpt(phrase);
            return Card(
              key: ValueKey(item.id),
              child: ExpansionTile(
                title: Text(phrase.text),
                subtitle: Text(phrase.translation),
                leading: IconButton(
                  icon: const Icon(Icons.favorite),
                  tooltip: context.tr('Убрать из словаря'),
                  onPressed: _busy ? null : () => _remove(item),
                ),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  if (phrase.explanation.isNotEmpty) SelectableText(phrase.explanation),
                  if (excerpt.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: SelectableText(excerpt,
                          style: const TextStyle(fontStyle: FontStyle.italic)),
                    ),
                  Text([phrase.title, phrase.author].where((s) => s.isNotEmpty).join(' · '),
                      style: Theme.of(context).textTheme.labelMedium),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
