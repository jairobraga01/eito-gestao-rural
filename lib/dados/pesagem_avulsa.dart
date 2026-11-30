import '../util/util.dart';
import 'db.dart';

/// Pesagem avulsa: pesos de um lote de gado não cadastrado, só para conferência.
/// Nada é gravado no banco; a conta fica na tela e pode ser copiada ou enviada.
class ResumoPesagemAvulsa {
  ResumoPesagemAvulsa(List<double> pesos) : pesos = List.unmodifiable(pesos);

  final List<double> pesos;

  int get cabecas => pesos.length;
  double get total => pesos.fold(0.0, (s, p) => s + p);
  double? get media => pesos.isEmpty ? null : total / pesos.length;
  double? get menor => pesos.isEmpty ? null : pesos.reduce((a, b) => a < b ? a : b);
  double? get maior => pesos.isEmpty ? null : pesos.reduce((a, b) => a > b ? a : b);

  /// Arrobas de carcaça (15 kg) para um peso vivo e um rendimento de carcaça em %.
  static double arrobas(double pesoVivo, double rendimento) => pesoVivo * rendimento / 100 / 15;

  /// Texto para copiar ou mandar pelo WhatsApp.
  String texto({required String data, String descricao = '', double rendimento = 50, double? valorArroba}) {
    final m = media;
    final linhas = <String>[
      'Pesagem avulsa · $data',
      if (descricao.trim().isNotEmpty) descricao.trim(),
      'Cabeças: $cabecas',
      'Peso total: ${kg(total)}',
      if (m != null) ...[
        'Média: ${kg(m)}',
        'Menor: ${kg(menor)} · Maior: ${kg(maior)}',
        'Média em @: ${num1(arrobas(m, rendimento))} @ (rendimento ${numeroBr(rendimento)}%)',
        'Total em @: ${num1(arrobas(total, rendimento))} @',
        if (valorArroba != null && valorArroba > 0)
          'Valor estimado: ${moeda(arrobas(total, rendimento) * valorArroba)} (@ a ${moeda(valorArroba)})',
      ],
      if (pesos.isNotEmpty) '',
      if (pesos.isNotEmpty) 'Pesos (kg):',
      for (var i = 0; i < pesos.length; i++) '${i + 1}) ${num1(pesos[i])}',
    ];
    return linhas.join('\n');
  }
}

/// Pesos falados ou colados numa frase: "452, 460 e 471,5" vira [452, 460, 471.5].
/// Só aceita valores de 10 a 2.000 kg (o resto é ruído do reconhecimento de voz).
List<double> pesosDaFrase(String frase) {
  // "1.250" é milhar no padrão brasileiro.
  final t = frase.replaceAllMapped(RegExp(r'(\d)\.(\d{3})(?!\d)'), (m) => '${m[1]}${m[2]}');
  return [
    for (final m in RegExp(r'\d+(?:[.,]\d{1,2}(?!\d))?').allMatches(t))
      if (double.tryParse(m[0]!.replaceAll(',', '.')) case final p? when p >= 10 && p <= 2000) p,
  ];
}

/// Pesos de uma planilha (CSV/TXT) ou do texto lido de um PDF ou da foto de uma anotação.
/// Planilha com coluna "Peso" no cabeçalho: usa só essa coluna. Fora isso, lê linha a linha,
/// sem a numeração do começo ("1)", "2 -") e sem datas. A pessoa confere antes de somar.
List<double> pesosDoArquivo(String texto) {
  final linhas = texto.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
  if (linhas.isEmpty) return [];
  double? peso(String v) => switch (lerNumero(v.trim())) { final p? when p >= 10 && p <= 2000 => p, _ => null };

  // Cabeçalho com "Peso" em qualquer uma das primeiras linhas (planilhas costumam ter título em cima).
  // Prefere "Peso (kg)" / "Peso" a "Peso (@)" ou "Peso em arroba".
  for (var li = 0; li < linhas.length && li < 30; li++) {
    final sep = _separador(linhas[li]);
    if (sep == null) continue;
    final cols = [for (final c in _campos(linhas[li], sep)) semAcentoMinusculo(c.trim())];
    int nota(String c) {
      if (!c.startsWith('peso')) return 0;
      if (c.contains('@') || c.contains('arroba')) return 1;
      return c.contains('kg') ? 3 : 2;
    }

    var i = -1;
    for (var k = 0; k < cols.length; k++) {
      if (nota(cols[k]) > 1 && (i < 0 || nota(cols[k]) > nota(cols[i]))) i = k;
    }
    if (i < 0) continue;
    // Lê até a primeira linha em branco ou de resumo (total, média, menor, maior…) embaixo da tabela.
    final resumo = RegExp(r'^(total|soma|media|menor|maior|animais|cabecas|quantidade|peso (total|medio)|minimo|maximo)');
    final todas = texto.split(RegExp(r'\r?\n'));
    final inicio = todas.indexOf(linhas[li]) + 1;
    final pesos = <double>[];
    for (final l in todas.skip(inicio)) {
      final cs = _campos(l, sep);
      if (cs.every((c) => c.trim().isEmpty)) {
        if (pesos.isNotEmpty) break;
        continue;
      }
      if (resumo.hasMatch(semAcentoMinusculo(cs.first.trim()))) break;
      if (cs.length > i) {
        if (peso(cs[i]) case final p?) pesos.add(p);
      }
    }
    return pesos;
  }

  // Tabela sem cabeçalho: usa a coluna que mais parece peso (fora a numeração 1, 2, 3…).
  final sep = _separador(linhas.first);
  if (sep != null && linhas.where((l) => l.contains(sep)).length * 2 >= linhas.length) {
    final tabela = [for (final l in linhas) _campos(l, sep)];
    final nCols = tabela.fold(0, (m, l) => l.length > m ? l.length : m);
    var melhor = -1, melhorQtd = 0;
    var melhorMedia = 0.0;
    for (var c = 0; c < nCols; c++) {
      final vals = [for (final l in tabela) if (l.length > c) peso(l[c])];
      final validos = vals.whereType<double>().toList();
      if (validos.isEmpty) continue;
      var seq = 0;
      for (var k = 1; k < validos.length; k++) {
        if (validos[k] - validos[k - 1] == 1) seq++;
      }
      if (seq * 2 > validos.length) continue; // numeração
      final media = validos.reduce((a, b) => a + b) / validos.length;
      if (validos.length > melhorQtd || (validos.length == melhorQtd && media > melhorMedia)) {
        melhor = c;
        melhorQtd = validos.length;
        melhorMedia = media;
      }
    }
    if (melhor >= 0) {
      return [
        for (final l in tabela)
          if (l.length > melhor)
            if (peso(l[melhor]) case final p?) p,
      ];
    }
  }

  final numeracao = RegExp(r'^\s*\d{1,3}\s*(?:[)ºª°:\-–]|\.(?!\d))\s*(?=.*\d)');
  final datas = RegExp(r'\d{1,2}/\d{1,2}(?:/\d{2,4})?');
  return [
    for (final l in linhas) ...pesosDaFrase(l.replaceFirst(numeracao, ' ').replaceAll(datas, ' ')),
  ];
}

