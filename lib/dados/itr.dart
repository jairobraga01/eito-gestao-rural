// Simulador do ITR (Lei 9.393/1996 e IN SRF 256/2002): alíquota, grau de
// utilização, imunidade da pequena gleba, quotas e o valor da terra nua (VTN)
// de cada município, da tabela da Receita Federal.
import 'package:flutter/services.dart' show rootBundle;

import '../util/util.dart' show semAcento;
import 'agendas_extras.dart' show pctBr, reais;
import 'calendario_fiscal.dart' show fimItrPublicado;
import 'db.dart';

// ---------- Municípios: região, lotação mínima e VTN ----------

/// Regiões da lei: mudam o limite da pequena gleba e o da dispensa da lotação mínima.
enum RegiaoItr {
  ocidental('Amazônia Ocidental ou Pantanal', 100, 1000),
  secas('Polígono das Secas ou Amazônia Oriental', 50, 500),
  demais('Outros municípios', 30, 200);

  const RegiaoItr(this.nome, this.limiteGleba, this.limiteLotacao);
  final String nome;

  /// Até esta área (ha), a pequena gleba de quem não tem outro imóvel não paga ITR.
  final double limiteGleba;

  /// Abaixo desta área (ha), o pasto usado conta inteiro, sem medir o gado.
  final double limiteLotacao;
}

const aptidoesVtn = [
  'Lavoura: terra boa',
  'Lavoura: terra regular',
  'Lavoura: terra restrita',
  'Pastagem plantada',
  'Pastagem natural ou silvicultura',
  'Preservação da fauna e da flora',
];
const aptidaoPastagem = 3;
const aptidaoNatural = 4;
const aptidaoPreservacao = 5;

class MunicipioItr {
  const MunicipioItr(this.uf, this.nome, this.regiao, this.lotacao, this.vtn, this.vtnAnterior);
  final String uf, nome;

  /// Null nos municípios criados depois da lista da Receita (2002).
  final RegiaoItr? regiao;
  final double? lotacao;

  /// R$/ha por aptidão, na ordem de [aptidoesVtn]: do ano da tabela e do ano anterior.
  final List<double?> vtn, vtnAnterior;

  String get chave => '$uf;$nome';
  bool get temVtn => [...vtn, ...vtnAnterior].any((v) => v != null);

  /// Valor da aptidão. Sem valor no ano, vale o do ano anterior.
  double? valor(int aptidao) => vtn[aptidao] ?? vtnAnterior[aptidao];

  /// A aptidão preferida ou, sem valor dela, a mais parecida que tem valor.
  int? aptidaoComValor(int preferida) {
    if (valor(preferida) != null) return preferida;
    final r = [for (var i = 0; i < aptidoesVtn.length; i++) if (valor(i) != null) i]
      ..sort((a, b) => (a - preferida).abs().compareTo((b - preferida).abs()));
    return r.isEmpty ? null : r.first;
  }

  bool doAnoAnterior(int aptidao) => vtn[aptidao] == null && vtnAnterior[aptidao] != null;
}

class TabelaItr {
  TabelaItr(this.ano, this.municipios);

  /// Lê assets/dados/itr_municipios.txt (gerado por scripts/tabela_itr.py).
  factory TabelaItr.ler(String texto) {
    final linhas = texto.split('\n').where((l) => l.trim().isNotEmpty).toList();
    return TabelaItr(int.parse(linhas.first.trim()), [
      for (final l in linhas.skip(1)) _municipio(l.trim().split(';')),
    ]);
  }

  static MunicipioItr _municipio(List<String> c) {
    String em(int i) => i < c.length ? c[i] : '';
    return MunicipioItr(
      c[0],
      c[1],
      switch (em(2)) {
        'O' || 'P' => RegiaoItr.ocidental,
        'S' || 'R' => RegiaoItr.secas,
        'D' => RegiaoItr.demais,
        _ => null,
      },
      double.tryParse(em(3).replaceAll(',', '.')),
      [for (var i = 4; i < 10; i++) double.tryParse(em(i))],
      [for (var i = 10; i < 16; i++) double.tryParse(em(i))],
    );
  }

  /// Ano do VTN.
  final int ano;
  final List<MunicipioItr> municipios;

  MunicipioItr? achar(Object? chave) {
    for (final m in municipios) {
      if (m.chave == chave) return m;
    }
    return null;
  }

