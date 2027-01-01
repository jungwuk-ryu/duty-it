import 'package:flutter/widgets.dart';

/// What lies over several days in a row, such as the nights from one month
/// into the next: in one piece, though some of its days are set back.
class FadesByDay extends StatelessWidget {
  const FadesByDay({super.key, required this.opacities, required this.child});

  /// One for each of its days, which share its width alike.
  final List<double> opacities;
  final Widget child;

  /// How much of a day it takes from one to the other. Any sharper, and it
  /// would look like the end of it.
  static const _blend = .3;

  @override
  Widget build(BuildContext context) {
    final first = opacities.first;
    if (opacities.every((opacity) => opacity == first)) {
      return Opacity(opacity: first, child: child);
    }
    final colors = <Color>[];
    final stops = <double>[];
    void stop(double day, double opacity) {
      colors.add(Color.fromRGBO(0, 0, 0, opacity));
      stops.add(day / opacities.length);
    }

    stop(0, first);
    for (var day = 1; day < opacities.length; day++) {
      if (opacities[day] == opacities[day - 1]) continue;
      stop(day - _blend / 2, opacities[day - 1]);
      stop(day + _blend / 2, opacities[day]);
    }
    stop(opacities.length.toDouble(), opacities.last);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: LinearGradient(colors: colors, stops: stops).createShader,
      child: child,
    );
  }
}