String? _separador(String l) => l.contains(';') ? ';' : l.contains('\t') ? '\t' : l.contains(',') ? ',' : null;

/// Campos de uma linha CSV, respeitando aspas ("Nelore; macho").
List<String> _campos(String linha, String sep) {
  final saida = <String>[];
  final b = StringBuffer();
  var aspas = false;
  for (var i = 0; i < linha.length; i++) {
    final ch = linha[i];
    if (ch == '"') {
      if (aspas && i + 1 < linha.length && linha[i + 1] == '"') {
        b.write('"');
        i++;
      } else {
        aspas = !aspas;
      }
    } else if (ch == sep && !aspas) {
      saida.add(b.toString());
      b.clear();
    } else {
      b.write(ch);
    }
  }
  saida.add(b.toString());
  return saida;
}

String semAcentoMinusculo(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüç', para = 'aaaaaeeeeiiiiooooouuuuc';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = de.indexOf(ch);
    b.write(i < 0 ? ch : para[i]);
  }
  return b.toString();
}

// ---------- Salvamento automático ----------
// Cada pesagem avulsa fica na tabela pesagens_avulsas, gravada a cada peso.
// O Firestore guarda no aparelho primeiro, então funciona sem sinal e sobe
// quando a internet voltar. Continua sem lançar nada no rebanho.

const tabelaPesagensAvulsas = 'pesagens_avulsas';

/// Pesos guardados como texto ("452;460;471.5"), simples para o backup.
String pesosParaTexto(List<double> pesos) => pesos.map((p) => p % 1 == 0 ? p.toStringAsFixed(0) : '$p').join(';');

List<double> pesosDoTexto(Object? texto) => [
      for (final s in '${texto ?? ''}'.split(';'))
        if (double.tryParse(s.trim()) case final p? when p > 0) p,
    ];

/// "Pesagem Avulsa - 100 cabeças - 28/12/2026" (mais a descrição, se tiver).
String nomePesagemAvulsa(Reg r) {
  final n = pesosDoTexto(r['pesos']).length;
  final desc = '${r['descricao'] ?? ''}'.trim();
  return 'Pesagem Avulsa - $n ${n == 1 ? 'cabeça' : 'cabeças'} - ${br(r['data'])}${desc.isEmpty ? '' : ' - $desc'}';
}

/// Pesagens avulsas da propriedade aberta, a mais recente primeiro.
List<Reg> pesagensAvulsas() => Db.registros(tabelaPesagensAvulsas)
    .where((r) => r['propriedade_id'] == Db.pid)
    .toList()
  ..sort((a, b) => '${b['atualizado_em'] ?? ''}'.compareTo('${a['atualizado_em'] ?? ''}'));

/// Grava (cria ou atualiza) a pesagem avulsa. Devolve o id.
Future<int> salvarPesagemAvulsa({
  int? id,
  required String data,
  required List<double> pesos,
  String descricao = '',
  String rendimento = '',
  String valorArroba = '',
}) async {
  final v = <String, Object?>{
    'data': data,
    'pesos': pesosParaTexto(pesos),
    'cabecas': pesos.length,
    'descricao': descricao.trim(),
    'rendimento': rendimento.trim(),
    'valor_arroba': valorArroba.trim(),
    'atualizado_em': DateTime.now().toIso8601String(),
  };
  if (id != null && Db.registro(tabelaPesagensAvulsas, id) != null) {
    await Db.atualizar(tabelaPesagensAvulsas, id, v);
    return id;
  }
  return Db.inserir(tabelaPesagensAvulsas, {...v, if (id != null) 'id': id, 'propriedade_id': Db.pid});
}
