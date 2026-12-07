// Gera planilhas de verdade para baixar: Excel (.xlsx) e LibreOffice Calc
// (.ods), com título, cabeçalho em negrito, números como números e colunas
// com largura. Uma aba só.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Formato da planilha baixada.
enum FormatoPlanilha { xlsx, ods }

extension FormatoPlanilhaInfo on FormatoPlanilha {
  String get extensao => this == FormatoPlanilha.xlsx ? 'xlsx' : 'ods';
  String get nome => this == FormatoPlanilha.xlsx ? 'Excel (.xlsx)' : 'Calc (.ods)';
  String get mime => this == FormatoPlanilha.xlsx
      ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
      : 'application/vnd.oasis.opendocument.spreadsheet';
}

/// Conteúdo de uma planilha: [titulo] (linha 1, opcional), [cabecalho] em
/// negrito e as [linhas]. Células numéricas (num) ficam como número.
class TabelaPlanilha {
  TabelaPlanilha({required this.aba, this.titulo, required this.cabecalho, required this.linhas, this.larguras});
  final String aba;
  final String? titulo;
  final List<String> cabecalho;
  final List<List<Object?>> linhas;

  /// Largura de cada coluna em caracteres (as que faltam ficam com 14).
  final List<int>? larguras;
}

Uint8List gerarPlanilha(TabelaPlanilha t, FormatoPlanilha f) => f == FormatoPlanilha.xlsx ? gerarXlsx(t) : gerarOds(t);

String _esc(Object? v) => '${v ?? ''}'
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _numTxt(num v) => v is int || v == v.roundToDouble() && v.abs() < 1e15 ? v.toInt().toString() : v.toString();

