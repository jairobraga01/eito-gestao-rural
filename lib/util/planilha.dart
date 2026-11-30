import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Tipos aceitos nas importações de planilha: CSV, Excel e LibreOffice Calc.
/// Os tipos MIME fazem o iPhone liberar o arquivo no app Arquivos.
const aceitarPlanilha = '.csv,.txt,.xlsx,.ods,.xls,text/csv,text/plain,text/comma-separated-values,'
    'application/vnd.ms-excel,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet,'
    'application/vnd.oasis.opendocument.spreadsheet';

/// Planilhas do Excel (.xlsx) e do LibreOffice Calc (.ods) viram texto CSV
/// separado por ";", o mesmo formato que as importações do app já leem.
/// Lê só a primeira aba. Números saem com ponto ("452.5").
///
/// Devolve null se os bytes não forem .xlsx nem .ods (por exemplo, CSV).
/// Lança [FormatException] para o .xls antigo do Excel 97-2003.
String? planilhaParaCsv(Uint8List bytes) {
  if (ehXlsAntigo(bytes)) {
    throw const FormatException(
        'Planilha .xls antiga não é lida. No Excel, use "Salvar como" .xlsx ou CSV e escolha de novo.');
  }
  if (!_ehZip(bytes)) return null;
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    return null;
  }
  String? texto(String nome) {
    final f = zip.findFile(nome);
    final b = f?.readBytes();
    return b == null ? null : utf8.decode(b, allowMalformed: true);
  }

  final ods = texto('content.xml');
  if (ods != null && ods.contains('<office:')) return _linhasParaCsv(_lerOds(ods));
  final pasta = texto('xl/workbook.xml');
  if (pasta != null) return _linhasParaCsv(_lerXlsx(texto));
  return null;
}

/// .xls do Excel 97-2003 (arquivo OLE).
bool ehXlsAntigo(Uint8List b) =>
    b.length > 8 && b[0] == 0xD0 && b[1] == 0xCF && b[2] == 0x11 && b[3] == 0xE0;

bool _ehZip(Uint8List b) => b.length > 4 && b[0] == 0x50 && b[1] == 0x4B && b[2] == 0x03 && b[3] == 0x04;

String _linhasParaCsv(List<List<String>> linhas) {
  String campo(String v) => v.contains(';') || v.contains('"') || v.contains('\n') ? '"${v.replaceAll('"', '""')}"' : v;
  // Tira colunas vazias do fim de cada linha e linhas vazias do fim.
  final saida = <String>[];
  for (final l in linhas) {
    var fim = l.length;
    while (fim > 0 && l[fim - 1].trim().isEmpty) {
      fim--;
    }
    saida.add(l.take(fim).map(campo).join(';'));
  }
  while (saida.isNotEmpty && saida.last.isEmpty) {
    saida.removeLast();
  }
  return saida.join('\n');
}

String _desescapar(String s) => s.replaceAllMapped(RegExp(r'&(#x?[0-9a-fA-F]+|amp|lt|gt|quot|apos);'), (m) {
      final e = m[1]!;
      switch (e) {
        case 'amp':
          return '&';
        case 'lt':
          return '<';
        case 'gt':
          return '>';
        case 'quot':
          return '"';
        case 'apos':
          return "'";
      }
      final n = e.startsWith('#x') ? int.tryParse(e.substring(2), radix: 16) : int.tryParse(e.substring(1));
      return n == null ? m[0]! : String.fromCharCode(n);
    });

String? _atributo(String tag, String nome) {
  final m = RegExp('\\b$nome="([^"]*)"').firstMatch(tag);
  return m == null ? null : _desescapar(m[1]!);
}

