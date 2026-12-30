import 'package:material_ui/material_ui.dart';

import 'strings.dart';

String colorHex(Color color) =>
    '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

class ColorPicker extends StatefulWidget {
  const ColorPicker({super.key, required this.initial, required this.t});
  final Color initial;
  final String Function(Msg) t;

  @override
  State<ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<ColorPicker> {
  late HSVColor hsv = HSVColor.fromColor(widget.initial);
  late final hex = TextEditingController(text: colorHex(widget.initial));
  bool valid = true;

  @override
  void dispose() {
    hex.dispose();
    super.dispose();
  }

  void update(HSVColor value) {
    setState(() {
      hsv = value;
      valid = true;
      hex.text = colorHex(hsv.toColor());
    });
  }

  void parse(String input) {
    final digits = input.trim().replaceFirst(RegExp(r'^#'), '');
    setState(() {
      valid = RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(digits);
      if (valid) {
        hsv = HSVColor.fromColor(
          Color(0xff000000 | int.parse(digits, radix: 16)),
        );
      }
    });
  }

  Widget gradient({required bool hue}) {
    final height = hue ? 18.0 : 164.0;
    return SizedBox(
      height: height,
      width: 320,
      child: LayoutBuilder(
        builder: (context, limits) {
          final width = limits.maxWidth;
          void pick(Offset p) {
            final x = (p.dx / width).clamp(0.0, 1.0);
            final y = (p.dy / height).clamp(0.0, 1.0);
            update(
              hue
                  ? hsv.withHue(x * 360)
                  : hsv.withSaturation(x).withValue(1 - y),
            );
          }

          return MouseRegion(
            cursor: SystemMouseCursors.precise,
            child: GestureDetector(
              key: ValueKey(hue ? 'hue' : 'saturation'),
              onPanDown: (e) => pick(e.localPosition),
              onPanUpdate: (e) => pick(e.localPosition),
              child: SizedBox(
                height: height,
                width: width,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(7),
                          gradient: LinearGradient(
                            colors: hue
                                ? [
                                    for (int i = 0; i <= 6; i++)
                                      HSVColor.fromAHSV(
                                        1,
                                        i * 60.0,
                                        1,
                                        1,
                                      ).toColor(),
                                  ]
                                : [
                                    Colors.white,
                                    HSVColor.fromAHSV(
                                      1,
                                      hsv.hue,
                                      1,
                                      1,
                                    ).toColor(),
                                  ],
                          ),
                        ),
                      ),
                    ),
                    if (!hue)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(7),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black],
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: width * (hue ? hsv.hue / 360 : hsv.saturation) - 8,
                      top: height * (hue ? .5 : 1 - hsv.value) - 8,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black54,
                              blurRadius: 3,
                              blurStyle: BlurStyle.outer,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void done() {
    if (valid) Navigator.pop(context, hsv.toColor());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.t(Msg.customColor)),
    scrollable: true,
    content: SizedBox(
      width: 320,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          gradient(hue: false),
          const SizedBox(height: 20),
          gradient(hue: true),
          const SizedBox(height: 22),
          Row(
            children: [
              Container(
                height: 44,
                width: 60,
                decoration: BoxDecoration(
                  color: hsv.toColor(),
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: hex,
                  textDirection: TextDirection.ltr,
                  onChanged: parse,
                  onSubmitted: (_) => done(),
                  decoration: InputDecoration(
                    labelText: 'HEX',
                    border: const OutlineInputBorder(),
                    errorText: valid ? null : '#RRGGBB',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(widget.t(Msg.close)),
      ),
      FilledButton(
        onPressed: valid ? done : null,
        child: Text(widget.t(Msg.done)),
      ),
    ],
  );
}
