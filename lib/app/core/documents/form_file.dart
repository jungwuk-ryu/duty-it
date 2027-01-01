import 'package:duty_it/app/core/documents/form_hwpx.dart';
import 'package:duty_it/app/core/documents/form_paper.dart';
import 'package:duty_it/app/core/documents/form_pdf.dart';
import 'package:duty_it/app/core/documents/true_type_font.dart';
import 'package:flutter/services.dart';

/// The kinds of file a [FormPaper] can be handed in as.
enum FormFile {
  /// For the Korean word processor, to go on writing in.
  hangul('hwpx', 'application/hwp+zip'),

  /// Looks the same everywhere.
  pdf('pdf', 'application/pdf');

  const FormFile(this.extension, this.type);

  final String extension;
  final String type;

  Future<Uint8List> write(FormPaper paper) async => switch (this) {
    hangul => FormHwpx.of(paper),
    pdf => await FormPdf.of(
      paper,
      plain: await _font('Regular'),
      bold: await _font('SemiBold'),
    ),
  };

  /// The app's own font, which may go into files (SIL Open Font License).
  static Future<TrueTypeFont> _font(String weight) async {
    final file = await rootBundle.load('assets/fonts/Pretendard-$weight.ttf');
    return TrueTypeFont(Uint8List.sublistView(file));
  }
}
