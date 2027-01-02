import 'package:duty_it/app/core/documents/form_hwpx.dart';
import 'package:duty_it/app/core/documents/form_paper.dart';
import 'package:duty_it/app/core/documents/form_pdf.dart';
import 'package:duty_it/app/core/documents/print_page.dart';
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
    pdf => await _pdf(paper),
  };

  static Future<Uint8List> _pdf(FormPaper paper) async {
    final fonts = await PrintFonts.load();
    return FormPdf.of(paper, plain: fonts.plain, bold: fonts.bold);
  }
}
