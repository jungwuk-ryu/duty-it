import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:duty_it/app/core/documents/form_paper.dart';

/// Writes a [FormPaper] as a file of the Korean word processor, to go on with
/// there.
///
/// Such a file is an archive of XML (KS X 6101). What stands in it is what the
/// program itself writes for a page with a table, down to the order: it is
/// particular about references to things that are not there.
///
/// Lengths are in hundredths of a point.
abstract final class FormHwpx {
  static Uint8List of(FormPaper paper) {
    final archive = Archive();
    void add(String name, String text, {bool isPacked = true}) =>
        archive.addFile(
          ArchiveFile.bytes(name, utf8.encode(text))
            ..compression = isPacked
                ? CompressionType.deflate
                : CompressionType.none,
        );

    // Read without unpacking anything, so that it comes first and as it is.
    add('mimetype', 'application/hwp+zip', isPacked: false);
    add('version.xml', _version);
    add('Contents/header.xml', _header);
    add('Contents/section0.xml', _section(paper));
    add('Preview/PrvText.txt', _preview(paper));
    add('settings.xml', _settings);
    add('META-INF/container.xml', _container);
    add('Contents/content.hpf', _contents(paper.title));
    add('META-INF/manifest.xml', _manifest);
    // When somebody handed it in is nobody's business.
    return ZipEncoder().encodeBytes(archive, modified: DateTime.utc(2000));
  }

  static const _sheetWidth = 59528;
  static const _sheetHeight = 84188;
  static const _side = 5669;
  static const _width = _sheetWidth - 2 * _side;
  static const _labelWidth = 8600;
  static const _cellSide = 850;
  static const _cellTop = 566;

  static const _xml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes" ?>';

  static const _names =
      'xmlns:ha="http://www.hancom.co.kr/hwpml/2011/app" '
      'xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph" '
      'xmlns:hp10="http://www.hancom.co.kr/hwpml/2016/paragraph" '
      'xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section" '
      'xmlns:hc="http://www.hancom.co.kr/hwpml/2011/core" '
      'xmlns:hh="http://www.hancom.co.kr/hwpml/2011/head" '
      'xmlns:hhs="http://www.hancom.co.kr/hwpml/2011/history" '
      'xmlns:hm="http://www.hancom.co.kr/hwpml/2011/master-page" '
      'xmlns:hpf="http://www.hancom.co.kr/schema/2011/hpf" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" '
      'xmlns:opf="http://www.idpf.org/2007/opf/" '
      'xmlns:ooxmlchart="http://www.hancom.co.kr/hwpml/2016/ooxmlchart" '
      'xmlns:hwpunitchar="http://www.hancom.co.kr/hwpml/2016/HwpUnitChar" '
      'xmlns:epub="http://www.idpf.org/2007/ops" '
      'xmlns:config="urn:oasis:names:tc:opendocument:xmlns:config:1.0"';

  static const _version =
      '$_xml<hv:HCFVersion '
      'xmlns:hv="http://www.hancom.co.kr/hwpml/2011/version" '
      // Spelled like this in every such file.
      'tagetApplication="WORDPROCESSOR" major="5" minor="0" micro="5" '
      'buildNumber="0" os="1" xmlVersion="1.4" application="Duit" '
      'appVersion="1"/>';

  static const _settings =
      '$_xml<ha:HWPApplicationSetting '
      'xmlns:ha="http://www.hancom.co.kr/hwpml/2011/app" '
      'xmlns:config="urn:oasis:names:tc:opendocument:xmlns:config:1.0">'
      '<ha:CaretPosition listIDRef="0" paraIDRef="0" pos="0"/>'
      '</ha:HWPApplicationSetting>';

  static const _container =
      '$_xml<ocf:container '
      'xmlns:ocf="urn:oasis:names:tc:opendocument:xmlns:container" '
      'xmlns:hpf="http://www.hancom.co.kr/schema/2011/hpf"><ocf:rootfiles>'
      '<ocf:rootfile full-path="Contents/content.hpf" '
      'media-type="application/hwpml-package+xml"/>'
      '<ocf:rootfile full-path="Preview/PrvText.txt" media-type="text/plain"/>'
      '</ocf:rootfiles></ocf:container>';

