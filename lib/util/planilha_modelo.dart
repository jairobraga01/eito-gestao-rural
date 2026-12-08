// Preenche uma planilha modelo (.xlsx ou .ods, a mesma que o produtor baixa
// em branco) com as linhas de dados, mantendo cores, cabeçalho, listas de
// opções e as outras abas. Assim a planilha preenchida fica igual ao modelo
// e pode ser importada de volta.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Escreve [linhas] na primeira aba de [modelo], a partir da linha
/// [primeira] (1 = primeira linha). Cada valor: String, num, DateTime (data)
/// ou null. [titulo], se vier, troca o texto da célula A1.
Uint8List preencherModelo(Uint8List modelo, List<List<Object?>> linhas, {int primeira = 4, String? titulo}) {
  final zip = ZipDecoder().decodeBytes(modelo);
  final saida = Archive();
  final ehOds = zip.findFile('content.xml') != null;
  final alvo = ehOds ? 'content.xml' : _primeiraAbaXlsx(zip);
  for (final f in zip.files) {
    if (!f.isFile) continue;
    var bytes = f.readBytes() ?? Uint8List(0);
    if (f.name == alvo) {
      final xml = utf8.decode(bytes);
      final novo = ehOds ? _preencherOds(xml, linhas, primeira, titulo) : _preencherXlsx(xml, linhas, primeira, titulo);
      bytes = Uint8List.fromList(utf8.encode(novo));
    }
    final a = ArchiveFile(f.name, bytes.length, bytes);
    // O mimetype do .ods vai sem compressão e em primeiro lugar.
    if (f.name == 'mimetype') a.compression = CompressionType.none;
    saida.addFile(a);
  }
  return Uint8List.fromList(ZipEncoder().encode(saida));
}

