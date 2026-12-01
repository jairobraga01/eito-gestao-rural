// Avaliação genética simples do rebanho, com as pesagens que o Eito já tem:
// pesos ajustados à desmama (205 dias), ao ano (365) e ao sobreano (550),
// comparados com a média do grupo de contemporâneos (mesmo sexo e mesmo
// ano de nascimento, na mesma propriedade). Daí sai um índice de seleção
// (100 = média do grupo) que separa os animais para reposição e descarte,
// e a média das crias de cada touro.
//
// Fórmulas (padrão usado nos programas de melhoramento de corte):
//   P205 = (PD − PN) / idade na desmama × 205 + PN
//   P365 = (P_ano − PD) / dias entre as pesagens × 160 + P205
//   P550 = (P_sob − PD) / dias entre as pesagens × 345 + P205
// PN é o peso ao nascer; sem ele, usa a média dos pesos ao nascer do rebanho
// (ou 30 kg, se não houver nenhum).
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

int _dias(String de, String ate) {
  final a = DateTime.parse(de.substring(0, 10)), b = DateTime.parse(ate.substring(0, 10));
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// Janelas de idade (dias) aceitas para cada peso.
const janelaDesmama = (150, 270);
const janelaAno = (300, 430);
const janelaSobreano = (480, 620);

/// Peso ao nascer usado quando nenhum foi lançado.
const pesoNascerPadrao = 30.0;

/// Pesos do índice: desmama, ano e sobreano (os que faltam saem da conta).
const pesosIndice = (0.4, 0.3, 0.3);

class AvaliacaoAnimal {
  AvaliacaoAnimal(this.animal);
  final Reg animal;
  double? pn, p205, p365, p550, gmdPre;
  bool pnEstimado = false;

  /// Peso ajustado ÷ média do grupo × 100.
  double? i205, i365, i550;

  /// Índice de seleção (100 = média do grupo).
  double? indice;

  /// Quantos animais com índice no grupo de contemporâneos.
  int grupo = 0;

  /// 'Reposição' (25% melhores), 'Descarte' (25% piores), 'Média' ou
  /// 'Sem comparação' (grupo com menos de 3 animais avaliados).
  String classe = 'Sem comparação';

  String get chaveGrupo => '${animal['sexo']}-${_dia(animal['nascimento']).length >= 4 ? _dia(animal['nascimento']).substring(0, 4) : '?'}';
}

class MediaTouro {
  MediaTouro(this.touro, this.filhos, this.media);
  final String touro;
  final int filhos;

  /// Média do índice das crias (100 = média dos grupos).
  final double media;
}

/// Pesagem mais perto de [alvo] dias de idade, dentro da janela.
Reg? _maisPerto(List<Reg> pesagens, String nascimento, int alvo, (int, int) janela) {
  Reg? melhor;
  var dist = 1 << 30;
  for (final p in pesagens) {
    final idade = _dias(nascimento, _dia(p['data']));
    if (idade < janela.$1 || idade > janela.$2) continue;
    final d = (idade - alvo).abs();
    if (d < dist) {
      dist = d;
      melhor = p;
    }
  }
  return melhor;
}

double _p(Reg p) => (p['peso'] as num).toDouble();

/// Avalia os animais da propriedade aberta (ativos e os que já saíram, para
/// não perder as crias vendidas na comparação). [soAtivos] filtra o resultado.
List<AvaliacaoAnimal> avaliarRebanho({bool soAtivos = true}) {
  final animais = [
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid && _dia(a['nascimento']).length == 10) a,
  ];
  final porAnimal = <int, List<Reg>>{};
  for (final p in Db.registros('pesagens')) {
    if (p['peso'] is! num || _dia(p['data']).length != 10) continue;
    final id = _int(p['animal_id']);
    if (id != null) porAnimal.putIfAbsent(id, () => []).add(p);
  }

  // Peso ao nascer médio do rebanho (para quem não tem).
  final nasc = <double>[];
  for (final a in animais) {
    for (final p in porAnimal[_int(a['id'])] ?? const <Reg>[]) {
      if (p['evento'] == 'Nascimento' || _dias(_dia(a['nascimento']), _dia(p['data'])) <= 3) nasc.add(_p(p));
    }
  }
  final pnMedio = nasc.isEmpty ? pesoNascerPadrao : nasc.reduce((a, b) => a + b) / nasc.length;

  final lista = <AvaliacaoAnimal>[];
  for (final a in animais) {
    final nascimento = _dia(a['nascimento']);
    final ps = porAnimal[_int(a['id'])] ?? const <Reg>[];
    final av = AvaliacaoAnimal(a);
    final pnReg = ps.where((p) => p['evento'] == 'Nascimento' || _dias(nascimento, _dia(p['data'])) <= 3).firstOrNull;
    av.pn = pnReg == null ? pnMedio : _p(pnReg);
    av.pnEstimado = pnReg == null;

    // Desmama: a pesagem marcada como Desmama dentro da janela; senão a mais perto dos 205 dias.
    final desm = ps.where((p) {
          final idade = _dias(nascimento, _dia(p['data']));
          return p['evento'] == 'Desmama' && idade >= janelaDesmama.$1 && idade <= janelaDesmama.$2;
        }).firstOrNull ??
        _maisPerto(ps, nascimento, 205, janelaDesmama);
    if (desm != null) {
      final idade = _dias(nascimento, _dia(desm['data']));
      av.gmdPre = (_p(desm) - av.pn!) / idade;
      av.p205 = av.gmdPre! * 205 + av.pn!;
      final ano = _maisPerto(ps, nascimento, 365, janelaAno);
      if (ano != null) {
        final d = _dias(_dia(desm['data']), _dia(ano['data']));
        if (d > 0) av.p365 = (_p(ano) - _p(desm)) / d * 160 + av.p205!;
      }
      final sob = _maisPerto(ps, nascimento, 550, janelaSobreano);
      if (sob != null) {
        final d = _dias(_dia(desm['data']), _dia(sob['data']));
        if (d > 0) av.p550 = (_p(sob) - _p(desm)) / d * 345 + av.p205!;
      }
    }
    if (av.p205 != null) lista.add(av);
  }

  // Médias por grupo de contemporâneos.
  final grupos = <String, List<AvaliacaoAnimal>>{};
  for (final av in lista) {
    grupos.putIfAbsent(av.chaveGrupo, () => []).add(av);
  }
  double? media(Iterable<double?> v) {
    final l = v.whereType<double>().toList();
    return l.isEmpty ? null : l.reduce((a, b) => a + b) / l.length;
  }

  for (final g in grupos.values) {
    final m205 = media(g.map((x) => x.p205)), m365 = media(g.map((x) => x.p365)), m550 = media(g.map((x) => x.p550));
    for (final av in g) {
      if (m205 != null && m205 > 0 && av.p205 != null) av.i205 = av.p205! / m205 * 100;
      if (m365 != null && m365 > 0 && av.p365 != null) av.i365 = av.p365! / m365 * 100;
      if (m550 != null && m550 > 0 && av.p550 != null) av.i550 = av.p550! / m550 * 100;
      var soma = 0.0, peso = 0.0;
      for (final (i, w) in [(av.i205, pesosIndice.$1), (av.i365, pesosIndice.$2), (av.i550, pesosIndice.$3)]) {
        if (i == null) continue;
        soma += i * w;
        peso += w;
      }
      av.indice = peso == 0 ? null : soma / peso;
    }
    final ordenados = g.where((x) => x.indice != null).toList()..sort((a, b) => b.indice!.compareTo(a.indice!));
    for (final (pos, av) in ordenados.indexed) {
      av.grupo = ordenados.length;
      if (ordenados.length < 3) continue;
      final quarto = (ordenados.length / 4).ceil();
      av.classe = pos < quarto ? 'Reposição' : (pos >= ordenados.length - quarto ? 'Descarte' : 'Média');
    }
  }

  final r = soAtivos ? lista.where((x) => x.animal['status'] == 'Ativo').toList() : lista;
  return r..sort((a, b) => (b.indice ?? 0).compareTo(a.indice ?? 0));
}

/// Touros pela média do índice das crias (só com 2 crias ou mais avaliadas).
List<MediaTouro> mediaPorTouro([List<AvaliacaoAnimal>? avaliacoes]) {
  final todos = avaliacoes ?? avaliarRebanho(soAtivos: false);
  final porTouro = <String, List<double>>{};
  final nomes = <String, String>{};
  for (final av in todos) {
    final pai = _t(av.animal['pai']).trim();
    if (pai.isEmpty || av.indice == null) continue;
    final k = pai.toLowerCase();
    nomes.putIfAbsent(k, () => pai);
    porTouro.putIfAbsent(k, () => []).add(av.indice!);
  }
  return [
    for (final e in porTouro.entries)
      if (e.value.length >= 2) MediaTouro(nomes[e.key]!, e.value.length, e.value.reduce((a, b) => a + b) / e.value.length),
  ]..sort((a, b) => b.media.compareTo(a.media));
}