  static const _manifest =
      '$_xml<odf:manifest '
      'xmlns:odf="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0"/>';

  static String _contents(String title) =>
      '$_xml<opf:package $_names version="" unique-identifier="" id="">'
      '<opf:metadata><opf:title>${_escaped(title)}</opf:title>'
      '<opf:language>ko</opf:language></opf:metadata>'
      '<opf:manifest>'
      '<opf:item id="header" href="Contents/header.xml" '
      'media-type="application/xml"/>'
      '<opf:item id="section0" href="Contents/section0.xml" '
      'media-type="application/xml"/>'
      '<opf:item id="settings" href="settings.xml" '
      'media-type="application/xml"/>'
      '</opf:manifest><opf:spine>'
      '<opf:itemref idref="header" linear="yes"/>'
      '<opf:itemref idref="section0" linear="yes"/>'
      '</opf:spine></opf:package>';

  /// What a list of files shows of it.
  static String _preview(FormPaper paper) => [
    paper.title,
    if (paper.owner.isNotEmpty) paper.owner,
    for (final table in paper.tables)
      for (final row in table) '<${row.label}><${row.text}>',
  ].join('\r\n');

  // ---------- The looks that the page refers to by number ----------

  static final String _header = [
    '$_xml<hh:head $_names version="1.4" secCnt="1">',
    '<hh:beginNum page="1" footnote="1" endnote="1" pic="1" tbl="1" ',
    'equation="1"/><hh:refList>',
    _list('fontfaces', [
      for (final language in const [
        'HANGUL',
        'LATIN',
        'HANJA',
        'JAPANESE',
        'OTHER',
        'SYMBOL',
        'USER',
      ])
        '<hh:fontface lang="$language" fontCnt="2">'
            '${_font(_sans, '함초롬돋움')}${_font(_serif, '함초롬바탕')}'
            '</hh:fontface>',
    ]),
    // These are numbered from one, unlike everything else.
    _list('borderFills', [
      _lines(_noLines, 'NONE'),
      _lines(_noGround, 'NONE', ground: 'none'),
      _lines(_cellLines, 'SOLID'),
      _lines(_labelLines, 'SOLID', ground: '#F2F2F2'),
    ]),
    _list('charProperties', [
      _letters(_plain, height: 1000, font: _serif),
      _letters(_title, height: 1800, font: _sans, isBold: true),
      _letters(_label, height: 1000, font: _sans, isBold: true),
    ]),
    _list('tabProperties', [
      '<hh:tabPr id="0" autoTabLeft="0" autoTabRight="0"/>',
    ]),
    _list('numberings', [_numbering]),
    _list('paraProperties', [
      _paragraphs(_justified, 'JUSTIFY'),
      _paragraphs(_centered, 'CENTER'),
      _paragraphs(_right, 'RIGHT'),
      _paragraphs(_left, 'LEFT'),
    ]),
    _list('styles', [
      '<hh:style id="0" type="PARA" name="바탕글" engName="Normal" '
          'paraPrIDRef="$_justified" charPrIDRef="$_plain" '
          'nextStyleIDRef="0" langID="1042" lockForm="0"/>',
    ]),
    '</hh:refList><hh:compatibleDocument targetProgram="HWP201X">',
    '<hh:layoutCompatibility/></hh:compatibleDocument><hh:docOption>',
    '<hh:linkinfo path="" pageInherit="0" footnoteInherit="0"/>',
    '</hh:docOption><hh:trackchageConfig flags="56"/></hh:head>',
  ].join();

  static const _sans = 0;
  static const _serif = 1;

  static const _noLines = 1;
  static const _noGround = 2;
  static const _cellLines = 3;
  static const _labelLines = 4;

  static const _plain = 0;
  static const _title = 1;
  static const _label = 2;

  static const _justified = 0;
  static const _centered = 1;
  static const _right = 2;
  static const _left = 3;

  static String _list(String name, List<String> items) =>
      '<hh:$name itemCnt="${items.length}">${items.join()}</hh:$name>';

  /// Fonts that come with the program. Without them it takes others.
  static String _font(int id, String name) =>
      '<hh:font id="$id" face="$name" type="TTF" isEmbedded="0">'
      '<hh:typeInfo familyType="FCAT_GOTHIC" weight="8" proportion="4" '
      'contrast="0" strokeVariation="1" armStyle="1" letterform="1" '
      'midline="1" xHeight="1"/></hh:font>';

