import 'package:flutter/material.dart';
import '../../../../app/strings.dart';
import 'package:provider/provider.dart';

import '../../domain/entities/book.dart';
import '../../domain/repositories/reading_repository.dart';
import '../viewmodels/library_view_model.dart';

class ReadingHistoryPage extends StatefulWidget {
  const ReadingHistoryPage({super.key});

  @override
  State<ReadingHistoryPage> createState() => _ReadingHistoryPageState();
}

class _ReadingHistoryPageState extends State<ReadingHistoryPage> {
  Map<String, String> get labels => {
    'READING': context.tr('Читаю'),
    'FINISHED': context.tr('Прочитано'),
    'ABANDONED': context.tr('Брошено'),
  };

  String _status = 'READING';
  late Future<ReadingOverview> _overview;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _overview = context.read<LibraryViewModel>().reading.history(_status);
  }

  void _reload() {
    setState(() {
      _overview = context.read<LibraryViewModel>().reading.history(_status);
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _reload();
    } on RestartIncomplete {
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.tr('Прежнее прочтение остановлено. Проверьте историю перед повторной попыткой.')),
      ));
    } catch (_) {
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.tr('Синхронизация не завершена. Обновите данные и повторите.')),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _bookAction(AccountBook book, {required bool delete}) async {
    final library = context.read<LibraryViewModel>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(delete
            ? dialog.tr('Удалить книгу из аккаунта?')
            : dialog.tr('Начать новое прочтение?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(book.title, maxLines: 3, overflow: TextOverflow.ellipsis,
                style: Theme.of(dialog).textTheme.titleMedium),
            const SizedBox(height: 12),
            Text(delete
                ? dialog.tr('История чтения этой книги будет удалена. Файл на устройстве и переводы в словаре сохранятся.')
                : book.status == 'READING'
                    ? dialog.tr('Текущее прочтение останется в истории со статусом «Брошено». Новое начнётся с первой страницы.')
                    : dialog.tr('Книга откроется с начала. Предыдущие прочтения останутся в истории.')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(dialog.tr('Отмена')),
          ),
          FilledButton(
            style: delete ? FilledButton.styleFrom(
              backgroundColor: Theme.of(dialog).colorScheme.error,
              foregroundColor: Theme.of(dialog).colorScheme.onError,
            ) : null,
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(delete ? dialog.tr('Удалить') : dialog.tr('Читать заново')),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    await _run(() async {
      if (delete) {
        await library.reading.deleteFromAccount(book);
      } else {
        await library.reading.startAgain(book);
        _status = 'READING';
        await library.loadBooks();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(delete ? context.tr('Книга удалена из аккаунта')
            : context.tr('Новое прочтение начато')),
      ));
    });
  }

  Future<void> _sync(Book book) async {
    final library = context.read<LibraryViewModel>();
    try {
      await library.syncBook(book);
    } on SyncConflict {
      if (!mounted) return;
      final accept = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.tr('Позиции чтения отличаются')),
          content: Text(context.tr('Заменить местную позицию данными из аккаунта?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Отмена')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('Загрузить из аккаунта')),
            ),
          ],
        ),
      );
      if (accept != true) return;
      await library.syncBook(book, useServer: true);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.tr('Книга синхронизирована')),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryViewModel>();
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('История чтения')),
        actions: [
          IconButton(
            tooltip: context.tr('Обновить'),
            onPressed: _busy ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(),
            FutureBuilder<ReadingOverview>(
              future: _overview,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final overview = snapshot.data;
                if (overview == null) {
                  return TextButton(
                    onPressed: _reload,
                    child: Text(context.tr('Не удалось загрузить историю. Повторить')),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('Книг в аккаунте: {0}', [overview.books]), style: theme.titleLarge),
                    Text(context.tr('Читаю: {0} · Завершено прочтений: {1}', [overview.reading, overview.finished])),
                    if (overview.catalog.isNotEmpty)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(context.tr('Книги в аккаунте')),
                        children: [
                          for (final book in overview.catalog)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(book.title),
                              subtitle: book.status == null ? null : Text(labels[book.status] ?? ''),
                              trailing: PopupMenuButton<String>(
                                enabled: !_busy,
                                onSelected: (action) =>
                                    _bookAction(book, delete: action == 'delete'),
                                itemBuilder: (context) => [
                                  if (book.status != null)
                                    PopupMenuItem(
                                      value: 'reread',
                                      child: Text(context.tr('Читать заново')),
                                    ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(context.tr('Удалить из аккаунта'),
                                        style: TextStyle(color: Theme.of(context).colorScheme.error)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final item in labels.entries)
                          ChoiceChip(
                            label: Text(item.value),
                            selected: _status == item.key,
                            onSelected: _busy ? null : (_) {
                              _status = item.key;
                              _reload();
                            },
                          ),
                      ],
                    ),
                    if (overview.entries.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Text(context.tr('Здесь пока нет прочтений')),
                      ),
                    for (final entry in overview.entries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.title),
                        subtitle: Text('${context.tr('Прочтение №{0} · ', [entry.ordinal])}'
                            '${MaterialLocalizations.of(context).formatShortDate(entry.started)}'
                            '${entry.percent == null ? "" : " · ${entry.percent!.toStringAsFixed(2)}%"}'),
                        trailing: entry.current ? PopupMenuButton<String>(
                          enabled: !_busy,
                          onSelected: (status) => _run(
                            () => library.reading.changeStatus(entry, status),
                          ),
                          itemBuilder: (_) => [
                            for (final item in labels.entries)
                              if (item.key != entry.status)
                                PopupMenuItem(value: item.key, child: Text(item.value)),
                          ],
                        ) : null,
                      ),
                  ],
                );
              },
            ),
            const Divider(height: 36),
            Text(context.tr('Книги на устройстве'), style: theme.titleMedium),
            const SizedBox(height: 6),
            Text(context.tr('Выберите книги для синхронизации прогресса и избранного. ') + context.tr('Файлы EPUB остаются на устройстве.')),
            for (final book in library.books)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(book.title),
                subtitle: Text(library.reading.linked(book)
                    ? context.tr('В аккаунте · Обновить') : context.tr('Добавить в аккаунт')),
                trailing: Icon(library.reading.linked(book)
                    ? Icons.sync : Icons.cloud_upload_outlined),
                onTap: _busy ? null : () => _run(() => _sync(book)),
              ),
          ],
        ),
      ),
    );
  }
}