  /// Municípios que têm o texto no nome; os que começam com ele vêm antes.
  List<MunicipioItr> procurar(String texto, {String? uf}) {
    final t = semAcento(texto.trim());
    final r = [
      for (final m in municipios)
        if ((uf == null || m.uf == uf) && semAcento(m.nome).contains(t)) m,
    ];
    return [
      ...r.where((m) => semAcento(m.nome).startsWith(t)),
      ...r.where((m) => !semAcento(m.nome).startsWith(t)),
    ];
  }
}

Future<TabelaItr>? _tabela;
Future<TabelaItr> tabelaItr() => _tabela ??= _carregar();

Future<TabelaItr> _carregar() async {
  try {
    return TabelaItr.ler(await rootBundle.loadString('assets/dados/itr_municipios.txt', cache: false));
  } catch (_) {
    _tabela = null; // sem sinal na primeira vez: tenta de novo ao reabrir
    rethrow;
  }
}

// ---------- Conta ----------

/// Alíquota do ITR (%) pela área total (ha) e o grau de utilização (GU, %): anexo da Lei 9.393.
double aliquotaItr(double areaTotal, double gu) {
  const tabela = [
    (50.0, [0.03, 0.20, 0.40, 0.70, 1.00]),
    (200.0, [0.07, 0.40, 0.80, 1.40, 2.00]),
    (500.0, [0.10, 0.60, 1.30, 2.30, 3.30]),
    (1000.0, [0.15, 0.85, 1.90, 3.30, 4.70]),
    (5000.0, [0.30, 1.60, 3.40, 6.00, 8.60]),
    (double.infinity, [0.45, 3.00, 6.40, 12.00, 20.00]),
  ];
  final linha = tabela.firstWhere((l) => areaTotal <= l.$1).$2;
  final col = gu > 80 ? 0 : (gu > 65 ? 1 : (gu > 50 ? 2 : (gu > 30 ? 3 : 4)));
  return linha[col];
}

class SimulacaoItr {
  const SimulacaoItr({
    required this.areaTributavel,
    required this.areaAproveitavel,
    required this.areaUtilizada,
    required this.gu,
    required this.aliquota,
    required this.vtnTributavel,
    required this.imposto,
    required this.cabecasPara80,
    required this.impostoCom80,
  });
  final double areaTributavel, areaAproveitavel, areaUtilizada, gu, aliquota, vtnTributavel, imposto;

  /// Média de cabeças que passa o GU de 80% e o imposto com ela. Null quando já
  /// passou ou quando mais gado não resolve (falta área de pasto ou lavoura).
  final int? cabecasPara80;
  final double impostoCom80;
}

/// Um pedaço da fazenda com o seu valor da terra nua.
class ParteTerra {
  const ParteTerra(this.nome, this.ha, this.vtnHa, this.origem);
  final String nome;
  final double ha, vtnHa;

  /// De onde veio o valor, para o texto do contador.
  final String origem;
  double get valor => ha * vtnHa;
}

/// Simula o ITR do ano.
///
/// [vtnTotal]: soma do valor da terra nua de todas as áreas, APP e reserva legal
/// inclusive, cada uma com o preço do seu tipo de terra. Paga imposto a parte da
/// área tributável no total (IN SRF 256/2002, art. 33), como no programa do ITR.
/// [preservada]: APP, reserva legal e outras áreas não tributáveis.
/// [benfeitoria]: casas, currais e estradas, que saem da área aproveitável.
/// [lotacaoMinima]: cabeças por hectare exigidas no município; null quando o
/// imóvel é dispensado, e aí o pasto usado conta inteiro.
SimulacaoItr simularItr({
  required double areaTotal,
  required double preservada,
  required double pastagem,
  required double vtnTotal,
  double benfeitoria = 0,
  double lavoura = 0,
  double cabecas = 0,
  double? lotacaoMinima,
}) {
  final trib = (areaTotal - preservada).clamp(0, areaTotal).toDouble();
  final aproveitavel = (trib - benfeitoria).clamp(0, trib).toDouble();
  final mede = lotacaoMinima != null && lotacaoMinima > 0;
  final pasto = mede ? (cabecas / lotacaoMinima).clamp(0, pastagem).toDouble() : pastagem;
  final usada = (pasto + lavoura).clamp(0, aproveitavel).toDouble();
  // Sem área aproveitável vale a alíquota de quem usa mais de 80%.
  final gu = aproveitavel <= 0 ? 100.0 : usada / aproveitavel * 100;
  // O programa da Receita arredonda esta divisão em 4 casas.
  final parte = areaTotal <= 0 ? 0.0 : (trib / areaTotal * 10000).round() / 10000;
  final vtnTributavel = vtnTotal * parte;
  double imposto(double g) {
    final v = vtnTributavel * aliquotaItr(areaTotal, g) / 100;
    return v < 10 ? 10 : v;
  }

  final resolve = mede && gu <= 80 && pastagem + lavoura > aproveitavel * 0.8;
  return SimulacaoItr(
    areaTributavel: trib,
    areaAproveitavel: aproveitavel,
    areaUtilizada: usada,
    gu: gu,
    aliquota: aliquotaItr(areaTotal, gu),
    vtnTributavel: vtnTributavel,
    imposto: imposto(gu),
    cabecasPara80: resolve ? ((aproveitavel * 0.8 - lavoura) * lotacaoMinima + 1e-9).floor() + 1 : null,
    impostoCom80: imposto(100),
  );
}

