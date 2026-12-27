// Importação do histórico vindo de outro aplicativo ou de planilha: pesagens,
// vacinas e remédios, e reprodução (inseminação/monta e diagnóstico). Cada
// linha é ligada ao animal pelo brinco (ou brinco eletrônico / número
// oficial) e conferida antes de gravar; o que já existe não é repetido.
import '../util/formato.dart';
import 'db.dart';
import 'importar_animais.dart' show dataImportada, lerCsv;
import 'importar_iatf.dart' show codigoBrinco;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

enum TipoHistorico { pesagens, sanidade, reproducao }

const nomesHistorico = {
  TipoHistorico.pesagens: 'Pesagens',
  TipoHistorico.sanidade: 'Vacinas e remédios',
  TipoHistorico.reproducao: 'Reprodução (inseminação, monta e diagnóstico)',
};

/// Colunas aceitas de cada tipo (nomes sem acento e em minúsculas).
const colunasHistorico = <TipoHistorico, Map<String, List<String>>>{
  TipoHistorico.pesagens: {
    'brinco': ['brinco', 'animal', 'numero', 'id', 'identificacao', 'brinco visual', 'rfid', 'brinco eletronico', 'sisbov'],
    'data': ['data', 'data da pesagem', 'data pesagem', 'dt pesagem', 'dia'],
    'peso': ['peso', 'peso (kg)', 'peso kg', 'kg', 'peso vivo'],
    'evento': ['evento', 'tipo', 'motivo', 'manejo'],
  },
  TipoHistorico.sanidade: {
    'brinco': ['brinco', 'animal', 'numero', 'id', 'identificacao', 'brinco visual', 'rfid', 'brinco eletronico', 'sisbov'],
    'data': ['data', 'data da aplicacao', 'data aplicacao', 'dia'],
    'produto': ['produto', 'vacina', 'medicamento', 'remedio', 'aplicacao', 'principio ativo'],
    'tipo': ['tipo', 'categoria', 'grupo'],
    'dose': ['dose', 'dosagem', 'quantidade'],
    'carencia': ['carencia', 'carencia (dias)', 'dias de carencia'],
    'proxima': ['proxima', 'proxima aplicacao', 'proxima dose', 'reforco'],
  },
  TipoHistorico.reproducao: {
    'brinco': ['brinco', 'animal', 'femea', 'vaca', 'matriz', 'numero', 'id', 'rfid', 'sisbov'],
    'data': ['data', 'data da ia', 'data ia', 'data iatf', 'data inseminacao', 'data da inseminacao', 'data servico', 'data do servico', 'data cobertura'],
    'tipo': ['tipo', 'servico', 'tipo de servico', 'metodo'],
    'touro': ['touro', 'semen', 'pai', 'reprodutor'],
    'diagnostico': ['diagnostico', 'resultado', 'dg', 'prenhez', 'situacao'],
    'data_diagnostico': ['data diagnostico', 'data do diagnostico', 'data dg', 'data do dg'],
  },
};

