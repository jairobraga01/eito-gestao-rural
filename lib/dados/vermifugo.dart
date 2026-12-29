// Rodízio do vermífugo: avisa quando o lote vai tomar de novo o mesmo grupo de
// princípio ativo e guarda o exame de fezes (OPG) antes e depois.
//
// config 'vermifugos': {nome do produto em minúsculas: grupo}
// diario, tipo 'exame_fezes': {data, lote_id, produto, opg_antes, opg_depois, depois_em}
import '../util/util.dart' show semAcento;
import 'db.dart';
import 'dia_a_dia.dart' show doDiario;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';

const grupoLactona = 'Lactonas (ivermectina, doramectina, moxidectina…)';
const grupoBenzimidazol = 'Benzimidazóis (albendazol, fenbendazol…)';
const grupoLevamisol = 'Levamisol';
const grupoSalicilanilida = 'Closantel, nitroxinil';
const gruposVermifugo = [grupoLactona, grupoBenzimidazol, grupoLevamisol, grupoSalicilanilida, 'Não é vermífugo'];

const _ativos = <(String, String)>[
  ('mectina', grupoLactona), // iver, dora, aba, epri
  ('moxidect', grupoLactona),
  // Marcas conhecidas; a pessoa pode corrigir na tela.
  ('ivomec', grupoLactona),
  ('dectomax', grupoLactona),
  ('cydectin', grupoLactona),
  ('bendazol', grupoBenzimidazol),
  ('valbazen', grupoBenzimidazol),
  ('panacur', grupoBenzimidazol),
  ('levamis', grupoLevamisol),
  ('ripercol', grupoLevamisol),
  ('closantel', grupoSalicilanilida),
  ('nitroxinil', grupoSalicilanilida),
];

String _chave(String produto) => semAcento(produto).toLowerCase().trim();

/// Grupo do produto: o que a pessoa disse ou o que o nome mostra. null: não dá para saber.
String? grupoDoVermifugo(String produto) {
  final k = _chave(produto);
  final dito = Db.registro('config', 'vermifugos')?[k];
  if (dito is String) return dito;
  final r = {for (final (parte, g) in _ativos) if (k.contains(parte)) g};
  return r.length == 1 ? r.single : null; // associação de dois grupos: a pessoa diz
}

Future<void> dizerGrupo(String produto, String grupo) =>
    Db.salvarConfig('vermifugos', {...?Db.registro('config', 'vermifugos'), _chave(produto): grupo});

class UsoVermifugo {
  UsoVermifugo(this.data, this.produto, this.grupo, this.animais);
  final String data, produto;
  final String? grupo;
  int animais;
}

/// Produtos antiparasitários já usados aqui que o Eito não sabe de que grupo são.
List<String> produtosSemGrupo() => ({
      for (final s in Db.registros('sanidade'))
        if (s['tipo'] == 'Antiparasitário' && _t(s['produto']).trim().isNotEmpty && grupoDoVermifugo(_t(s['produto'])) == null) _t(s['produto']).trim(),
    }.toList()
      ..sort());

/// Vermífugos dados a estes animais, do mais novo para o mais velho. Só conta o
/// que pegou pelo menos um terço deles: o tratamento de um só não é o do lote.
List<UsoVermifugo> usosDeVermifugo(Set<int> ids) {
  if (ids.isEmpty) return const [];
  final r = <(String, String), UsoVermifugo>{}, quem = <(String, String), Set<int>>{};
  for (final s in Db.registros('sanidade')) {
    final id = _int(s['animal_id']), produto = _t(s['produto']).trim();
    if (s['tipo'] != 'Antiparasitário' || !ids.contains(id) || _dia(s['data']).isEmpty) continue;
    final g = grupoDoVermifugo(produto);
    if (g == 'Não é vermífugo') continue;
    final k = (_dia(s['data']), _chave(produto));
    final u = r.putIfAbsent(k, () => UsoVermifugo(k.$1, produto, g, 0));
    if (quem.putIfAbsent(k, () => {}).add(id!)) u.animais++;
  }
  return r.values.where((u) => u.animais * 3 >= ids.length).toList()..sort((a, b) => b.data.compareTo(a.data));
}

/// Aviso antes de dar [produto] em [data], ou null quando muda de grupo (ou não dá para saber).
String? avisoRepetido(String produto, Set<int> ids, String data) {
  final g = grupoDoVermifugo(produto);
  if (g == null || g == 'Não é vermífugo') return null;
  final u = usosDeVermifugo(ids).where((x) => x.data.compareTo(data) < 0).firstOrNull;
  if (u == null || u.grupo != g) return null;
  return 'A última dose, em ${_br(u.data)}, foi ${u.produto}, do mesmo grupo. Repetir sempre o mesmo cria verme resistente. '
      'Troque de grupo ou faça o exame de fezes com o veterinário.';
}

String _br(String iso) => iso.length < 10 ? iso : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';

List<Reg> examesDeFezes() => doDiario('exame_fezes');

/// Quanto o remédio reduziu os ovos (%), com os dois exames. null: falta um.
double? reducaoOpg(Reg r) {
  final a = _num(r['opg_antes']), d = _num(r['opg_depois']);
  return a == null || d == null || a <= 0 ? null : (1 - d / a) * 100;
}

/// Abaixo disto há suspeita de resistência (critério WAAVP, citado pela Embrapa).
const reducaoMinima = 95.0;
