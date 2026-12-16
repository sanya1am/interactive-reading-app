import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';
import 'package:provider/provider.dart';

import '../../../../app/di/injection.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../ai_analysis/presentation/viewmodels/ai_analysis_view_model.dart';
import '../../../ai_analysis/presentation/widgets/analysis_bottom_sheet.dart';
import '../../../library/domain/entities/book.dart';
import '../../domain/entities/reader_document.dart';
import '../viewmodels/reader_view_model.dart';

class ReaderPage extends StatelessWidget {
  const ReaderPage({
    super.key,
    required this.book,
  });

  final Book book;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => sl.createReaderViewModel()..open(book),
        ),
        ChangeNotifierProvider(
          create: (_) => sl.createAiAnalysisViewModel(),
        ),
      ],
      child: const _ReaderView(),
    );
  }
}

class _ReaderView extends StatefulWidget {
  const _ReaderView();

  @override
  State<_ReaderView> createState() => _ReaderViewState();
}

class _ReaderViewState extends State<_ReaderView> {
  final EpubController _epubController = EpubController();

  EpubSource? _epubSource;
  String? _epubSourcePath;

  static const _translationHintKey = 'reader_translation_hint_seen';
  bool _showTranslationHint =
      !(sl.preferences.getBool(_translationHintKey) ?? false);
  bool _selectionAtBottom = false;
  String? _sentence;
  String? _sentenceMessage;
  bool _findingSentence = false;
  int _selectionVersion = 0;

  void _dismissTranslationHint() {
    if (!_showTranslationHint) return;
    setState(() => _showTranslationHint = false);
    unawaited(sl.preferences.setBool(_translationHintKey, true));
  }

  void _resetSentence() {
    _selectionVersion++;
    _sentence = null;
    _sentenceMessage = null;
    _findingSentence = false;
  }

  Future<void> _selectSentence(String selection) async {
    final version = _selectionVersion;
    setState(() {
      _findingSentence = true;
      _sentenceMessage = null;
    });

    String? sentence;
    try {
      final page = await _epubController.extractCurrentPageText();
      sentence = _sentenceContaining(page.text ?? '', selection);
    } catch (_) {
      // The manual selection remains available if page extraction fails.
    }

    if (!mounted || version != _selectionVersion) return;
    setState(() {
      _findingSentence = false;
      _sentence = sentence;
      if (sentence == null) {
        _sentenceMessage = 'Не удалось определить предложение. Уточните выделение маркерами.';
      }
    });
  }

  String? _sentenceContaining(String page, String selection) {
    final text = page.replaceAll(RegExp(r'\s+'), ' ').trim();
    final selected = selection.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (selected.isEmpty) return null;

    final offset = text.indexOf(selected);
    if (offset < 0 || text.indexOf(selected, offset + 1) >= 0) return null;

    final boundary = RegExp(r'''[.!?…]+[»”"’')\]]*(?=\s|$)''');
    var start = 0;
    for (final end in boundary.allMatches(text)) {
      if (end.end <= offset) {
        start = end.end;
        continue;
      }
      if (end.end < offset + selected.length) return null;
      return text.substring(start, end.end).trim();
    }
    return null;
  }

  bool _restoredByProgress = false;
  double _fontSize = 16;

  EpubSource _sourceFor(String filePath) {
    if (_epubSource == null || _epubSourcePath != filePath) {
      _epubSourcePath = filePath;
      _epubSource = EpubSource.fromFile(File(filePath));
      _restoredByProgress = false;
    }

    return _epubSource!;
  }

