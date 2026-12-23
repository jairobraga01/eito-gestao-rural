// Leitura do romaneio de abate a partir do texto da foto ou do PDF (o mesmo
// leitor da nota de compra). Cada frigorífico tem um modelo, então a leitura
// procura o que é comum a todos: frigorífico, data, preço da arroba,
// descontos, bônus e, por animal, brinco, peso de carcaça e acabamento.
// Tudo vai para uma tela de conferência antes de gravar.
import 'dart:typed_data';

import 'db.dart';
import 'romaneio.dart' show acabamentos;

class ItemRomaneioLido {
  ItemRomaneioLido({this.brinco, this.carcaca, this.pesoVivo, this.acabamento, required this.linha});

  /// Brinco reconhecido na linha (igual a um dos animais conhecidos), ou null.
  String? brinco;
  double? carcaca, pesoVivo;

  /// Um dos [acabamentos] ("3 - Mediana"), ou null.
  String? acabamento;
  final String linha;
}

class RomaneioLido {
  /// Empresa do romaneio (frigorífico ou quem pesou) e a data.
  String? frigorifico, data;

  /// Número do romaneio, quando aparece.
  String? numero;

  /// Pesagens do caminhão (romaneio de balança: 1ª e 2ª pesagem).
  final pesagensCaminhao = <double>[];
  double? precoArroba, descontos, bonus, carcacaTotal, pesoVivoTotal;
  int? cabecas;
  final itens = <ItemRomaneioLido>[];

  /// Foto ou PDF de onde o romaneio foi lido (fica guardado junto da venda).
  ({String nome, String tipo, Uint8List bytes})? arquivo;

  /// Romaneio de balança (peso vivo do lote no caminhão), sem carcaça.
  bool get deBalanca => pesoVivoTotal != null && itens.every((i) => i.carcaca == null) && (carcacaTotal == null || carcacaTotal == pesoVivoTotal);

  /// Peso vivo médio por cabeça, no romaneio de balança.
  double? get pesoMedio => pesoVivoTotal == null || (cabecas ?? 0) <= 0 ? null : pesoVivoTotal! / cabecas!;

  bool get vazio =>
      frigorifico == null && data == null && precoArroba == null && carcacaTotal == null && itens.isEmpty;

  /// Brincos reconhecidos, na ordem do romaneio.
  List<String> get brincos => [for (final i in itens) ?i.brinco];
}

String _sem(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áàâã]'), 'a')
    .replaceAll(RegExp('[éê]'), 'e')
    .replaceAll('í', 'i')
    .replaceAll(RegExp('[óôõ]'), 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ç', 'c');

/// "1.234,56" → 1234.56; "285,4" → 285.4; "285.4" → 285.4; "1.234" → 1234.
double? numeroDoRomaneio(String s) {
  var t = s.trim().replaceAll(RegExp(r'[^\d.,]'), '');
  if (t.isEmpty || !RegExp(r'\d').hasMatch(t)) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', '');
  }
  return double.tryParse(t);
}

final _numeros = RegExp(r'\d{1,3}(?:\.\d{3})+(?:,\d+)?|\d+(?:[.,]\d+)?');

List<(String, double)> _nums(String linha) => [
      for (final m in _numeros.allMatches(linha))
        if (numeroDoRomaneio(m[0]!) case final v?) (m[0]!, v),
    ];

double? _ultimoValor(String linha) {
  final l = _nums(linha.replaceAll(RegExp(r'\d{1,2}/\d{1,2}/\d{2,4}'), ''));
  return l.isEmpty ? null : l.last.$2;
}

const _frigorificos = [
  'frigor', 'jbs', 'friboi', 'minerva', 'marfrig', 'frigol', 'mataboi', 'masterboi', 'naturafrig', 'plena alimentos',
  'agra', 'frisa', 'mercurio', 'barra mansa', 'better beef', 'zanchetta', 'vale grande', 'boibras', 'frialto',
];

String? _acabamento(String linhaSemAcento) {
  const nomes = {'magra': 0, 'escassa': 1, 'mediana': 2, 'uniforme': 3, 'excessiva': 4};
  for (final e in nomes.entries) {
    if (linhaSemAcento.contains(e.key)) return acabamentos[e.value];
  }
  return null;
}