String _chave(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const para = 'aaaaaeeeeiiiiooooouuuuc';
  final b = StringBuffer();
  for (final ch in s.trim().toLowerCase().split('')) {
    final i = de.indexOf(ch);
    b.write(i < 0 ? ch : para[i]);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ');
}

/// Data em texto (dd/mm/aaaa, aaaa-mm-dd ou número de série do Excel).
String? dataHistorico(String s) => dataImportada(s);

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

String diagnosticoDaPlanilha(String s) {
  final k = _chave(s);
  // Palavra inteira: "Pendente", "Pariu" ou "Provável" não são "P" (prenhe).
  if (RegExp(r'^(perda|perdeu|aborto|abortou)(?![a-z0-9])').hasMatch(k)) return 'Vazia';
  if (RegExp(r'^(p|prenhe|prenha|positivo|positiva|pos|\+|gestante|cheia|sim)(?![a-z0-9])').hasMatch(k)) return 'Prenhe';
  if (RegExp(r'^(v|vazia|vazio|negativo|negativa|neg|-|nao|falhada)(?![a-z0-9])').hasMatch(k)) return 'Vazia';
  return 'Pendente';
}

String _tipoServico(String s) {
  final k = _chave(s);
  if (k.contains('iatf')) return 'IATF';
  if (k.contains('monta') || k.contains('touro') || k == 'mn') return 'Monta natural';
  if ((k == 'te' || k.contains('embri'))) return 'TE';
  return 'IA';
}

String _tipoSanidade(String tipo, String produto) {
  final k = _chave('$tipo $produto');
  if (RegExp(r'vacin|aftosa|brucel|raiva|clostr|botul|leptos|ibr|bvd').hasMatch(k)) return 'Vacinação';
  if (RegExp(r'vermif|ivermec|doramec|abamec|albend|carrapat|mosquic|parasit|pour').hasMatch(k)) return 'Antiparasitário';
  return 'Tratamento';
}

class LinhaHistorico {
  LinhaHistorico(this.numero, this.valores);
  final int numero;
  final Reg valores;
  final erros = <String>[];
  bool repetida = false;
  String brinco = '';
  bool get ok => erros.isEmpty && !repetida;
}

class ConferenciaHistorico {
  ConferenciaHistorico(this.tipo, this.linhas, this.ignoradas, this.erroGeral);
  final TipoHistorico tipo;
  final List<LinhaHistorico> linhas;
  final List<String> ignoradas;
  final String? erroGeral;
  Iterable<LinhaHistorico> get boas => linhas.where((l) => l.ok);
}

Reg? _animalPorCodigo(String c, Map<String, Reg> porCodigo) => porCodigo[codigoBrinco(c)];

ConferenciaHistorico conferirHistorico(TipoHistorico tipo, String texto, {String? hoje}) {
  final dia = hoje ?? _iso(DateTime.now());
  final tab = lerCsv(texto);
  if (tab.isEmpty) return ConferenciaHistorico(tipo, [], [], 'A planilha está vazia.');
  final cols = colunasHistorico[tipo]!;
  final mapa = <int, String>{};
  final ignoradas = <String>[];
  for (var i = 0; i < tab.first.length; i++) {
    final k = _chave(tab.first[i]);
    String? achou;
    for (final e in cols.entries) {
      if (e.value.contains(k) && !mapa.containsValue(e.key)) {
        achou = e.key;
        break;
      }
    }
    if (achou != null) {
      mapa[i] = achou;
    } else if (k.isNotEmpty) {
      ignoradas.add(tab.first[i].trim());
    }
  }
  final obrigatorias = switch (tipo) {
    TipoHistorico.pesagens => ['brinco', 'data', 'peso'],
    TipoHistorico.sanidade => ['brinco', 'data', 'produto'],
    TipoHistorico.reproducao => ['brinco', 'data'],
  };
  final faltam = obrigatorias.where((o) => !mapa.containsValue(o)).toList();
  if (faltam.isNotEmpty) {
    return ConferenciaHistorico(tipo, [], ignoradas, 'Faltam as colunas: ${faltam.join(', ')}. A primeira linha precisa ter os nomes.');
  }
  // Animais da propriedade aberta (e os que já saíram, para histórico de vendidos).
  final porCodigo = <String, Reg>{};
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid) continue;
    for (final c in [a['sisbov'], a['rfid'], a['brinco']]) {
      final k = codigoBrinco(_t(c));
      if (k.isEmpty) continue;
      final atual = porCodigo[k];
      if (atual == null || (atual['status'] != 'Ativo' && a['status'] == 'Ativo')) porCodigo[k] = a;
    }
  }
  final existentes = <String>{
    if (tipo == TipoHistorico.pesagens)
      for (final p in Db.registros('pesagens')) '${p['animal_id']}|${_dia(p['data'])}|${(p['peso'] as num?)?.toDouble()}',
    if (tipo == TipoHistorico.sanidade)
      for (final s in Db.registros('sanidade')) '${s['animal_id']}|${_dia(s['data'])}|${_chave(_t(s['produto']))}',
    if (tipo == TipoHistorico.reproducao)
      for (final r in Db.registros('reproducoes')) '${r['femea_id']}|${_dia(r['data'])}',
  };
  final vistos = <String>{};
  final linhas = <LinhaHistorico>[];
  for (var r = 1; r < tab.length; r++) {
    final cel = tab[r];
    final d = {for (final e in mapa.entries) e.value: e.key < cel.length ? cel[e.key].trim() : ''};
    if (d.values.every((v) => v.isEmpty)) continue;
    final l = LinhaHistorico(r + 1, {})..brinco = d['brinco'] ?? '';
    linhas.add(l);
    final a = _animalPorCodigo(l.brinco, porCodigo);
    if (a == null) l.erros.add('animal ${l.brinco} não cadastrado nesta propriedade');
    final data = dataHistorico(d['data'] ?? '');
    if (data == null) l.erros.add('data inválida');
    if (data != null && data.compareTo(dia) > 0) l.erros.add('data no futuro');
    if (l.erros.isNotEmpty || a == null || data == null) continue;
    // Brinco reaproveitado: o histórico antigo é de outro animal.
    final nasc = _dia(a['nascimento']);
    if (nasc.length == 10 && data.compareTo(nasc) < 0) {
      l.erros.add('data antes do nascimento do animal ${l.brinco} (${nasc.substring(8)}/${nasc.substring(5, 7)}/${nasc.substring(0, 4)}): brinco reaproveitado?');
      continue;
    }
    final id = _int(a['id'])!;
    String chave;
    switch (tipo) {
      case TipoHistorico.pesagens:
        final peso = lerNumero((d['peso'] ?? '').toLowerCase().replaceAll('kg', ''));
        if (peso == null || peso <= 0 || peso > 2000) {
          l.erros.add('peso inválido');
          continue;
        }
        l.valores.addAll({'animal_id': id, 'data': data, 'peso': peso, 'evento': (d['evento'] ?? '').isEmpty ? 'Rotina' : d['evento']});
        chave = '$id|$data|$peso';
      case TipoHistorico.sanidade:
        final produto = d['produto'] ?? '';
        if (produto.isEmpty) {
          l.erros.add('sem produto');
          continue;
        }
        l.valores.addAll({
          'animal_id': id,
          'data': data,
          'produto': produto,
          'tipo': _tipoSanidade(d['tipo'] ?? '', produto),
          if ((d['dose'] ?? '').isNotEmpty) 'dose': d['dose'],
          if (lerNumero(d['carencia'] ?? '') != null) 'carencia': lerNumero(d['carencia']!)!.round(),
          if (dataHistorico(d['proxima'] ?? '') != null) 'proxima': dataHistorico(d['proxima']!),
          'obs': 'Importado de planilha',
        });
        chave = '$id|$data|${_chave(produto)}';
      case TipoHistorico.reproducao:
        if (a['sexo'] != 'F') {
          l.erros.add('o animal ${l.brinco} não é fêmea');
          continue;
        }
        final diag = diagnosticoDaPlanilha(d['diagnostico'] ?? '');
        final dataDiag = dataHistorico(d['data_diagnostico'] ?? '');
        if (dataDiag != null && dataDiag.compareTo(dia) > 0) {
          l.erros.add('data do diagnóstico no futuro');
          continue;
        }
        l.valores.addAll({
          'femea_id': id,
          'data': data,
          'tipo': _tipoServico(d['tipo'] ?? ''),
          if ((d['touro'] ?? '').isNotEmpty) 'touro': d['touro'],
          'diagnostico': diag,
          'data_diagnostico': diag == 'Pendente' ? null : (dataDiag ?? data),
          'parto_previsto': diag == 'Prenhe' ? Db.partoPrevisto(data) : null,
          'obs': Db.obsHistorico,
        });
        chave = '$id|$data';
    }
    if (existentes.contains(chave) || !vistos.add(chave)) l.repetida = true;
  }
  if (tipo == TipoHistorico.reproducao) _fecharPrenhezes([for (final l in linhas) if (l.ok) l], dia);
  return ConferenciaHistorico(tipo, linhas, ignoradas, null);
}

