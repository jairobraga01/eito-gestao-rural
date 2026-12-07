// Produção de volumoso: silagem, feno, pré-secado, capineira e cana. Cada
// produção guarda a área, as datas, as toneladas colhidas (matéria verde), a
// matéria seca e o custo; as retiradas para o trato descontam do estoque.
// O estoque em matéria seca entra no orçamento forrageiro da seca.
//
// volumosos: {nome, tipo, area_ha, plantio, colheita, toneladas, ms_pct, custo, retiradas: [{data, toneladas}]}
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';

const tiposVolumoso = ['Silagem de milho', 'Silagem de sorgo', 'Silagem de capim', 'Feno', 'Pré-secado', 'Capineira', 'Cana-de-açúcar', 'Outro'];

/// Matéria seca típica de cada tipo (%), usada quando não se informa.
const msPadrao = {
  'Silagem de milho': 33.0,
  'Silagem de sorgo': 30.0,
  'Silagem de capim': 25.0,
  'Feno': 88.0,
  'Pré-secado': 50.0,
  'Capineira': 20.0,
  'Cana-de-açúcar': 28.0,
};

class Volumoso {
  Volumoso(this.reg);
  final Reg reg;
  String get nome => _t(reg['nome']).isEmpty ? _t(reg['tipo']) : _t(reg['nome']);
  double get colhido => _num(reg['toneladas']) ?? 0;
  double get ms => _num(reg['ms_pct']) ?? msPadrao[reg['tipo']] ?? 30;
  List<Reg> get retiradas => [
        for (final r in (reg['retiradas'] as List?) ?? const [])
          if (r is Map) Map<String, Object?>.from(r),
      ]..sort((a, b) => _t(b['data']).compareTo(_t(a['data'])));
  double get retirado => retiradas.fold(0.0, (s, r) => s + (_num(r['toneladas']) ?? 0));
  double get saldo => colhido - retirado;
  double get saldoMs => saldo * ms / 100;
  double? get custoPorTonelada => colhido <= 0 || _num(reg['custo']) == null ? null : _num(reg['custo'])! / colhido;
  double? get produtividade {
    final a = _num(reg['area_ha']);
    return a == null || a <= 0 || colhido <= 0 ? null : colhido / a;
  }
}

List<Volumoso> volumosos() => [
      for (final v in Db.registros('volumosos'))
        if (_int(v['propriedade_id']) == Db.pid) Volumoso(v),
    ]..sort((a, b) => _t(b.reg['colheita']).compareTo(_t(a.reg['colheita'])));

/// Toneladas de matéria seca em estoque (todas as produções da propriedade).
double estoqueMsToneladas() => volumosos().fold(0.0, (s, v) => s + (v.saldo > 0 ? v.saldoMs : 0));

Future<int> salvarVolumoso(Reg v, {int? id}) async {
  final dados = {...v, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('volumosos', {'retiradas': <Reg>[], ...dados});
  await Db.atualizar('volumosos', id, dados);
  return id;
}

/// Cada retirada vai como item próprio da lista (arrayUnion), com uma marca
/// única: dois aparelhos lançando sem sinal não apagam a retirada do outro.
Future<void> retirarVolumoso(Volumoso v, String data, double toneladas) => Db.lista('volumosos', _int(v.reg['id'])!, 'retiradas', {
      'data': data,
      'toneladas': toneladas,
      'marca': '${DateTime.now().microsecondsSinceEpoch}${Db.autor?.uid ?? ''}',
    });

/// Tira a retirada exata (não pela posição, que pode ter mudado).
Future<void> desfazerRetirada(Volumoso v, int indice) {
  final l = v.retiradas;
  if (indice < 0 || indice >= l.length) return Future.value();
  final r = l[indice];
  // Retirada antiga, sem marca: regrava a lista sem ela.
  if (r['marca'] == null) {
    return Db.atualizar('volumosos', _int(v.reg['id'])!, {'retiradas': l..removeAt(indice)});
  }
  return Db.lista('volumosos', _int(v.reg['id'])!, 'retiradas', r, tirar: true);
}