/// Lê o texto do romaneio. [brincosConhecidos]: brincos dos animais da venda
/// (ou do rebanho), para achar o animal de cada linha.
RomaneioLido lerRomaneioTexto(String texto, {Iterable<String> brincosConhecidos = const []}) {
  final r = RomaneioLido();
  final conhecidos = {for (final b in brincosConhecidos) Db.codigoBrinco(b): b};
  final linhas = texto.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final vistos = <String>{};
  for (final linha in linhas) {
    final s = _sem(linha);

    if (r.numero == null && RegExp(r'n[uú]m\.?\s*(do\s*)?romaneio|romaneio\s*n', caseSensitive: false).hasMatch(linha)) {
      final m = RegExp(r'(\d{3,})').firstMatch(linha);
      if (m != null) r.numero = m[1];
    }
    // Romaneio de balança: "Peso Líquido 2.640,00", "1ª Pesagem ... Peso 5.940".
    if (RegExp(r'peso\s*l[ií]q', caseSensitive: false).hasMatch(_sem(linha)) && !s.contains('sem dedu')) {
      final v = _ultimoValor(linha);
      if (v != null && v >= 100) r.pesoVivoTotal = v;
    } else if (RegExp(r'pesagem').hasMatch(s) && RegExp(r'\bpeso\b').hasMatch(s)) {
      final m = RegExp(r'\bpeso\b\D{0,4}(\d{1,3}(?:\.\d{3})+(?:,\d+)?|\d{3,6}(?:,\d+)?)', caseSensitive: false).firstMatch(linha);
      final v = m == null ? null : numeroDoRomaneio(m[1]!);
      if (v != null) r.pesagensCaminhao.add(v);
    }
    if (r.frigorifico == null && !_frigorificos.any(s.contains)) {
      // Empresa no cabeçalho: "VERA CRUZ AGROPECUÁRIA LTDA".
      final m = RegExp(r"[A-ZÁÉÍÓÚÂÊÔÃÕÇ][A-ZÁÉÍÓÚÂÊÔÃÕÇ0-9 .&'-]{3,}?\s(LTDA|S\.?\s?A\.?|EIRELI|ME)\b").firstMatch(linha);
      if (m != null) r.frigorifico = m[0]!.trim();
    }
    if (r.frigorifico == null && _frigorificos.any(s.contains) && !s.contains('romaneio de')) {
      r.frigorifico = linha.replaceAll(RegExp(r'\s{2,}'), ' ').replaceAll(RegExp(r'(cnpj|insc|ie)\b.*$', caseSensitive: false), '').trim();
      if (r.frigorifico!.length > 60) r.frigorifico = r.frigorifico!.substring(0, 60).trim();
    }

    final d = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{2,4})').firstMatch(linha);
    if (d != null && (r.data == null || s.contains('abate'))) {
      final ano = d[3]!.length == 2 ? '20${d[3]}' : d[3]!;
      final mes = int.tryParse(d[2]!) ?? 0, dia = int.tryParse(d[1]!) ?? 0;
      if (mes >= 1 && mes <= 12 && dia >= 1 && dia <= 31) {
        r.data = '$ano-${'$mes'.padLeft(2, '0')}-${'$dia'.padLeft(2, '0')}';
      }
    }

    if (r.precoArroba == null && (s.contains('@') || s.contains('arroba')) && RegExp(r'pre[c]o|valor|r\$|/\s*@|por\s*@').hasMatch(s)) {
      final v = [for (final n in _nums(linha)) if (n.$2 >= 100 && n.$2 <= 1000) n.$2];
      if (v.isNotEmpty) r.precoArroba = v.first;
    }

    if (RegExp(r'total\s*(de\s*)?descontos|descontos?\b').hasMatch(s) && !s.contains('sem desconto')) {
      final v = _ultimoValor(linha);
      if (v != null && v > 0 && (r.descontos == null || s.contains('total'))) r.descontos = v;
    }
    if (RegExp(r'bonus|bonificac|premio|premiac|hilton').hasMatch(s)) {
      final v = _ultimoValor(linha);
      if (v != null && v > 0 && (r.bonus == null || s.contains('total'))) r.bonus = v;
    }
    if (RegExp(r'(peso|total).*(carcaca|quente|frio)|(carcaca).*(total)').hasMatch(s)) {
      final v = [for (final n in _nums(linha)) if (n.$2 >= 150) n.$2];
      if (v.isNotEmpty && v.last > (r.carcacaTotal ?? 0)) r.carcacaTotal = v.last;
    }
    if (RegExp(r'(peso)\s*(vivo)').hasMatch(s) && s.contains('total')) {
      final v = [for (final n in _nums(linha)) if (n.$2 >= 200) n.$2];
      if (v.isNotEmpty) r.pesoVivoTotal = v.last;
    }
    if (r.cabecas == null && RegExp(r'(cabecas|animais|qtd|quantidade)').hasMatch(s)) {
      final m = RegExp(r'(\d{1,4})\s*(cab|animais)').firstMatch(s) ?? RegExp(r'(?:cabecas|animais|qtd|quantidade)\D{0,6}(\d{1,4})\b').firstMatch(s);
      if (m != null) r.cabecas = int.tryParse(m[1]!);
    }

    // Linha de animal: tem o brinco de um animal conhecido ou um peso de carcaça.
    if (RegExp(r'total|\bmedia\b|\bsoma\b|descont|bonus|preco').hasMatch(s)) continue;
    final ns = _nums(linha);
    String? brinco;
    String? tokenBrinco;
    for (final t in linha.split(RegExp(r'[\s;|]+'))) {
      final k = Db.codigoBrinco(t);
      if (k.isNotEmpty && conhecidos[k] != null && !vistos.contains(k)) {
        brinco = conhecidos[k];
        tokenBrinco = t;
        vistos.add(k);
        break;
      }
    }
    // Pesos da linha: os marcados com "kg" valem mais; preço (R$) fica de fora.
    final comKg = {
      for (final m in RegExp(r'(\d{1,3}(?:\.\d{3})*(?:,\d+)?|\d+(?:[.,]\d+)?)\s*kg', caseSensitive: false).allMatches(linha)) m[1]!,
    };
    final emReais = {
      for (final m in RegExp(r'r\$\s*(\d{1,3}(?:\.\d{3})*(?:,\d+)?|\d+(?:[.,]\d+)?)', caseSensitive: false).allMatches(linha)) m[1]!,
    };
    final pesos = [
      for (final n in ns)
        if (n.$1 != tokenBrinco && !emReais.contains(n.$1) && n.$2 >= 60 && n.$2 <= 600) n,
    ];
    final kgs = pesos.where((n) => comKg.contains(n.$1)).toList();
    final comDecimal = pesos.where((n) => n.$1.contains(',') || n.$1.contains('.')).toList();
    final escolhidos = kgs.isNotEmpty ? kgs : (brinco != null ? pesos : comDecimal);
    if (escolhidos.where((n) => n.$2 >= 120).isEmpty && escolhidos.length < 2 && brinco == null) continue;
    double? carcaca, vivo;
    final ord = [for (final n in escolhidos) n.$2]..sort();
    if (ord.length >= 2 && ord[ord.length - 1] < 230 && ord[ord.length - 2] / ord[ord.length - 1] >= 0.85) {
      // Duas meias-carcaças (banda A e B): a carcaça é a soma.
      carcaca = ord[ord.length - 1] + ord[ord.length - 2];
    } else {
      final grandes = ord.where((v) => v >= 120).toList();
      if (grandes.isNotEmpty) carcaca = grandes.first;
      if (grandes.length >= 2) {
        final maior = grandes.last;
        // O maior é o peso vivo quando dá rendimento de 45 a 65%.
        if (carcaca! / maior >= 0.45 && carcaca / maior <= 0.65) vivo = maior;
      }
    }
    if (carcaca == null && brinco == null) continue;
    r.itens.add(ItemRomaneioLido(brinco: brinco, carcaca: carcaca, pesoVivo: vivo, acabamento: _acabamento(s), linha: linha));
  }
  // Peso líquido que não veio escrito: diferença entre as pesagens do caminhão.
  if (r.pesoVivoTotal == null && r.pesagensCaminhao.length >= 2) {
    final d = (r.pesagensCaminhao[1] - r.pesagensCaminhao[0]).abs();
    if (d > 0) r.pesoVivoTotal = d;
  }
  if (r.pesoVivoTotal != null && r.itens.every((i) => i.carcaca == null)) {
    // Balança: as "linhas de animal" achadas eram só pesos do caminhão.
    r.itens.removeWhere((i) => i.brinco == null);
  }
  // Total de carcaça que não veio escrito: soma das linhas.
  if (r.carcacaTotal == null) {
    final s = r.itens.fold(0.0, (t, i) => t + (i.carcaca ?? 0));
    if (s > 0) r.carcacaTotal = s;
  }
  r.cabecas ??= r.itens.isEmpty ? null : r.itens.length;
  return r;
}