/// Junta o texto de todos os <t>/<text:...> de um trecho de XML.
String _textoDe(String xml) => _desescapar(xml
    .replaceAll(RegExp(r'<text:s(?:\s+text:c="(\d+)")?\s*/>'), ' ')
    .replaceAll(RegExp(r'<text:tab\s*/>'), '\t')
    .replaceAll(RegExp(r'</text:p>\s*<text:p[^>]*>'), '\n')
    .replaceAll(RegExp(r'<[^>]+>'), ''));

// ---------- Excel (.xlsx) ----------

List<List<String>> _lerXlsx(String? Function(String) texto) {
  final compartilhadas = <String>[];
  final ss = texto('xl/sharedStrings.xml');
  if (ss != null) {
    for (final si in RegExp(r'<si>([\s\S]*?)</si>').allMatches(ss)) {
      // Só os <t> (ignora a pronúncia fonética em <rPh>).
      final semFonetica = si[1]!.replaceAll(RegExp(r'<rPh[\s\S]*?</rPh>'), '');
      compartilhadas.add(_desescapar(
          RegExp(r'<t(?:\s[^>]*)?>([\s\S]*?)</t>').allMatches(semFonetica).map((m) => m[1]!).join()));
    }
  }
  // Primeira aba, na ordem da pasta de trabalho.
  var aba = 'xl/worksheets/sheet1.xml';
  final pasta = texto('xl/workbook.xml') ?? '';
  final rels = texto('xl/_rels/workbook.xml.rels') ?? '';
  final primeira = RegExp(r'<sheet\s[^>]*>').firstMatch(pasta)?[0];
  final rid = primeira == null ? null : _atributo(primeira, 'r:id');
  if (rid != null) {
    for (final r in RegExp(r'<Relationship\s[^>]*>').allMatches(rels)) {
      if (_atributo(r[0]!, 'Id') == rid) {
        final alvo = _atributo(r[0]!, 'Target') ?? '';
        aba = alvo.startsWith('/') ? alvo.substring(1) : 'xl/$alvo';
      }
    }
  }
  final xml = texto(aba) ?? texto('xl/worksheets/sheet1.xml') ?? '';
  final estilosData = _estilosDeData(texto('xl/styles.xml') ?? '');
  final linhas = <List<String>>[];
  for (final row in RegExp(r'<row\b[^>]*?(?:/>|>([\s\S]*?)</row>)').allMatches(xml)) {
    final linha = <String>[];
    for (final c in RegExp(r'<c\b([^>]*?)(?:/>|>([\s\S]*?)</c>)').allMatches(row[1] ?? '')) {
      final attrs = c[1]!;
      final ref = _atributo('<c $attrs>', 'r');
      if (ref != null) {
        final col = _coluna(ref);
        while (linha.length < col) {
          linha.add('');
        }
      }
      final corpo = c[2] ?? '';
      final tipo = _atributo('<c $attrs>', 't');
      final v = RegExp(r'<v>([\s\S]*?)</v>').firstMatch(corpo)?[1];
      String valor;
      if (tipo == 's') {
        final i = int.tryParse(v ?? '');
        valor = i != null && i < compartilhadas.length ? compartilhadas[i] : '';
      } else if (tipo == 'inlineStr') {
        valor = _desescapar(RegExp(r'<t(?:\s[^>]*)?>([\s\S]*?)</t>').allMatches(corpo).map((m) => m[1]!).join());
      } else if (tipo == 'b') {
        valor = v == '1' ? 'VERDADEIRO' : 'FALSO';
      } else if (estilosData.contains(int.tryParse(_atributo('<c $attrs>', 's') ?? '') ?? -1) &&
          double.tryParse(v ?? '') != null) {
        valor = _dataExcel(double.parse(v!));
      } else {
        valor = _numero(_desescapar(v ?? ''));
      }
      linha.add(valor);
    }
    linhas.add(linha);
  }
  return linhas;
}