  Future<void> _showReadingSettings() async {
    var temporaryFontSize = _fontSize;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Настройки чтения',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        const Text(
                          'Aa',
                          style: TextStyle(fontSize: 14),
                        ),
                        Expanded(
                          child: Slider(
                            min: 13,
                            max: 26,
                            divisions: 13,
                            value: temporaryFontSize,
                            onChanged: (value) {
                              setSheetState(() {
                                temporaryFontSize = value;
                              });

                              _epubController.setFontSize(
                                fontSize: value,
                              );
                            },
                          ),
                        ),
                        const Text(
                          'Aa',
                          style: TextStyle(fontSize: 24),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Размер текста: ${temporaryFontSize.round()}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _fontSize = temporaryFontSize;
    });
  }

  Future<void> _analyzeSelection(
      BuildContext context,
      ReaderDocument document,
      String selectedText,
      ) async {

    String pageText = selectedText;

    try {
      final extracted = await _epubController.extractCurrentPageText();
      final extractedText = extracted.text?.trim();

      if (extractedText != null && extractedText.isNotEmpty) {
        pageText = extractedText;
      }
    } catch (_) {
      // Если текст текущей страницы получить не удалось,
      // в context отправится сама выделенная фраза.
    }

    final requestContext = _buildServerContext(
      selectedText: selectedText,
      pageText: pageText,
    );

    if (!context.mounted) {
      return;
    }

    final analysisViewModel = context.read<AiAnalysisViewModel>();

    analysisViewModel.reset();

    Future<void> sendRequest() {
      return analysisViewModel.analyze(
        selectedText: selectedText,
        context: requestContext,
        book: document.title,
        author: document.author ?? '',
        edition: '',
      );
    }

    final sheetFuture = showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      showDragHandle: false,
      builder: (_) {
        return ChangeNotifierProvider<AiAnalysisViewModel>.value(
          value: analysisViewModel,
          child: AnalysisBottomSheet(
            selectedText: selectedText,
            onRetry: () {
              unawaited(sendRequest());
            },
          ),
        );
      },
    );

    _epubController.clearSelection();

    unawaited(sendRequest());

    await sheetFuture;
  }

  String _buildServerContext({
    required String selectedText,
    required String pageText,
  }) {
    final normalizedPage = pageText.replaceAll(RegExp(r'\s+'), ' ').trim();
    final normalizedSelection =
    selectedText.replaceAll(RegExp(r'\s+'), ' ').trim();

    if (normalizedPage.isEmpty) {
      return normalizedSelection;
    }

    const maxContextLength = 4000;

    if (normalizedPage.length <= maxContextLength) {
      return normalizedPage;
    }

    final selectedIndex = normalizedPage.toLowerCase().indexOf(
      normalizedSelection.toLowerCase(),
    );

    if (selectedIndex < 0) {
      return normalizedPage.substring(0, maxContextLength);
    }

    final halfWindow =
        (maxContextLength - normalizedSelection.length) ~/ 2;

    var start = selectedIndex - halfWindow;

    if (start < 0) {
      start = 0;
    }

    var end = start + maxContextLength;

    if (end > normalizedPage.length) {
      end = normalizedPage.length;
      start = (end - maxContextLength).clamp(0, end).toInt();
    }

    return normalizedPage.substring(start, end);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ReaderViewModel>(
      builder: (context, viewModel, _) {
        final document = viewModel.document;

        return PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) {
              await viewModel.saveProgressOnExit();
            }
          },
          child: Scaffold(
            backgroundColor: AppTheme.background,
            appBar: AppBar(
              toolbarHeight: 72,
              centerTitle: true,
              leading: IconButton(
                tooltip: 'Назад',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 20,
                ),
              ),
              title: document == null
                  ? const Text('Чтение')
                  : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    document.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                    Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontFamily: 'serif',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (document.author?.trim().isNotEmpty == true) ...[
                    const SizedBox(height: 2),
                    Text(
                      document.author!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                      Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Настройки чтения',
                  onPressed: document == null ? null : _showReadingSettings,
                  icon: const Text(
                    'Aa',
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ),
            body: switch (viewModel.status) {
              ReaderStatus.initial || ReaderStatus.loading => const Center(
                child: CircularProgressIndicator(),
              ),
              ReaderStatus.error => _ErrorBody(
                message:
                viewModel.errorMessage ?? 'Ошибка открытия книги',
              ),
              ReaderStatus.ready => _buildReader(
                context,
                viewModel,
                document!,
              ),
            },
          ),
        );
      },
    );
  }

  Widget _buildReader(
      BuildContext context,
      ReaderViewModel viewModel,
      ReaderDocument document,
      ) {
    final source = _sourceFor(document.filePath);

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: EpubViewer(
                  epubController: _epubController,
                  epubSource: source,
                  initialCfi: document.initialCfi,
                  displaySettings: EpubDisplaySettings(
                    flow: EpubFlow.paginated,
                    spread: EpubSpread.none,
                    snap: true,
                    useSnapAnimationAndroid: false,
                    allowScriptedContent: false,
                  ),
                  suppressNativeContextMenu: true,
                  onEpubLoaded: () {
                    viewModel.onViewerLoaded();

                    _epubController.updateTheme(
                      theme: EpubTheme.custom(
                        customCss: {
                          '::selection': {
                            'background': 'rgba(69, 107, 87, 0.28)',
                          },
                        },
                      ),
                    );
                  },
                  onLocationLoaded: () {
                    if (_restoredByProgress) {
                      return;
                    }

                    if (document.initialCfi != null) {
                      return;
                    }

                    if (document.initialProgress <= 0) {
                      return;
                    }

                    _restoredByProgress = true;

                    _epubController.toProgressPercentage(
                      document.initialProgress,
                    );
                  },
                  onRelocated: (location) {
                    viewModel.onRelocated(
                      progress: location.progress,
                      startCfi: location.startCfi,
                    );
                  },
                  onSelection: (text, cfi, rect, viewRect) {
                    _dismissTranslationHint();
                    setState(() {
                      _resetSentence();
                      _selectionAtBottom = rect.center.dy > viewRect.height / 2;
                    });
                    viewModel.onTextSelected(text: text, cfi: cfi);
                  },
                  onDeselection: () {
                    setState(_resetSentence);
                    viewModel.clearSelection();
                  },
                  onLoadError: (error) {
                    viewModel.onViewerError(
                      error.toString(),
                    );
                  },
                  clearSelectionOnPageChange: true,
                ),
              ),
              if (viewModel.viewerLoaded && viewModel.selectedText != null)
                Positioned(
                  left: 12,
                  right: 12,
                  top: _selectionAtBottom ? 8 : null,
                  bottom: _selectionAtBottom ? null : 8,
                  child: _buildSelectionActions(context, viewModel, document),
                ),
              if (viewModel.viewerLoaded && _showTranslationHint)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 8,
                  child: Material(
                    elevation: 3,
                    borderRadius: BorderRadius.circular(16),
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: ListTile(
                      leading: const Icon(Icons.translate),
                      title: const Text('Перевод с объяснением'),
                      subtitle: const Text(
                        'Нажмите и удерживайте слово, затем выберите «Перевести».',
                      ),
                      trailing: IconButton(
                        tooltip: 'Закрыть подсказку',
                        onPressed: _dismissTranslationHint,
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ),
                ),
              if (!viewModel.viewerLoaded)
                const Positioned.fill(
                  child: ColoredBox(
                    color: AppTheme.background,
                    child: Center(
                      child: CircularProgressIndicator(),
                    ),
                  ),
                ),
            ],
          ),
        ),
        _ReaderBottomBar(
          progress: viewModel.progress,
          progressPercent: viewModel.progressPercent,
          onPrevious: () => _epubController.prev(),
          onNext: () => _epubController.next(),
        ),
      ],
    );
  }

  Widget _buildSelectionActions(
    BuildContext context,
    ReaderViewModel viewModel,
    ReaderDocument document,
  ) {
    final selection = viewModel.selectedText!;
    final text = _sentence ?? selection;
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(16),
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_sentence != null)
              Text(text, maxLines: 3, overflow: TextOverflow.ellipsis),
            if (_sentenceMessage case final message?) Text(message),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _findingSentence
                      ? null
                      : () => unawaited(_analyzeSelection(context, document, text)),
                  icon: const Icon(Icons.translate),
                  label: const Text('Перевести'),
                ),
                TextButton(
                  onPressed: _findingSentence
                      ? null
                      : _sentence == null
                          ? () => unawaited(_selectSentence(selection))
                          : () => setState(_resetSentence),
                  child: Text(_sentence == null
                      ? 'Всё предложение'
                      : 'Исходный фрагмент'),
                ),
                IconButton(
                  tooltip: 'Копировать',
                  onPressed: _findingSentence
                      ? null
                      : () {
                          unawaited(Clipboard.setData(ClipboardData(text: text)));
                          _epubController.clearSelection();
                        },
                  icon: const Icon(Icons.content_copy),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderBottomBar extends StatelessWidget {
  const _ReaderBottomBar({
    required this.progress,
    required this.progressPercent,
    required this.onPrevious,
    required this.onNext,
  });

  final double progress;
  final int progressPercent;

  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
        decoration: const BoxDecoration(
          color: AppTheme.background,
          border: Border(
            top: BorderSide(
              color: AppTheme.outline,
            ),
          ),
        ),
        child: Row(
          children: [
            IconButton.filledTonal(
              tooltip: 'Назад',
              onPressed: onPrevious,
              icon: const Icon(
                Icons.chevron_left_rounded,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      minHeight: 5,
                      backgroundColor:
                      theme.colorScheme.surfaceContainerHighest,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '$progressPercent%',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            IconButton.filledTonal(
              tooltip: 'Далее',
              onPressed: onNext,
              icon: const Icon(
                Icons.chevron_right_rounded,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({
    required this.message,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Назад'),
            ),
          ],
        ),
      ),
    );
  }
}