Uint8List _zip(List<(String, String, bool)> arquivos) {
  final a = Archive();
  for (final (nome, conteudo, guardar) in arquivos) {
    final bytes = utf8.encode(conteudo);
    final f = ArchiveFile(nome, bytes.length, bytes);
    if (guardar) f.compression = CompressionType.none;
    a.addFile(f);
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}

String _colunaExcel(int i) {
  var n = i + 1, s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

// ---------- Excel (.xlsx) ----------

Uint8List gerarXlsx(TabelaPlanilha t) {
  final linhas = <(List<Object?>, int)>[
    if (t.titulo != null) ([t.titulo], 2),
    (t.cabecalho, 1),
    for (final l in t.linhas) (l, 0),
  ];
  final sb = StringBuffer();
  for (final (i, (cel, estilo)) in linhas.indexed) {
    sb.write('<row r="${i + 1}">');
    for (final (j, v) in cel.indexed) {
      if (v == null || (v is String && v.isEmpty)) continue;
      final ref = '${_colunaExcel(j)}${i + 1}';
      final s = estilo == 0 ? '' : ' s="$estilo"';
      if (v is num && v.isFinite) {
        sb.write('<c r="$ref"$s><v>${_numTxt(v)}</v></c>');
      } else {
        sb.write('<c r="$ref" t="inlineStr"$s><is><t xml:space="preserve">${_esc(v)}</t></is></c>');
      }
    }
    sb.write('</row>');
  }
  final ncols = t.cabecalho.length;
  final cols = StringBuffer('<cols>');
  for (var j = 0; j < ncols; j++) {
    final w = (t.larguras != null && j < t.larguras!.length) ? t.larguras![j] : 14;
    cols.write('<col min="${j + 1}" max="${j + 1}" width="$w" customWidth="1"/>');
  }
  cols.write('</cols>');
  final linhaCab = t.titulo == null ? 1 : 2;
  final folha = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetViews><sheetView workbookViewId="0"><pane ySplit="$linhaCab" topLeftCell="A${linhaCab + 1}" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
      '$cols<sheetData>$sb</sheetData>'
      '${ncols > 0 ? '<autoFilter ref="A$linhaCab:${_colunaExcel(ncols - 1)}${linhaCab + t.linhas.length}"/>' : ''}'
      '</worksheet>';
  const estilos = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<fonts count="3"><font><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
      '<font><b/><sz val="13"/><color rgb="FF00602A"/><name val="Calibri"/></font></fonts>'
      '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF00602A"/><bgColor indexed="64"/></patternFill></fill></fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
      '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs>'
      '</styleSheet>';
  final aba = _esc(t.aba.length > 31 ? t.aba.substring(0, 31) : t.aba);
  return _zip([
    (
      '[Content_Types].xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '</Types>',
      false
    ),
    (
      '_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>',
      false
    ),
    (
      'xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="$aba" sheetId="1" r:id="rId1"/></sheets>'
          '${ncols > 0 ? '<definedNames><definedName name="_xlnm._FilterDatabase" localSheetId="0" hidden="1">\'$aba\'!\$A\$$linhaCab:\$${_colunaExcel(ncols - 1)}\$${linhaCab + t.linhas.length}</definedName></definedNames>' : ''}'
          '</workbook>',
      false
    ),
    (
      'xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          '</Relationships>',
      false
    ),
    ('xl/styles.xml', estilos, false),
    ('xl/worksheets/sheet1.xml', folha, false),
  ]);
}

// ---------- LibreOffice Calc (.ods) ----------

Uint8List gerarOds(TabelaPlanilha t) {
  final sb = StringBuffer();
  void linha(List<Object?> cel, String? estilo) {
    sb.write('<table:table-row>');
    for (final v in cel) {
      final s = estilo == null ? '' : ' table:style-name="$estilo"';
      if (v == null || (v is String && v.isEmpty)) {
        sb.write('<table:table-cell$s/>');
      } else if (v is num && v.isFinite) {
        sb.write('<table:table-cell$s office:value-type="float" office:value="${_numTxt(v)}"><text:p>${_numTxt(v)}</text:p></table:table-cell>');
      } else {
        sb.write('<table:table-cell$s office:value-type="string"><text:p>${_esc(v)}</text:p></table:table-cell>');
      }
    }
    sb.write('</table:table-row>');
  }

  if (t.titulo != null) linha([t.titulo], 'titulo');
  linha(t.cabecalho, 'cab');
  for (final l in t.linhas) {
    linha(l, null);
  }
  final colunas = StringBuffer();
  final estilosCol = StringBuffer();
  for (var j = 0; j < t.cabecalho.length; j++) {
    final w = (t.larguras != null && j < t.larguras!.length) ? t.larguras![j] : 14;
    estilosCol.write('<style:style style:name="co$j" style:family="table-column">'
        '<style:table-column-properties style:column-width="${(w * 0.21).toStringAsFixed(2)}cm"/></style:style>');
    colunas.write('<table:table-column table:style-name="co$j"/>');
  }
  final conteudo = '<?xml version="1.0" encoding="UTF-8"?>'
      '<office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
      'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" '
      'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
      'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" '
      'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" office:version="1.2">'
      '<office:automatic-styles>$estilosCol'
      '<style:style style:name="cab" style:family="table-cell"><style:table-cell-properties fo:background-color="#00602a"/>'
      '<style:text-properties fo:font-weight="bold" fo:color="#ffffff"/></style:style>'
      '<style:style style:name="titulo" style:family="table-cell">'
      '<style:text-properties fo:font-weight="bold" fo:font-size="13pt" fo:color="#00602a"/></style:style>'
      '</office:automatic-styles>'
      '<office:body><office:spreadsheet><table:table table:name="${_esc(t.aba)}">$colunas$sb</table:table>'
      '</office:spreadsheet></office:body></office:document-content>';
  return _zip([
    ('mimetype', 'application/vnd.oasis.opendocument.spreadsheet', true),
    (
      'META-INF/manifest.xml',
      '<?xml version="1.0" encoding="UTF-8"?>'
          '<manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.2">'
          '<manifest:file-entry manifest:full-path="/" manifest:media-type="application/vnd.oasis.opendocument.spreadsheet"/>'
          '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>'
          '</manifest:manifest>',
      false
    ),
    ('content.xml', conteudo, false),
  ]);
}