  static String _lines(int id, String type, {String? ground}) => [
    '<hh:borderFill id="$id" threeD="0" shadow="0" centerLine="NONE" ',
    'breakCellSeparateLine="0">',
    '<hh:slash type="NONE" Crooked="0" isCounter="0"/>',
    '<hh:backSlash type="NONE" Crooked="0" isCounter="0"/>',
    for (final side in const ['left', 'right', 'top', 'bottom'])
      '<hh:${side}Border type="$type" width="0.12 mm" color="#000000"/>',
    '<hh:diagonal type="SOLID" width="0.1 mm" color="#000000"/>',
    if (ground != null)
      '<hc:fillBrush><hc:winBrush faceColor="$ground" '
          'hatchColor="#FF000000" alpha="0"/></hc:fillBrush>',
    '</hh:borderFill>',
  ].join();

  static String _letters(
    int id, {
    required int height,
    required int font,
    bool isBold = false,
  }) {
    String all(String name, int value) =>
        '<hh:$name hangul="$value" latin="$value" hanja="$value" '
        'japanese="$value" other="$value" symbol="$value" user="$value"/>';
    return '<hh:charPr id="$id" height="$height" textColor="#000000" '
        'shadeColor="none" useFontSpace="0" useKerning="0" symMark="NONE" '
        'borderFillIDRef="$_noGround">'
        '${all('fontRef', font)}${all('ratio', 100)}${all('spacing', 0)}'
        '${all('relSz', 100)}${all('offset', 0)}'
        '${isBold ? '<hh:bold/>' : ''}'
        '<hh:underline type="NONE" shape="SOLID" color="#000000"/>'
        '<hh:strikeout shape="NONE" color="#000000"/>'
        '<hh:outline type="NONE"/>'
        '<hh:shadow type="NONE" color="#B2B2B2" offsetX="10" offsetY="10"/>'
        '</hh:charPr>';
  }

  /// The page refers to it, although nothing on it is numbered.
  static final String _numbering = [
    '<hh:numbering id="1" start="0">',
    for (final (i, (format, text)) in const [
      ('DIGIT', '^1.'),
      ('HANGUL_SYLLABLE', '^2.'),
      ('DIGIT', '^3)'),
      ('HANGUL_SYLLABLE', '^4)'),
      ('DIGIT', '(^5)'),
      ('HANGUL_SYLLABLE', '(^6)'),
      ('CIRCLED_DIGIT', '^7'),
    ].indexed)
      '<hh:paraHead start="1" level="${i + 1}" align="LEFT" useInstWidth="1" '
          'autoIndent="1" widthAdjust="0" textOffsetType="PERCENT" '
          'textOffset="50" numFormat="$format" charPrIDRef="4294967295" '
          'checkable="${i == 6 ? 1 : 0}">$text</hh:paraHead>',
    '</hh:numbering>',
  ].join();

  /// Korean is broken where words end.
  static String _paragraphs(int id, String align) {
    const spacing =
        '<hh:margin><hc:intent value="0" unit="HWPUNIT"/>'
        '<hc:left value="0" unit="HWPUNIT"/>'
        '<hc:right value="0" unit="HWPUNIT"/>'
        '<hc:prev value="0" unit="HWPUNIT"/>'
        '<hc:next value="0" unit="HWPUNIT"/></hh:margin>'
        '<hh:lineSpacing type="PERCENT" value="160" unit="HWPUNIT"/>';
    return '<hh:paraPr id="$id" tabPrIDRef="0" condense="0" '
        'fontLineHeight="0" snapToGrid="1" suppressLineNumbers="0" '
        'checked="0"><hh:align horizontal="$align" vertical="BASELINE"/>'
        '<hh:heading type="NONE" idRef="0" level="0"/>'
        '<hh:breakSetting breakLatinWord="KEEP_WORD" '
        'breakNonLatinWord="KEEP_WORD" widowOrphan="0" keepWithNext="0" '
        'keepLines="0" pageBreakBefore="0" lineWrap="BREAK"/>'
        '<hh:autoSpacing eAsianEng="0" eAsianNum="0"/>'
        '<hp:switch><hp:case hp:required-namespace='
        '"http://www.hancom.co.kr/hwpml/2016/HwpUnitChar">$spacing</hp:case>'
        '<hp:default>$spacing</hp:default></hp:switch>'
        '<hh:border borderFillIDRef="$_noGround" offsetLeft="0" '
        'offsetRight="0" '
        'offsetTop="0" offsetBottom="0" connect="0" ignoreMargin="0"/>'
        '</hh:paraPr>';
  }

