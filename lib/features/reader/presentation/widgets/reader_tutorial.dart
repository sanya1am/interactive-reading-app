import 'package:flutter/material.dart';

import '../../../../app/strings.dart';

class ReaderTutorial extends StatefulWidget {
  const ReaderTutorial({super.key});

  @override
  State<ReaderTutorial> createState() => _ReaderTutorialState();
}

class _ReaderTutorialState extends State<ReaderTutorial> {
  int _step = 0;
  bool _selected = false;
  void _clearSelection() {
    if (_selected) setState(() => _selected = false);
  }

  void _goTo(int step) {
    setState(() {
      _selected = false;
      _step = step;
    });
  }
  bool _illustrated = false;
  bool _saved = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final steps = [
      (context.tr('Выделите фразу'),
       context.tr('Давайте выделим «the lighthouse lit up». Нажмите и удерживайте текст в примере.')),
      (context.tr('Перевод с объяснением'),
       context.tr('Нажмите «Перевести». В разборе появятся перевод и значение фразы в контексте.')),
      (context.tr('Представьте сцену'),
       context.tr('Под переводом нажмите «Создать иллюстрацию». Картинка появится здесь, когда будет готова.')),
      (context.tr('Сохраните перевод'),
       context.tr('Нажмите на сердечко в разборе. Найти сохранённые фразы можно во вкладке «Словарь».')),
    ];
    final last = _step == steps.length - 1;
    final sampleStyle = theme.textTheme.titleMedium?.copyWith(
      fontFamily: 'serif', height: 1.65,
    );
    final dialog = Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: Text(context.tr('Пример · {0} из {1}', [_step + 1, steps.length]),
                      style: theme.textTheme.labelLarge?.copyWith(color: colors.primary)),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.tr('Пропустить')),
                ),
              ]),
              LinearProgressIndicator(
                value: (_step + 1) / steps.length,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 20),
              Text(steps[_step].$1, style: theme.textTheme.titleLarge),
              const SizedBox(height: 10),
              Text(steps[_step].$2, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 18),
              Container(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.outlineVariant),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onLongPress: _step == 0 ? () => setState(() => _selected = true) : null,
                      child: Text.rich(
                        TextSpan(children: [
                          const TextSpan(text: 'At dusk, '),
                          TextSpan(
                            text: 'the lighthouse lit up',
                            style: _step > 0 || _selected
                                ? TextStyle(
                                    backgroundColor: colors.primaryContainer,
                                    color: colors.onPrimaryContainer,
                                  )
                                : null,
                          ),
                          const TextSpan(text: ' above the bay.'),
                        ]),
                        style: sampleStyle,
                      ),
                    ),
                    if (_step == 0)
                      SizedBox(
                        height: 64,
                        child: _selected
                            ? Align(
                                alignment: Alignment.bottomLeft,
                                child: FilledButton.icon(
                                  onPressed: () => _goTo(1),
                                  icon: const Icon(Icons.translate),
                                  label: Text(context.tr('Перевести')),
                                ),
                              )
                            : null,
                      ),
                    if (_step > 0) ...[
                      const Divider(height: 24),
                      Text('На маяке зажёгся свет', style: theme.textTheme.titleMedium),
                      if (_step == 1)
                        Text(context.tr('Lit up здесь означает, что на маяке включился свет.')),
                    ],
                    if (_step == 2) ...[
                      const SizedBox(height: 12),
                      if (_illustrated)
                        Semantics(
                          image: true,
                          label: context.tr('Маяк над заливом в сумерках'),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: const CustomPaint(painter: _Lighthouse(), size: Size(280, 132)),
                          ),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _illustrated = true),
                          icon: const Icon(Icons.auto_awesome_outlined),
                          label: Text(context.tr('Создать иллюстрацию')),
                        ),
                    ],
                    if (last)
                      TextButton.icon(
                        onPressed: () => setState(() => _saved = !_saved),
                        icon: Icon(_saved ? Icons.favorite : Icons.favorite_border),
                        label: Text(_saved ? context.tr('В словаре') : context.tr('В словарь')),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_step > 0)
                    TextButton(
                      onPressed: () => _goTo(_step - 1),
                      child: Text(context.tr('Назад')),
                    ),
                  FilledButton(
                    onPressed: () {
                      if (last) {
                        Navigator.pop(context);
                      } else {
                        _goTo(_step + 1);
                      }
                    },
                    child: Text(last ? context.tr('К чтению') : context.tr('Далее')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onTap: _clearSelection,
      child: dialog,
    );
  }
}

class _Lighthouse extends CustomPainter {
  const _Lighthouse();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 280, size.height / 132);
    const sky = Rect.fromLTWH(0, 0, 280, 132);
    canvas.drawRect(sky, Paint()..shader = const LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [Color(0xff263654), Color(0xffbe8180), Color(0xffffcc96)],
    ).createShader(sky));
    final paint = Paint();
    canvas.drawCircle(const Offset(209, 70), 16, paint..color = const Color(0xffffdcab));
    canvas.drawRect(const Rect.fromLTWH(0, 83, 280, 49), paint..color = const Color(0xff35526b));
    for (var i = 0; i < 7; i++) {
      final width = 32.0 - i * 3;
      canvas.drawRect(Rect.fromLTWH(209 - width / 2 + i % 2 * 4, 86 + i * 6, width, 2),
          paint..color = const Color(0xaaffbf95));
    }
    canvas.drawPath(Path()..moveTo(0, 85)..lineTo(68, 70)..lineTo(120, 94)
        ..lineTo(164, 132)..lineTo(0, 132)..close(), paint..color = const Color(0xff172c38));
    canvas.drawPath(Path()..moveTo(58, 76)..lineTo(64, 34)..lineTo(76, 34)
        ..lineTo(82, 77)..close(), paint..color = const Color(0xffffebcc));
    canvas.drawPath(Path()..moveTo(70, 30)..lineTo(280, 9)..lineTo(280, 52)..close(),
        paint..color = const Color(0x55ffefb0));
    canvas.drawRect(const Rect.fromLTWH(63, 25, 14, 10), paint..color = const Color(0xffffe890));
    canvas.drawPath(Path()..moveTo(59, 25)..lineTo(70, 17)..lineTo(81, 25)..close(),
        paint..color = const Color(0xff532e35));
  }

  @override
  bool shouldRepaint(_Lighthouse oldDelegate) => false;
}
