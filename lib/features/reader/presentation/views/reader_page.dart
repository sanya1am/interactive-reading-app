import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import '../../../../app/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';
import 'package:provider/provider.dart';

import '../../../../app/di/injection.dart';
import '../../../ai_analysis/presentation/viewmodels/ai_analysis_view_model.dart';
import '../../../ai_analysis/presentation/widgets/analysis_bottom_sheet.dart';
import '../../../library/domain/entities/book.dart';
import '../../domain/entities/reader_document.dart';
import '../../domain/sentence.dart';
import '../viewmodels/reader_view_model.dart';
import '../widgets/reader_tutorial.dart';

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

  static const _tutorialKey = 'reader_tutorial_v2_seen';
  bool _tutorialOpen = false;
  bool _selectionAtBottom = false;
  String? _sentence;
  String? _sentenceMessage;
  bool _findingSentence = false;
  int _selectionVersion = 0;
  PointerDownEvent? _outsideDown;

  Future<void> _showTutorial({bool replay = false}) async {
    if (!mounted || _tutorialOpen || ModalRoute.of(context)?.isCurrent != true) return;
    if (!replay && sl.preferences.getBool(_tutorialKey) == true) return;
    _tutorialOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const ReaderTutorial(),
      );
      await sl.preferences.setBool(_tutorialKey, true);
    } finally {
      _tutorialOpen = false;
    }
  }

  void _resetSentence() {
    _selectionVersion++;
    _outsideDown = null;
    _sentence = null;
    _sentenceMessage = null;
    _findingSentence = false;
  }

  Future<void> _selectSentence(String selection) async {
    final version = _selectionVersion;
    final cfi = context.read<ReaderViewModel>().selectedCfi;
    setState(() {
      _findingSentence = true;
      _sentenceMessage = null;
    });

    String? sentence;
    try {
      final page = await _epubController.extractCurrentPageText();
      final text = page.text ?? '';
      sentence = sentenceContaining(text, selection);
      if (sentence == null && cfi != null) {
        final parts = cfi.split(',');
        if (parts.length == 3) {
          final location = await _epubController.getCurrentLocation();
          final prefix = await _epubController.extractText(
            startCfi: location.startCfi,
            endCfi: '${parts.first}${parts[1]})',
          );
          if (prefix.text != null) {
            sentence = sentenceContaining(text, selection,
                offset: normalizePassage(prefix.text!).length);
          }
        }
      }
    } catch (_) {
      // The manual selection remains available if page extraction fails.
    }

    if (!mounted || version != _selectionVersion) return;
    setState(() {
      _findingSentence = false;
      _sentence = sentence;
      if (sentence == null) {
        _sentenceMessage = context.tr('Не удалось определить предложение. Уточните выделение маркерами.');
      }
    });
  }

  bool _locationsReady = false;
  double _dragX = 0;
  bool _savingOnExit = false;
  int _relocation = 0;

  void _clearSelection(ReaderViewModel model) {
    setState(_resetSentence);
    model.clearSelection();
    _epubController.clearSelection();
  }

  Future<void> _locationsLoaded(ReaderViewModel model, ReaderDocument document) async {
    if (!mounted || _locationsReady) return;
    setState(() => _locationsReady = true);
    if (model.currentCfi == null && document.initialProgress > 0) {
      _epubController.toProgressPercentage(document.initialProgress);
      return;
    }
    final version = _relocation;
    try {
      final current = await _epubController.getCurrentLocation();
      if (!mounted || version != _relocation) return;
      if (current.progress == 0 && model.progress > 0) return;
      await model.onRelocated(progress: current.progress, startCfi: current.startCfi);
    } catch (_) {
      // The next relocation supplies the position if the viewer is still loading.
    }
  }
  double _fontSize = 16;

  EpubSource _sourceFor(String filePath) {
    if (_epubSource == null || _epubSourcePath != filePath) {
      _epubSourcePath = filePath;
      _epubSource = EpubSource.fromFile(File(filePath));
      _locationsReady = false;
    }

    return _epubSource!;
  }

  Future<void> _showReadingSettings() async {
    var temporaryFontSize = _fontSize;

    final replay = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Настройки чтения'),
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
                      context.tr('Размер текста: {0}', [temporaryFontSize.round()]),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                    ),
                    const Divider(height: 24),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.school_outlined),
                      title: Text(context.tr('Пройти обучение')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(context, true),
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
    if (replay == true) await _showTutorial(replay: true);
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
      backgroundColor: Theme.of(context).colorScheme.surface,
      showDragHandle: false,
      builder: (_) {
        return ChangeNotifierProvider<AiAnalysisViewModel>.value(
          value: analysisViewModel,
          child: AnalysisBottomSheet(
            selectedText: selectedText,
            sourceTitle: document.title,
            sourceAuthor: document.author ?? '',
            sourceId: sl.librarySync.serverBookId(document.bookId),
            passage: requestContext,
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
          canPop: viewModel.selectedText == null &&
              (document == null || _locationsReady) && !_savingOnExit,
          onPopInvokedWithResult: (didPop, _) async {
            if (_savingOnExit) return;
            if (!didPop && viewModel.selectedText != null) {
              _clearSelection(viewModel);
              return;
            }
            if (didPop) {
              await viewModel.saveProgressOnExit();
              return;
            }

            // During indexing, finish queued writes before the library reloads.
            _savingOnExit = true;
            try {
              await viewModel.saveProgressOnExit();
              if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
                Navigator.of(context).pop();
              }
            } finally {
              _savingOnExit = false;
            }
          },
          child: Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            appBar: AppBar(
              toolbarHeight: 72,
              centerTitle: true,
              leading: IconButton(
                tooltip: context.tr('Назад'),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 20,
                ),
              ),
              title: document == null
                  ? Text(context.tr('Чтение'))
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
                  tooltip: context.tr('Настройки чтения'),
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
              ReaderStatus.initial || ReaderStatus.loading => Center(
                child: CircularProgressIndicator(),
              ),
              ReaderStatus.error => _ErrorBody(
                message:
                viewModel.errorMessage ?? context.tr('Ошибка открытия книги'),
              ),
              ReaderStatus.ready => Listener(
                onPointerDown: (_) => _dragX = 0,
                onPointerMove: (event) {
                  if (_locationsReady || viewModel.selectedText != null) return;
                  _dragX += event.delta.dx;
                  if (_dragX.abs() >= 18) viewModel.onPageTurn();
                },
                child: _buildReader(context, viewModel, document!),
              ),
            },
          ),
        );
      },
    );
  }

  Brightness? _brightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (_brightness != brightness && _locationsReady) {
      _epubController.updateTheme(theme: _bookTheme());
    }
    _brightness = brightness;
  }

  EpubTheme _bookTheme() {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return EpubTheme.custom(
      backgroundDecoration: BoxDecoration(color: theme.scaffoldBackgroundColor),
      foregroundColor: theme.colorScheme.onSurface,
      customCss: {
        'body': {
          'background-color': dark ? '#171c19' : '#f6f0e6',
          'color': dark ? '#ede9de' : '#26231f',
        },
        '::selection': {
          'background': dark ? 'rgba(166,215,183,0.38)' : 'rgba(69,107,87,0.28)',
        },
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
                child: _PageViewport(
                  child: EpubViewer(
                    epubController: _epubController,
                    epubSource: source,
                    initialCfi: document.initialCfi,
                    displaySettings: EpubDisplaySettings(
                      theme: _bookTheme(),
                      flow: EpubFlow.paginated,
                      spread: EpubSpread.none,
                      snap: true,
                      useSnapAnimationAndroid: false,
                      allowScriptedContent: false,
                    ),
                    suppressNativeContextMenu: true,
                    onEpubLoaded: () {
                      viewModel.onViewerLoaded();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        unawaited(_showTutorial());
                      });

                      _epubController.updateTheme(theme: _bookTheme());
                    },
                    onLocationLoaded: () => _locationsLoaded(viewModel, document),
                    onRelocated: (location) {
                      _relocation++;
                      viewModel.onRelocated(
                        progress: location.progress,
                        locationsReady: _locationsReady,
                        startCfi: location.startCfi,
                      );
                    },
                    onSelection: (text, cfi, rect, viewRect) {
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
              ),
              if (viewModel.viewerLoaded && viewModel.selectedText != null)
                Positioned(
                  left: 12,
                  right: 12,
                  top: _selectionAtBottom ? 8 : null,
                  bottom: _selectionAtBottom ? null : 8,
                  child: _buildSelectionActions(context, viewModel, document),
                ),
              if (!viewModel.viewerLoaded)
                Positioned.fill(
                  child: ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor,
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
          onPrevious: () {
            if (viewModel.selectedText != null) _clearSelection(viewModel);
            viewModel.onPageTurn();
            _epubController.prev();
          },
          onNext: () {
            if (viewModel.selectedText != null) _clearSelection(viewModel);
            viewModel.onPageTurn();
            _epubController.next();
          },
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
    return TapRegion(
      onTapOutside: (event) => _outsideDown = event,
      onTapUpOutside: (event) {
        final down = _outsideDown;
        _outsideDown = null;
        if (down == null || down.pointer != event.pointer) return;
        if ((event.position - down.position).distance > 12 ||
            event.timeStamp - down.timeStamp >= const Duration(milliseconds: 500)) {
          return;
        }
        if (viewModel.selectedText != null) _clearSelection(viewModel);
      },
      child: Material(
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
                    label: Text(context.tr('Перевести')),
                  ),
                  TextButton(
                    onPressed: _findingSentence
                        ? null
                        : _sentence == null
                            ? () => unawaited(_selectSentence(selection))
                            : () => setState(_resetSentence),
                    child: Text(_sentence == null
                        ? context.tr('Всё предложение')
                        : context.tr('Исходный фрагмент')),
                  ),
                  IconButton(
                    tooltip: context.tr('Копировать'),
                    onPressed: _findingSentence
                        ? null
                        : () {
                            unawaited(Clipboard.setData(ClipboardData(text: text)));
                            _clearSelection(viewModel);
                          },
                    icon: const Icon(Icons.content_copy),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageViewport extends StatelessWidget {
  const _PageViewport({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(builder: (context, constraints) {
      // Keep EPUB column strides integral in both CSS and Android pixels.
      final max = constraints.maxWidth.floor();
      var width = max;
      while (width > max - 16 && width > 0) {
        final pixels = width * ratio;
        if ((pixels - pixels.round()).abs() < 0.001) break;
        width--;
      }
      return Center(
        child: SizedBox(
          width: width > 0 && width > max - 16 ? width.toDouble() : constraints.maxWidth,
          height: constraints.maxHeight,
          child: child,
        ),
      );
    });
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
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
        ),
        child: Row(
          children: [
            IconButton.filledTonal(
              tooltip: context.tr('Назад'),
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
                      color: Theme.of(context).colorScheme.primary,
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
              tooltip: context.tr('Далее'),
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
              context.uiMessage(message),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(context.tr('Назад')),
            ),
          ],
        ),
      ),
    );
  }
}