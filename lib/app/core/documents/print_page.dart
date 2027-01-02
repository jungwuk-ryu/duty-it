import 'package:duty_it/app/core/documents/pdf_sheet.dart';
import 'package:duty_it/app/core/documents/true_type_font.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Something that lies on a [PrintPage].
sealed class PrintMark {
  const PrintMark();
}

class PrintBox extends PrintMark {
  const PrintBox(this.box, this.color, {this.radius = 0});

  final Rect box;
  final Color color;
  final double radius;
}

/// A single line of text, with its letters standing at [at]. It begins there,
/// ends there or has its middle there.
class PrintText extends PrintMark {
  const PrintText(
    this.text,
    this.at, {
    required this.size,
    required this.color,
    this.isBold = false,
    this.align = TextAlign.left,
  });

  final String text;
  final Offset at;
  final double size;
  final Color color;
  final bool isBold;
  final TextAlign align;

  /// Where it begins, being [width] wide.
  double startOf(double width) => switch (align) {
    TextAlign.right => at.dx - width,
    TextAlign.center => at.dx - width / 2,
    _ => at.dx,
  };
}

/// The app's own font, which may go into files (SIL Open Font License).
class PrintFonts {
  const PrintFonts({required this.plain, required this.bold});

  static Future<PrintFonts> load() async => PrintFonts(
    plain: await _read('Regular'),
    bold: await _read('SemiBold'),
  );

  static Future<TrueTypeFont> _read(String weight) async {
    final file = await rootBundle.load('assets/fonts/Pretendard-$weight.ttf');
    return TrueTypeFont(Uint8List.sublistView(file));
  }

  final TrueTypeFont plain;
  final TrueTypeFont bold;

  /// How wide [text] gets. A letter that the font does not have is about as
  /// wide as it is high.
  double widthOf(String text, double size, {bool isBold = false}) {
    final font = isBold ? bold : plain;
    return text.runes.fold(0, (width, rune) {
      final shape = font.shapeOf(rune);
      return width +
          (shape == null ? size : font.widthOf(shape) * size / font.unitsPerEm);
    });
  }
}

/// One page to be printed or kept. What is seen of it on the screen and what
/// goes into the file are drawn from the same [marks].
@immutable
class PrintPage {
  const PrintPage({
    required this.title,
    required this.size,
    required this.marks,
  });

  final String title;

  /// In points, the unit of a PDF.
  final Size size;
  final List<PrintMark> marks;

  /// A PDF of it, whose text can be searched and copied.
  Future<Uint8List> toPdf(PrintFonts fonts) async {
    final plain = PdfFace('F1', fonts.plain, FontWeight.w400);
    final bold = PdfFace('F2', fonts.bold, FontWeight.w600);
    final sheet = PdfSheet(size);
    for (final mark in marks) {
      switch (mark) {
        case PrintBox(:final box, :final color, :final radius):
          sheet.fill(box, color, radius: radius);
        case PrintText(:final text, :final size, :final isBold):
          final face = isBold ? bold : plain;
          await face.drawMissing(text, size);
          final line = face.lines(text, size, double.infinity).first;
          sheet.text(
            line,
            mark.startOf(line.width),
            mark.at.dy,
            color: mark.color,
          );
      }
    }
    return PdfSheet.write([sheet], faces: [plain, bold], title: title);
  }
}

/// A [PrintPage] as it will look, as large as there is room for it.
class PrintPageView extends StatelessWidget {
  const PrintPageView(this.page, {super.key});

  final PrintPage page;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: page.size.aspectRatio,
    child: RepaintBoundary(child: CustomPaint(painter: _PagePainter(page))),
  );
}

class _PagePainter extends CustomPainter {
  const _PagePainter(this.page);

  final PrintPage page;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = const Color(0xFFFFFFFF))
      ..scale(size.width / page.size.width);
    for (final mark in page.marks) {
      switch (mark) {
        case PrintBox(:final box, :final color, :final radius):
          canvas.drawRRect(
            RRect.fromRectAndRadius(box, Radius.circular(radius)),
            Paint()..color = color,
          );
        case PrintText():
          final painter = TextPainter(
            text: TextSpan(
              text: mark.text,
              style: TextStyle(
                fontFamily: FontFamily.pretendard,
                fontSize: mark.size,
                fontWeight: mark.isBold ? FontWeight.w600 : FontWeight.w400,
                color: mark.color,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
          painter
            ..paint(
              canvas,
              Offset(
                mark.startOf(painter.width),
                mark.at.dy -
                    painter.computeDistanceToActualBaseline(
                      TextBaseline.alphabetic,
                    ),
              ),
            )
            ..dispose();
      }
    }
  }

  @override
  bool shouldRepaint(_PagePainter oldDelegate) => page != oldDelegate.page;
}
