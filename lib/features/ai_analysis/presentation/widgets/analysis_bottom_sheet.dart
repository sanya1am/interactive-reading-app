import 'package:flutter/material.dart';
import '../../../../app/strings.dart';
import 'package:provider/provider.dart';

import '../../../../app/di/injection.dart';
import '../../data/models/text_analysis_request_model.dart';
import 'illustration_panel.dart';
import 'translation_heart.dart';
import '../viewmodels/ai_analysis_view_model.dart';

class AnalysisBottomSheet
    extends StatelessWidget {
  const AnalysisBottomSheet({
    super.key,
    required this.selectedText,
    required this.onRetry,
    required this.sourceTitle,
    required this.sourceAuthor,
    required this.sourceId,
    required this.passage,
  });

  final String sourceTitle;
  final String sourceAuthor;
  final String? sourceId;
  final String passage;
  final String selectedText;

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final viewModel =
    context.watch<AiAnalysisViewModel>();

    final theme =
    Theme.of(context);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          6,
          22,
          22 +
              MediaQuery.viewInsetsOf(
                context,
              ).bottom,
        ),
        child: Column(
          mainAxisSize:
          MainAxisSize.min,
          crossAxisAlignment:
          CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration:
                BoxDecoration(
                  color:
                  Theme.of(context).colorScheme.outline,
                  borderRadius:
                  BorderRadius
                      .circular(
                    999,
                  ),
                ),
              ),
            ),

            const SizedBox(
              height: 18,
            ),

            Text(
              context.tr('Разбор фразы'),
              style:
              theme.textTheme
                  .titleLarge,
            ),

            const SizedBox(
              height: 10,
            ),

            Container(
              width: double.infinity,
              padding:
              const EdgeInsets.all(
                14,
              ),
              decoration:
              BoxDecoration(
                color: theme
                    .colorScheme
                    .surfaceContainerLow,
                borderRadius:
                BorderRadius
                    .circular(
                  14,
                ),
                border:
                Border.all(
                  color:
                  Theme.of(context).colorScheme.outline,
                ),
              ),
              child: Text(
                '“$selectedText”',
                style: theme
                    .textTheme
                    .bodyLarge
                    ?.copyWith(
                  fontFamily:
                  'serif',
                  fontStyle:
                  FontStyle
                      .italic,
                ),
              ),
            ),

            const SizedBox(
              height: 20,
            ),

            if (viewModel.status == AiAnalysisStatus.success)
              TranslationHeart(
                key: ObjectKey(viewModel.analysis),
                repository: sl.dictionary,
                phrase: (
                  text: selectedText,
                  context: passage,
                  translation: viewModel.analysis!.translation,
                  explanation: viewModel.analysis!.explanation,
                  title: sourceTitle,
                  author: sourceAuthor,
                  bookId: sourceId,
                ),
              ),
            switch (
            viewModel.status) {
              AiAnalysisStatus.idle ||
              AiAnalysisStatus.loading =>
              const _LoadingState(),

              AiAnalysisStatus.success =>
                  _SuccessState(
                    translation:
                    viewModel
                        .analysis!
                        .translation,
                    explanation:
                    viewModel
                        .analysis!
                        .explanation,
                  ),

              AiAnalysisStatus.error =>
                  _ErrorState(
                    message:
                    viewModel
                        .errorMessage ??
                        context.tr('Неизвестная ошибка'),
                    retryAfterSeconds:
                    viewModel
                        .retryAfterSeconds,
                    onRetry:
                    onRetry,
                  ),
            },
            if (viewModel.status == AiAnalysisStatus.success) ...[
              const SizedBox(height: 16),
              IllustrationPanel(
                key: ObjectKey(viewModel.analysis!.translation),
                api: sl.illustrations,
                request: TextAnalysisRequestModel(
                  selectedText: selectedText,
                  context: passage,
                  book: sourceTitle,
                  author: sourceAuthor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LoadingState
    extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(
      BuildContext context,
      ) {
    return Padding(
      padding:
      EdgeInsets.symmetric(
        vertical: 28,
      ),
      child: Center(
        child: Column(
          mainAxisSize:
          MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text(
              context.tr('Анализируем фразу в контексте…'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuccessState
    extends StatelessWidget {
  const _SuccessState({
    required this.translation,
    required this.explanation,
  });

  final String translation;

  final String explanation;

  @override
  Widget build(
      BuildContext context,
      ) {
    final theme =
    Theme.of(context);

    return Column(
      crossAxisAlignment:
      CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('Перевод'),
          style: theme
              .textTheme
              .labelLarge
              ?.copyWith(
            color:
            Theme.of(context).colorScheme.primary,
            fontWeight:
            FontWeight.w700,
          ),
        ),

        const SizedBox(height: 6),

        Text(
          translation.isEmpty
              ? '—'
              : translation,
          style: theme
              .textTheme
              .titleMedium
              ?.copyWith(
            fontFamily: 'serif',
            fontWeight:
            FontWeight.w700,
          ),
        ),

        const SizedBox(height: 20),

        Text(
          context.tr('Смысл в контексте'),
          style: theme
              .textTheme
              .labelLarge
              ?.copyWith(
            color:
            Theme.of(context).colorScheme.primary,
            fontWeight:
            FontWeight.w700,
          ),
        ),

        const SizedBox(height: 6),

        Text(
          explanation.isEmpty
              ? '—'
              : explanation,
          style:
          theme.textTheme
              .bodyLarge,
        ),
      ],
    );
  }
}

class _ErrorState
    extends StatelessWidget {
  const _ErrorState({
    required this.message,
    required this.retryAfterSeconds,
    required this.onRetry,
  });

  final String message;

  final int? retryAfterSeconds;

  final VoidCallback onRetry;

  @override
  Widget build(
      BuildContext context,
      ) {
    return Padding(
      padding:
      const EdgeInsets.symmetric(
        vertical: 12,
      ),
      child: Column(
        crossAxisAlignment:
        CrossAxisAlignment.start,
        children: [
          Text(
            context.uiMessage(message),
            style:
            Theme.of(context)
                .textTheme
                .bodyLarge,
          ),

          if (retryAfterSeconds !=
              null) ...[
            const SizedBox(
              height: 6,
            ),
            Text(
              context.tr('Повторный запрос доступен через ') + context.tr('{0} сек.', [retryAfterSeconds]),
              style:
              Theme.of(context)
                  .textTheme
                  .bodySmall,
            ),
          ],

          const SizedBox(
            height: 14,
          ),

          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(
              Icons.refresh_rounded,
            ),
            label:
            Text(
              context.tr('Повторить'),
            ),
          ),
        ],
      ),
    );
  }
}