String _esc(String v) => v
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _num(num v) => v is int || (v == v.roundToDouble() && v.abs() < 1e15) ? v.toInt().toString() : v.toString();

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _br(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

// ---------- Excel (.xlsx) ----------

String _primeiraAbaXlsx(Archive zip) {
  String? texto(String n) {
    final b = zip.findFile(n)?.readBytes();
    return b == null ? null : utf8.decode(b);
  }

  final pasta = texto('xl/workbook.xml') ?? '';
  final rid = RegExp(r'<sheet\b[^>]*\br:id="([^"]+)"').firstMatch(pasta)?[1];
  final rels = texto('xl/_rels/workbook.xml.rels') ?? '';
  for (final m in RegExp(r'<Relationship\b[^>]*>').allMatches(rels)) {
    final tag = m[0]!;
    if (RegExp('Id="${RegExp.escape(rid ?? '')}"').hasMatch(tag)) {
      final alvo = RegExp(r'Target="([^"]+)"').firstMatch(tag)![1]!;
      return alvo.startsWith('/') ? alvo.substring(1) : 'xl/$alvo';
    }
  }
  return 'xl/worksheets/sheet1.xml';
}

String _coluna(int i) {
  var n = i + 1, s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

int _serieExcel(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(1899, 12, 30)).inDays;

String _celulaXlsx(String ref, String? estilo, Object? v) {
  final s = estilo == null ? '' : ' s="$estilo"';
  return switch (v) {
    null => '<c r="$ref"$s/>',
    DateTime d => '<c r="$ref"$s><v>${_serieExcel(d)}</v></c>',
    num n => '<c r="$ref"$s><v>${_num(n)}</v></c>',
    _ when '$v'.trim().isEmpty => '<c r="$ref"$s/>',
    _ => '<c r="$ref"$s t="inlineStr"><is><t xml:space="preserve">${_esc('$v')}</t></is></c>',
  };
}

String _preencherXlsx(String xml, List<List<Object?>> linhas, int primeira, String? titulo) {
  if (titulo != null) {
    xml = xml.replaceFirstMapped(RegExp(r'(<c r="A1"[^>]*>\s*<is>\s*<t[^>]*>)(.*?)(</t>)', dotAll: true),
        (m) => '${m[1]}${_esc(titulo)}${m[3]}');
  }
  final reLinha = RegExp(r'<row\b[^>]*\br="(\d+)"[^>]*?(?:/>|>.*?</row>)', dotAll: true);
  final existentes = <int, String>{for (final m in reLinha.allMatches(xml)) int.parse(m[1]!): m[0]!};
  // Estilo de cada coluna, tirado da primeira linha de dados do modelo.
  final estilos = <String, String>{};
  for (final c in RegExp(r'<c r="([A-Z]+)\d+"([^>]*?)(?:/>|>)').allMatches(existentes[primeira] ?? '')) {
    final s = RegExp(r'\bs="(\d+)"').firstMatch(c[2]!)?[1];
    if (s != null) estilos[c[1]!] = s;
  }
  String linhaNova(int r, List<Object?> valores, String? original) {
    final abre = original == null
        ? '<row r="$r">'
        : '${RegExp(r'^<row\b[^>]*?(?=/?>)').firstMatch(original)![0]!}>';
    final colunas = {...estilos.keys};
    for (var i = 0; i < valores.length; i++) {
      colunas.add(_coluna(i));
    }
    final ordem = colunas.toList()..sort((a, b) => a.length != b.length ? a.length - b.length : a.compareTo(b));
    final b = StringBuffer(abre);
    for (final col in ordem) {
      var i = 0;
      for (final ch in col.codeUnits) {
        i = i * 26 + ch - 64;
      }
      b.write(_celulaXlsx('$col$r', estilos[col], i - 1 < valores.length ? valores[i - 1] : null));
    }
    b.write('</row>');
    return b.toString();
  }

  for (var k = 0; k < linhas.length; k++) {
    final r = primeira + k;
    final nova = linhaNova(r, linhas[k], existentes[r]);
    if (existentes[r] != null) {
      xml = xml.replaceFirst(existentes[r]!, nova);
    } else {
      xml = xml.replaceFirst('</sheetData>', '$nova</sheetData>');
    }
  }
  final ultima = primeira + linhas.length - 1;
  xml = xml.replaceFirstMapped(RegExp(r'<dimension ref="([A-Z]+\d+):([A-Z]+)(\d+)"/>'), (m) {
    final fim = int.parse(m[3]!);
    return '<dimension ref="${m[1]}:${m[2]}${ultima > fim ? ultima : fim}"/>';
  });
  return xml;
}

// ---------- LibreOffice Calc (.ods) ----------

String _celulaOds(String attrs, Object? v) {
  // Tira valor antigo e repetição; mantém estilo e lista de opções.
  var a = attrs
      .replaceAll(RegExp(r'\s(office|calcext):[a-z-]+="[^"]*"'), '')
      .replaceAll(RegExp(r'\stable:number-columns-repeated="\d+"'), '');
  if (v is DateTime) {
    // Data usa o estilo de data da coluna.
    a = a.replaceAll(RegExp(r'\stable:style-name="[^"]*"'), '');
  }
  return switch (v) {
    null => '<table:table-cell$a/>',
    DateTime d =>
      '<table:table-cell$a office:value-type="date" office:date-value="${_iso(d)}" calcext:value-type="date"><text:p>${_br(d)}</text:p></table:table-cell>',
    num n =>
      '<table:table-cell$a office:value-type="float" office:value="${_num(n)}" calcext:value-type="float"><text:p>${_num(n).replaceAll('.', ',')}</text:p></table:table-cell>',
    _ when '$v'.trim().isEmpty => '<table:table-cell$a/>',
    _ => '<table:table-cell$a office:value-type="string" calcext:value-type="string"><text:p>${_esc('$v')}</text:p></table:table-cell>',
  };
}

/// Células de uma linha do .ods: (atributos, repetições).
List<(String, int)> _celulasOds(String linha) => [
      for (final m in RegExp(r'<table:(?:covered-)?table-cell\b([^>]*?)(?:/>|>.*?</table:(?:covered-)?table-cell>)', dotAll: true)
          .allMatches(linha))
        (m[1]!, int.tryParse(RegExp(r'table:number-columns-repeated="(\d+)"').firstMatch(m[1]!)?[1] ?? '') ?? 1),
    ];

String _preencherOds(String xml, List<List<Object?>> linhas, int primeira, String? titulo) {
  final ini = xml.indexOf('<table:table ');
  final fim = xml.indexOf('</table:table>', ini);
  var tabela = xml.substring(ini, fim);
  if (titulo != null) {
    tabela = tabela.replaceFirstMapped(RegExp(r'(<text:p>)(.*?)(</text:p>)', dotAll: true), (m) => '${m[1]}${_esc(titulo)}${m[3]}');
  }
  final reLinha = RegExp(r'<table:table-row\b([^>]*)>(.*?)</table:table-row>', dotAll: true);
  final partes = reLinha.allMatches(tabela).toList();
  if (partes.isEmpty || linhas.isEmpty) return xml.replaceRange(ini, fim, tabela);
  // Acha a linha do modelo que cobre a primeira linha de dados.
  var n = 0;
  final novas = StringBuffer();
  var faltam = linhas.length;
  var feitas = 0;
  var inicioTroca = -1, fimTroca = -1;
  String? modeloLinha;
  for (final p in partes) {
    final rep = int.tryParse(RegExp(r'table:number-rows-repeated="(\d+)"').firstMatch(p[1]!)?[1] ?? '') ?? 1;
    final de = n + 1, ate = n + rep;
    n = ate;
    if (ate < primeira) continue;
    if (faltam == 0) break;
    if (inicioTroca < 0) inicioTroca = p.start;
    fimTroca = p.end;
    modeloLinha ??= p[0];
    final usar = [ate - (de > primeira ? de : primeira) + 1, faltam].reduce((a, b) => a < b ? a : b);
    // Linhas do modelo antes da primeira de dados ficam como estão.
    if (de < primeira) {
      novas.write(_repetirLinha(p[1]!, p[2]!, primeira - de));
    }
    for (var k = 0; k < usar; k++) {
      novas.write(_linhaOds(p[1]!, p[2]!, linhas[feitas++]));
    }
    faltam -= usar;
    final sobra = ate - ((de > primeira ? de : primeira) + usar - 1);
    if (sobra > 0) novas.write(_repetirLinha(p[1]!, p[2]!, sobra));
  }
  // Mais vacas que linhas do modelo: repete a primeira linha de dados.
  while (faltam > 0 && modeloLinha != null) {
    final m = reLinha.firstMatch(modeloLinha)!;
    novas.write(_linhaOds(m[1]!, m[2]!, linhas[feitas++]));
    faltam--;
  }
  if (inicioTroca >= 0) tabela = tabela.replaceRange(inicioTroca, fimTroca, novas.toString());
  return xml.replaceRange(ini, fim, tabela);
}

String _repetirLinha(String attrs, String corpo, int vezes) {
  final a = attrs.replaceAll(RegExp(r'\stable:number-rows-repeated="\d+"'), '');
  return '<table:table-row$a${vezes > 1 ? ' table:number-rows-repeated="$vezes"' : ''}>$corpo</table:table-row>';
}

String _linhaOds(String attrs, String corpo, List<Object?> valores) {
  final a = attrs.replaceAll(RegExp(r'\stable:number-rows-repeated="\d+"'), '');
  final b = StringBuffer('<table:table-row$a>');
  var col = 0;
  for (final (attr, rep) in _celulasOds(corpo)) {
    var r = rep;
    while (r > 0 && col < valores.length) {
      b.write(_celulaOds(attr, valores[col]));
      col++;
      r--;
    }
    if (r > 0) {
      final limpo = attr.replaceAll(RegExp(r'\stable:number-columns-repeated="\d+"'), '');
      b.write('<table:table-cell$limpo${r > 1 ? ' table:number-columns-repeated="$r"' : ''}/>');
    }
  }
  b.write('</table:table-row>');
  return b.toString();
}