/// Índices de estilo (atributo s da célula) que mostram data.
Set<int> _estilosDeData(String estilos) {
  final formatosData = {14, 15, 16, 17, 22, 27, 30, 36, 50, 57};
  for (final f in RegExp(r'<numFmt\s[^>]*>').allMatches(estilos)) {
    final id = int.tryParse(_atributo(f[0]!, 'numFmtId') ?? '');
    final codigo = (_atributo(f[0]!, 'formatCode') ?? '').replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]'), '').toLowerCase();
    if (id != null && RegExp('[dy]').hasMatch(codigo) && !codigo.contains('0') && !codigo.contains('#')) {
      formatosData.add(id);
    }
  }
  final xfs = RegExp(r'<cellXfs[^>]*>([\s\S]*?)</cellXfs>').firstMatch(estilos)?[1] ?? '';
  final saida = <int>{};
  var i = 0;
  for (final xf in RegExp(r'<xf\s[^>]*>').allMatches(xfs)) {
    if (formatosData.contains(int.tryParse(_atributo(xf[0]!, 'numFmtId') ?? ''))) saida.add(i);
    i++;
  }
  return saida;
}

/// Número de série do Excel (dias desde 30/12/1899) vira "dd/mm/aaaa".
String _dataExcel(double serie) {
  final d = DateTime.utc(1899, 12, 30).add(Duration(days: serie.floor()));
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

/// "C12" vira 2 (coluna A = 0).
int _coluna(String ref) {
  var n = 0;
  for (final ch in ref.toUpperCase().codeUnits) {
    if (ch < 65 || ch > 90) break;
    n = n * 26 + (ch - 64);
  }
  return n - 1;
}

/// "452.50000000000006" do Excel vira "452.5".
String _numero(String v) {
  final d = double.tryParse(v);
  if (d == null) return v;
  if (d == d.roundToDouble() && d.abs() < 1e15) return d.toStringAsFixed(0);
  return double.parse(d.toStringAsFixed(6)).toString();
}

// ---------- LibreOffice Calc (.ods) ----------

List<List<String>> _lerOds(String xml) {
  final tabela = RegExp(r'<table:table\b[\s\S]*?</table:table>').firstMatch(xml)?[0] ?? '';
  final linhas = <List<String>>[];
  final reLinha = RegExp(r'<table:table-row\b([^>]*?)(?:/>|>([\s\S]*?)</table:table-row>)');
  final reCelula =
      RegExp(r'<table:(?:covered-)?table-cell\b([^>]*?)(?:/>|>([\s\S]*?)</table:(?:covered-)?table-cell>)');
  for (final r in reLinha.allMatches(tabela)) {
    final linha = <String>[];
    for (final c in reCelula.allMatches(r[2] ?? '')) {
      final tag = '<x ${c[1]}>';
      final tipo = _atributo(tag, 'office:value-type');
      final valor = switch (tipo) {
        'float' || 'percentage' || 'currency' => _numero(_atributo(tag, 'office:value') ?? ''),
        'date' => _dataOds(_atributo(tag, 'office:date-value')) ?? _textoDe(c[2] ?? ''),
        _ => _textoDe(c[2] ?? ''),
      };
      // Células vazias repetidas (até o fim da linha) não viram milhares de colunas.
      final rep = (int.tryParse(_atributo(tag, 'table:number-columns-repeated') ?? '') ?? 1).clamp(1, 200);
      for (var i = 0; i < rep; i++) {
        linha.add(valor);
      }
    }
    final repLinhas = (int.tryParse(_atributo('<x ${r[1]}>', 'table:number-rows-repeated') ?? '') ?? 1);
    final vazia = linha.every((v) => v.trim().isEmpty);
    for (var i = 0; i < (vazia ? 1 : repLinhas.clamp(1, 1000)); i++) {
      linhas.add(linha);
    }
  }
  return linhas;
}

/// "2026-12-28" (ou com hora) vira "28/12/2026".
String? _dataOds(String? v) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(v ?? '');
  return m == null ? null : '${m[3]}/${m[2]}/${m[1]}';
}