/// Em quantas quotas dá para pagar: até 4, nenhuma abaixo de R$ 50; imposto
/// menor que R$ 100 é quota única.
int quotasItr(double imposto) => imposto < 100 ? 1 : (imposto / 50).floor().clamp(1, 4);

/// Exercício da próxima declaração: passou o prazo deste ano, é o do ano que vem.
int exercicioItr(String hoje) {
  final a = int.parse(hoje.substring(0, 4));
  return hoje.compareTo(fimItr(a)) > 0 ? a + 1 : a;
}

String fimItr(int ano) => fimItrPublicado[ano] ?? '$ano-09-30';

// ---------- O que a pessoa escolheu, por fazenda ----------

Reg itrSalvo() => Map<String, dynamic>.from(Db.registro('config', 'itr')?['${Db.pid}'] as Map? ?? const {});

Future<void> salvarItr(Reg dados) =>
    Db.salvarConfig('itr', {...?Db.registro('config', 'itr'), '${Db.pid}': dados});

// ---------- Texto para o contador ----------

String _ha(double v) => '${v.toStringAsFixed(2).replaceAll('.', ',')} ha';

String textoItr({
  required String fazenda,
  required int exercicio,
  required String municipio,
  required double areaTotal,
  required List<ParteTerra> partes,
  required SimulacaoItr s,
  required bool imune,
  double construcoes = 0,
  double culturas = 0,
  double? lotacaoMinima,
  double cabecas = 0,
}) {
  final vtnTotal = partes.fold(0.0, (t, p) => t + p.valor);
  return [
      '*Simulação do ITR $exercicio*',
      [if (fazenda.isNotEmpty) fazenda, if (municipio.isNotEmpty) municipio].join(' · '),
      '',
      'Área total: ${_ha(areaTotal)}',
      for (final p in partes) '${p.nome}: ${_ha(p.ha)} × ${reais(p.vtnHa)} = ${reais(p.valor)} (${p.origem})',
      if (lotacaoMinima != null)
        'Média do rebanho: ${cabecas.round()} cabeças (mínimo ${lotacaoMinima.toStringAsFixed(2).replaceAll('.', ',')} por ha)',
      '',
      'Valor da terra nua: ${reais(vtnTotal)}',
      if (construcoes + culturas > 0) ...[
        'Construções e benfeitorias: ${reais(construcoes)}',
        'Pastos formados e lavouras: ${reais(culturas)}',
        'Valor total do imóvel: ${reais(vtnTotal + construcoes + culturas)}',
      ],
      '',
      'Área tributável: ${_ha(s.areaTributavel)}',
      'Grau de utilização: ${pctBr(s.gu)}%',
      'Alíquota: ${pctBr(s.aliquota)}%',
      'Terra nua tributável: ${reais(s.vtnTributavel)}',
      imune ? '*Pequena gleba imune: não paga ITR*' : '*ITR estimado: ${reais(s.imposto)}*',
      '',
      'Feito no Eito Gestão Rural. É uma estimativa: confira antes de declarar.',
  ].join('\n');
}