int _dias(String de, String ate) => DateTime.parse(ate).difference(DateTime.parse(de)).inDays;

/// A planilha não traz o parto. Para a prenhez antiga não ficar aberta para
/// sempre, ela fecha com, nesta ordem: a cria da vaca nascida perto do parto
/// previsto; perda, se a vaca foi coberta de novo antes de poder parir; ou o
/// parto estimado na data prevista, se já houve outro serviço depois ou se o
/// previsto venceu há mais de 60 dias.
void _fecharPrenhezes(List<LinhaHistorico> linhas, String hoje) {
  final servicos = <int, Set<String>>{};
  for (final r in Db.registros('reproducoes')) {
    if (_dia(r['data']).length == 10) servicos.putIfAbsent(_int(r['femea_id']) ?? 0, () => {}).add(_dia(r['data']));
  }
  for (final l in linhas) {
    servicos.putIfAbsent(l.valores['femea_id'] as int, () => {}).add(l.valores['data'] as String);
  }
  final crias = <int, List<Reg>>{};
  for (final a in Db.registros('animais')) {
    if (_int(a['mae_id']) case final m? when _dia(a['nascimento']).length == 10) crias.putIfAbsent(m, () => []).add(a);
  }
  final usadas = {for (final r in Db.registros('reproducoes')) ?_int(r['cria_id'])};
  for (final l in linhas) {
    final v = l.valores;
    if (v['diagnostico'] != 'Prenhe') continue;
    final femea = v['femea_id'] as int, data = v['data'] as String, previsto = v['parto_previsto'] as String;
    final cria = (crias[femea] ?? const <Reg>[])
        .where((c) => _dias(previsto, _dia(c['nascimento'])).abs() <= 30 && !usadas.contains(_int(c['id'])))
        .firstOrNull;
    if (cria != null) {
      usadas.add(_int(cria['id'])!);
      v.addAll({'parto_data': _dia(cria['nascimento']), 'cria_id': _int(cria['id'])});
      continue;
    }
    final depois = (servicos[femea]!.where((d) => d.compareTo(data) > 0).toList()..sort()).firstOrNull;
    if (depois != null && _dias(depois, previsto) > 30) {
      v.addAll({'diagnostico': 'Vazia', 'perda': true, 'parto_previsto': null});
    } else if (depois != null || Db.prenhezImportadaVencida(v, hoje)) {
      v.addAll(Db.partoEstimado(v));
    }
  }
}

