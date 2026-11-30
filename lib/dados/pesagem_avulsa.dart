import '../util/util.dart';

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
  final cab = linhas.first;
  final sep = cab.contains(';') ? ';' : cab.contains('\t') ? '\t' : cab.contains(',') ? ',' : null;
  if (sep != null) {
    final cols = [for (final c in cab.split(sep)) semAcentoMinusculo(c.replaceAll('"', '').trim())];
    final i = cols.indexWhere((c) => c.startsWith('peso'));
    if (i >= 0) {
      return [
        for (final l in linhas.skip(1))
          if (l.split(sep) case final cs when cs.length > i)
            if (lerNumero(cs[i].replaceAll('"', '')) case final p? when p >= 10 && p <= 2000) p,
      ];
    }
  }
  final numeracao = RegExp(r'^\s*\d{1,3}\s*(?:[)ºª°:\-–]|\.(?!\d))\s*(?=.*\d)');
  final datas = RegExp(r'\d{1,2}/\d{1,2}(?:/\d{2,4})?');
  return [
    for (final l in linhas) ...pesosDaFrase(l.replaceFirst(numeracao, ' ').replaceAll(datas, ' ')),
  ];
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