  // ---------- The page itself ----------

  static String _section(FormPaper paper) => [
    '$_xml<hs:sec $_names>',
    _paragraph(paper.title, look: _title, align: _centered, before: _setup),
    if (paper.owner.isNotEmpty)
      _paragraph(paper.owner, look: _plain, align: _right),
    for (final (i, table) in paper.tables.indexed) ...[
      _paragraph('', look: _plain, align: _justified),
      _around(_table(i + 1, table), align: _justified),
    ],
    '</hs:sec>',
  ].join();

  static String _around(String runs, {required int align}) =>
      '<hp:p id="0" paraPrIDRef="$align" styleIDRef="0" pageBreak="0" '
      'columnBreak="0" merged="0">$runs</hp:p>';

  static String _run(int look, String content) =>
      '<hp:run charPrIDRef="$look">$content</hp:run>';

  static String _paragraph(
    String text, {
    required int look,
    required int align,
    String before = '',
  }) => _around(
    '$before${_run(look, text.isEmpty ? '' : '<hp:t>${_escaped(text)}</hp:t>')}',
    align: align,
  );

  /// How large the sheet is, and what else holds for all of it. It lies in the
  /// first paragraph.
  static final String _setup = _run(
    _plain,
    [
      '<hp:secPr id="" textDirection="HORIZONTAL" spaceColumns="1134" ',
      'tabStop="8000" tabStopVal="4000" tabStopUnit="HWPUNIT" ',
      'outlineShapeIDRef="1" memoShapeIDRef="0" textVerticalWidthHead="0" ',
      'masterPageCnt="0"><hp:grid lineGrid="0" charGrid="0" ',
      'wonggojiFormat="0"/><hp:startNum pageStartsOn="BOTH" page="0" pic="0" ',
      'tbl="0" equation="0"/><hp:visibility hideFirstHeader="0" ',
      'hideFirstFooter="0" hideFirstMasterPage="0" border="SHOW_ALL" ',
      'fill="SHOW_ALL" hideFirstPageNum="0" hideFirstEmptyLine="0" ',
      'showLineNumber="0"/><hp:lineNumberShape restartType="0" countBy="0" ',
      'distance="0" startNumber="0"/>',
      '<hp:pagePr landscape="WIDELY" width="$_sheetWidth" ',
      'height="$_sheetHeight" gutterType="LEFT_ONLY">',
      // The room for a head line counts on top of the margin.
      '<hp:margin header="${_side ~/ 2}" footer="${_side ~/ 2}" gutter="0" ',
      'left="$_side" right="$_side" top="${_side - _side ~/ 2}" ',
      'bottom="${_side - _side ~/ 2}"/></hp:pagePr>',
      _notes('footNotePr', length: -1, gap: 283, place: 'EACH_COLUMN'),
      _notes('endNotePr', length: 14692344, gap: 0, place: 'END_OF_DOCUMENT'),
      for (final pages in const ['BOTH', 'EVEN', 'ODD'])
        '<hp:pageBorderFill type="$pages" borderFillIDRef="$_noLines" '
            'textBorder="PAPER" headerInside="0" footerInside="0" '
            'fillArea="PAPER"><hp:offset left="1417" right="1417" top="1417" '
            'bottom="1417"/></hp:pageBorderFill>',
      '</hp:secPr><hp:ctrl><hp:colPr id="" type="NEWSPAPER" layout="LEFT" ',
      'colCount="1" sameSz="1" sameGap="0"/></hp:ctrl>',
    ].join(),
  );

  static String _notes(
    String name, {
    required int length,
    required int gap,
    required String place,
  }) =>
      '<hp:$name><hp:autoNumFormat type="DIGIT" userChar="" prefixChar="" '
      'suffixChar=")" supscript="0"/>'
      '<hp:noteLine length="$length" type="SOLID" width="0.12 mm" '
      'color="#000000"/>'
      '<hp:noteSpacing betweenNotes="$gap" belowLine="567" aboveLine="850"/>'
      '<hp:numbering type="CONTINUOUS" newNum="1"/>'
      '<hp:placement place="$place" beneathText="0"/></hp:$name>';