/// Grava as linhas boas. Devolve quantas.
Future<int> gravarHistorico(ConferenciaHistorico c) async {
  final boas = c.boas.toList();
  if (c.tipo == TipoHistorico.pesagens) {
    await Db.lancarPesagens([for (final l in boas) l.valores]);
    return boas.length;
  }
  final tabela = c.tipo == TipoHistorico.sanidade ? 'sanidade' : 'reproducoes';
  // Vacinas: um lançamento por data e produto, como no manejo feito no app.
  final grupos = <String, String>{};
  for (final l in boas) {
    if (c.tipo == TipoHistorico.sanidade) {
      final k = '${l.valores['data']}|${_chave(_t(l.valores['produto']))}';
      l.valores['grupo'] = grupos.putIfAbsent(k, () => '${Db.novoId()}');
    }
    await Db.inserir(tabela, l.valores);
  }
  return boas.length;
}

/// Modelos para baixar.
const modelosHistorico = {
  TipoHistorico.pesagens: 'brinco;data;peso;evento\n101;15/03/2026;420;Rotina\n102;15/03/2026;198;Desmama\n',
  TipoHistorico.sanidade: 'brinco;data;produto;tipo;dose;carencia;proxima\n101;10/02/2026;Aftosa;Vacinação;5 ml;0;\n102;10/02/2026;Ivermectina;Antiparasitário;10 ml;35;10/05/2026\n',
  TipoHistorico.reproducao: 'brinco;data;tipo;touro;diagnostico;data diagnostico\n101;05/11/2025;IATF;Bravo;Prenhe;10/12/2025\n103;05/11/2025;IATF;Bravo;Vazia;10/12/2025\n',
};