  static String _table(int id, List<FormRow> rows) {
    final heights = [for (final row in rows) _heightOf(row)];
    return _run(
      _plain,
      [
        '<hp:tbl id="$id" zOrder="${id - 1}" numberingType="TABLE" ',
        'textWrap="TOP_AND_BOTTOM" textFlow="BOTH_SIDES" lock="0" ',
        'dropcapstyle="None" pageBreak="CELL" repeatHeader="1" ',
        'rowCnt="${rows.length}" colCnt="2" cellSpacing="0" ',
        'borderFillIDRef="$_cellLines" noAdjust="0">',
        '<hp:sz width="$_width" widthRelTo="ABSOLUTE" ',
        'height="${heights.reduce((sum, height) => sum + height)}" ',
        'heightRelTo="ABSOLUTE" protect="0"/>',
        '<hp:pos treatAsChar="0" affectLSpacing="0" flowWithText="1" ',
        'allowOverlap="0" holdAnchorAndSO="0" vertRelTo="PARA" ',
        'horzRelTo="COLUMN" vertAlign="TOP" horzAlign="LEFT" vertOffset="0" ',
        'horzOffset="0"/>',
        '<hp:outMargin left="0" right="0" top="283" bottom="283"/>',
        '<hp:inMargin $_cellMargins/>',
        for (final (i, row) in rows.indexed) ...[
          '<hp:tr>',
          _cell(
            row.label,
            look: _label,
            lines: _labelLines,
            place: (0, i),
            size: (_labelWidth, heights[i]),
          ),
          _cell(
            row.text,
            look: _plain,
            lines: _cellLines,
            place: (1, i),
            size: (_width - _labelWidth, heights[i]),
          ),
          '</hp:tr>',
        ],
        '</hp:tbl><hp:t/>',
      ].join(),
    );
  }

  static const _cellMargins =
      'left="$_cellSide" right="$_cellSide" top="$_cellTop" bottom="$_cellTop"';

  static String _cell(
    String text, {
    required int look,
    required int lines,
    required (int, int) place,
    required (int, int) size,
  }) => [
    '<hp:tc name="" header="0" hasMargin="0" protect="0" editable="0" ',
    'dirty="0" borderFillIDRef="$lines">',
    '<hp:subList id="" textDirection="HORIZONTAL" lineWrap="BREAK" ',
    'vertAlign="TOP" linkListIDRef="0" linkListNextIDRef="0" textWidth="0" ',
    'textHeight="0" hasTextRef="0" hasNumRef="0">',
    for (final line in text.split('\n'))
      _paragraph(line, look: look, align: _left),
    '</hp:subList>',
    '<hp:cellAddr colAddr="${place.$1}" rowAddr="${place.$2}"/>',
    '<hp:cellSpan colSpan="1" rowSpan="1"/>',
    '<hp:cellSz width="${size.$1}" height="${size.$2}"/>',
    '<hp:cellMargin $_cellMargins/></hp:tc>',
  ].join();

  /// A cell grows with what is in it, once the program has set the text. Until
  /// then this is about right: a Korean letter is as wide as it is high.
  static int _heightOf(FormRow row) {
    int linesOf(String text, int width) => text
        .split('\n')
        .map((line) => math.max(1, (1000 * line.length / width).ceil()))
        .fold(0, (sum, lines) => sum + lines);
    final lines = [
      row.lines,
      linesOf(row.label, _labelWidth - 2 * _cellSide),
      linesOf(row.text, _width - _labelWidth - 2 * _cellSide),
    ].reduce(math.max);
    return 1600 * lines + 2 * _cellTop;
  }

  /// Letters that XML has other uses for are written out, and those it cannot
  /// hold are left out.
  static String _escaped(String text) =>
      const HtmlEscape(HtmlEscapeMode.element)
          .convert(text.replaceAll('\t', '    ').replaceAll(_unwritable, ''));

  static final _unwritable = RegExp('[\u0000-\u001F\uFFFE\uFFFF]');
}
