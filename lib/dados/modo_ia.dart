// Apoio ao Modo Inseminação: lote em andamento (quem falta), aviso de vaca
// fora da fase do protocolo, desfazer o último registro, comando de voz e
// resumo do dia para o WhatsApp.
import 'db.dart';
import 'iatf.dart';
import 'importar_iatf.dart' show codigoBrinco;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
int _dias(String de, String ate) => DateTime.parse(ate).difference(DateTime.parse(de)).inDays;
String _br(Object? iso) {
  final s = _dia(iso);
  return s.length == 10 ? '${s.substring(8)}/${s.substring(5, 7)}/${s.substring(0, 4)}' : s;
}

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

/// Brinco lido de novo no mesmo dia: a vaca já tem IA (inseminação) ou DG
/// (diagnóstico) lançado em [data], deste ou de outro aparelho. Devolve o
/// aviso, ou null.
String? jaLancadoNoDia(int vacaId, String data, {required bool diagnostico}) {
  for (final r in Db.servicosDaFemea(vacaId)) {
    if (_int(r['femea_id']) != vacaId) continue;
    final hora = _t(r['hora']).isEmpty ? '' : ' às ${r['hora']}';
    if (!diagnostico && _dia(r['data']) == data && r['tipo'] != 'Monta natural') {
      return 'Já tem ${_t(r['tipo']).isEmpty ? 'inseminação' : r['tipo']} lançada hoje$hora'
          '${_t(r['touro']).isEmpty ? '' : ' (touro ${r['touro']})'}.';
    }
    if (diagnostico && r['vazia_por'] != 'reinseminacao') {
      if (_dia(r['data_diagnostico']) == data && (r['diagnostico'] == 'Prenhe' || r['diagnostico'] == 'Vazia')) {
        return 'Já tem diagnóstico lançado hoje: ${_t(r['diagnostico']).toUpperCase()}.';
      }
      if (_dia(r['data_confirmacao']) == data) return 'Já tem o 2º diagnóstico lançado hoje.';
    }
  }
  return null;
}

/// Dias da IA para o 2º diagnóstico (confirmação) aparecer como pendente.
const diasSegundoDg = 45;

bool _daFazenda(Object? femeaId) => _int(Db.registro('animais', femeaId)?['propriedade_id']) == Db.pid;

// ---------- Lote em andamento ----------

/// Protocolos desta propriedade com trabalho para [data]: na inseminação, do D0
/// até 5 dias depois da IATF; no diagnóstico, os que têm vaca aguardando DG.
/// O mais perto da data vem primeiro.
/// Lote do cartão do Modo Inseminação quando não há um em andamento na
/// etapa: o da outra etapa, senão o de D0 mais recente (até 150 dias), para
/// o quadro do lote (vacas sem brinco, incluir vaca) não sumir da tela.
Reg? loteDoCartao(String data, {required bool diagnostico}) {
  for (final d in [diagnostico, !diagnostico]) {
    final l = protocolosEmAndamento(data, diagnostico: d);
    if (l.isNotEmpty) return l.first;
  }
  Reg? melhor;
  for (final p in Db.registros('protocolos')) {
    if (_int(p['propriedade_id']) != Db.pid) continue;
    final d0 = _dia(p['inicio']);
    if (d0.length != 10 || d0.compareTo(data) > 0 || _dias(d0, data) > 150) continue;
    if (melhor == null || d0.compareTo(_dia(melhor['inicio'])) > 0) melhor = p;
  }
  return melhor;
}

List<Reg> protocolosEmAndamento(String data, {required bool diagnostico}) {
  final lista = <(int, Reg)>[];
  for (final p in Db.registros('protocolos')) {
    if (_int(p['propriedade_id']) != Db.pid) continue;
    final ia = dataIaProtocolo(p);
    if (ia == null) continue;
    if (!diagnostico) {
      if (_t(p['inicio']).compareTo(data) > 0 || _dias(ia, data) > 5) continue;
      if (pendenciasLote(p, data, diagnostico: false).faltam.isEmpty) continue;
    } else {
      if (ia.compareTo(data) > 0) continue;
      if (pendenciasLote(p, data, diagnostico: true).faltam.isEmpty) continue;
    }
    lista.add((_dias(ia, data).abs(), Map.of(p)));
  }
  lista.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final x in lista) x.$2];
}

class PendenciasLote {
  PendenciasLote(this.protocolo, this.faltam, this.total);
  final Reg protocolo;
  /// Vacas que ainda faltam (animal), na ordem do brinco.
  final List<Reg> faltam;
  final int total;
  int get feitas => total - faltam.length;
}

/// Quem falta no lote: sem IA (inseminação) ou aguardando 1º/2º DG (diagnóstico).
PendenciasLote pendenciasLote(Reg p, String data, {required bool diagnostico}) {
  final r = resultadoProtocolo(p);
  // Vendida, morta ou transferida depois do D0: o que faltava fazer nela não falta mais.
  bool saiu(VacaIatf v) =>
      v.animal['status'] != 'Ativo' || (p['propriedade_id'] != null && _int(v.animal['propriedade_id']) != _int(p['propriedade_id']));
  if (!diagnostico) {
    final vacas = r.vacas
        .where((v) => v.situacao != SituacaoIatf.descartada && !(v.situacao == SituacaoIatf.semIa && saiu(v)))
        .toList();
    return PendenciasLote(p, [for (final v in vacas) if (v.situacao == SituacaoIatf.semIa) v.animal], vacas.length);
  }
  bool falta(VacaIatf v) {
    if (v.situacao == SituacaoIatf.aguardando) return true;
    final s = v.servico!;
    return v.situacao == SituacaoIatf.prenhe &&
        s['confirmado'] != true &&
        s['data_confirmacao'] == null &&
        s['parto_data'] == null &&
        _t(s['data']).isNotEmpty &&
        _dias(_dia(s['data']), data) >= diasSegundoDg;
  }

  final vacas = r.vacas.where((v) => v.servico != null && !(falta(v) && saiu(v))).toList();
  return PendenciasLote(p, [for (final v in vacas) if (falta(v)) v.animal], vacas.length);
}

// ---------- Fora da fase ----------

/// Aviso quando a vaca está num protocolo e [data] não é o dia da IATF
/// (inseminação), ou ainda não chegou o dia do DG do lote (diagnóstico).
String? avisoForaDaFase(int vacaId, String data, {required bool diagnostico, Reg? servico}) {
  if (diagnostico) {
    if (servico == null || servico['diagnostico'] != 'Pendente' || _t(servico['data']).isEmpty) return null;
    final p = Db.registro('protocolos', servico['protocolo_id']);
    final dg = _int(p?['dg_dias']) ?? 30;
    final dias = _dias(_dia(servico['data']), data);
    if (dias >= dg) return null;
    return 'O DG ${p == null ? '' : 'do lote ${p['nome']} '}está previsto para ${_br(Db.dataEtapa(_dia(servico['data']), dg))} '
        '($dg dias da IA). Hoje são $dias dias.';
  }
  Reg? achado;
  var menor = 1 << 30;
  for (final p in Db.registros('protocolos')) {
    if (!((p['femeas'] as List?) ?? const []).map(_int).contains(vacaId)) continue;
    final ia = dataIaProtocolo(p);
    if (ia == null || _t(p['inicio']).compareTo(data) > 0 || _dias(ia, data) > 10) continue;
    final d = _dias(ia, data).abs();
    if (d < menor) {
      menor = d;
      achado = p;
    }
  }
  if (achado == null) return null;
  final descartes = {for (final d in (achado['descartes'] as List?) ?? const []) _int(d)};
  if (descartes.contains(vacaId)) return 'Ela está como DESCARTE no protocolo ${achado['nome']}.';
  final ia = dataIaProtocolo(achado)!;
  if (ia == data) return null;
  final hoje = _dias(_dia(achado['inicio']), data);
  return 'Protocolo ${achado['nome']}: IATF prevista para ${_br(ia)}. Hoje é o D$hoje'
      '${_dias(ia, data).abs() > 5 ? ', e a inseminação não fica ligada ao lote' : ''}.';
}

/// Brinco digitado ou falado sem os zeros ("1" acha a "01") nesta fazenda.
Reg? animalPorBrinco(String codigo) {
  final k = codigoBrinco(codigo);
  if (k.isEmpty) return null;
  final achados = [
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid && codigoBrinco(_t(a['brinco'])) == k) a,
  ]..sort((x, y) => (x['status'] == 'Ativo' ? 0 : 1).compareTo(y['status'] == 'Ativo' ? 0 : 1));
  if (achados.isEmpty) {
    // Brinco trocado: o número antigo ainda acha a vaca.
    for (final a in Db.registros('animais')) {
      if (_int(a['propriedade_id']) == Db.pid &&
          ((a['brincos_antigos'] as List?) ?? const []).any((b) => codigoBrinco(_t(b is Map ? b['brinco'] : b)) == k)) {
        return Map.of(a);
      }
    }
  }
  return achados.isEmpty ? null : Map.of(achados.first);
}

// ---------- Desfazer ----------

const _tabelasDesfazer = ['reproducoes', 'semens', 'escores', 'protocolos', 'animais'];

/// Foto do que um registro do Modo Inseminação pode mudar, mais a lista do
/// que este aparelho gravou depois dela. O "Desfazer" só volta o que está
/// nessa lista: o que outro celular lançou no meio-tempo fica como está.
class FotoIa {
  FotoIa._(this.antes, this.mudados);
  final Map<String, Map<int, Reg>> antes;
  final Set<(String, String)> mudados;

  /// Para de anotar (o registro terminou).
  void terminar() => Db.pararRegistro(mudados);
}

FotoIa fotoIa() => FotoIa._({
      for (final t in _tabelasDesfazer)
        t: {for (final r in Db.registros(t)) if (_int(r['id']) != null) _int(r['id'])!: Map.of(r)},
    }, Db.comecarRegistro());

bool _igual(Reg a, Reg b) => a.length == b.length && a.keys.every((k) => '${a[k]}' == '${b[k]}');

/// O que este aparelho mudou desde a [foto], com o valor de antes de cada
/// registro (null = foi criado depois da foto): {tabela: {id: antes}}.
Map<String, Map<int, Reg?>> mudancasDesde(FotoIa foto) => {
      for (final t in _tabelasDesfazer)
        t: {
          for (final (tab, id) in foto.mudados)
            if (tab == t && _int(id) != null) _int(id)!: foto.antes[t]?[_int(id)!],
        },
    };

/// Volta ao que estava na foto só os registros que este aparelho mudou depois
/// dela: apaga o que criou e devolve os campos mudados (inclusive as doses do
/// sêmen). Devolve quantos registros mudou.
Future<int> desfazerIa(FotoIa foto) async {
  foto.terminar();
  return desfazerMudancas(mudancasDesde(foto));
}

/// Volta cada registro de [antes] ao valor guardado (null = apaga o que foi criado).
Future<int> desfazerMudancas(Map<String, Map<int, Reg?>> antes) async {
  var n = 0;
  for (final t in _tabelasDesfazer) {
    for (final MapEntry(key: id, value: velho) in (antes[t] ?? const <int, Reg?>{}).entries) {
      final atual = Db.registro(t, id);
      if (velho == null) {
        if (atual != null) {
          await Db.excluir(t, id);
          n++;
        }
      } else if (atual == null) {
        await Db.inserir(t, velho);
        n++;
      } else if (!_igual(atual, velho)) {
        await Db.atualizar(t, id, {
          for (final k in atual.keys) if (k != 'id' && !velho.containsKey(k)) k: null,
          for (final k in velho.keys) if (k != 'id') k: velho[k],
        });
        n++;
      }
    }
  }
  return n;
}

// ---------- Voz ----------

class ComandoVozIa {
  String? brinco;
  /// 'prenhe', 'vazia', 'inseminar' ou 'descarte'.
  String? acao;
  String? sexo;
  String? touro;
  bool get vazio => brinco == null && acao == null && sexo == null && touro == null;
}

const _numerosFalados = {
  'zero': '0', 'um': '1', 'uma': '1', 'dois': '2', 'duas': '2', 'tres': '3', 'quatro': '4', 'cinco': '5',
  'seis': '6', 'sete': '7', 'oito': '8', 'nove': '9', 'dez': '10',
};

/// Entende frases como "brinco 23 prenhe", "23 vazia macho", "45 Bravo" ou
/// "insemina 12". [touros]: nomes dos touros cadastrados em Sêmen.
ComandoVozIa lerComandoVozIa(String frase, List<String> touros) {
  final c = ComandoVozIa();
  final k = _chave(frase).replaceAll(RegExp(r'[.,;!?]'), ' ');
  final palavras = k.split(' ').where((p) => p.isNotEmpty).toList();
  // Número do brinco: dígitos juntos ("2 3" vira 23) ou falado por extenso.
  final digitos = RegExp(r'\d+(?:\s+\d+)*').firstMatch(k);
  if (digitos != null) {
    c.brinco = digitos[0]!.replaceAll(' ', '');
  } else {
    final idx = palavras.indexWhere((p) => p == 'brinco' || p == 'vaca');
    for (final p in idx < 0 ? palavras : palavras.skip(idx + 1)) {
      if (_numerosFalados.containsKey(p)) {
        c.brinco = _numerosFalados[p];
        break;
      }
    }
  }
  bool tem(String r) => RegExp(r).hasMatch(k);
  if (tem(r'\b(prenhe|prenha|prenhes|positiv[oa]|cheia|confirma)')) {
    c.acao = 'prenhe';
  } else if (tem(r'\b(vazia|vazio|negativ[oa]|falhada|perdeu|perda)')) {
    c.acao = 'vazia';
  } else if (tem(r'\b(descarte|descartar|refugo)')) {
    c.acao = 'descarte';
  } else if (tem(r'\b(insemin|registr|feito|pronto)')) {
    c.acao = 'inseminar';
  }
  if (tem(r'\bmacho\b')) {
    c.sexo = 'Macho';
  } else if (tem(r'\bfemea\b')) {
    c.sexo = 'Fêmea';
  }
  for (final t in touros) {
    final n = _chave(t);
    if (n.isEmpty) continue;
    final primeira = n.split(' ').first;
    if (k.contains(n) || (primeira.length >= 3 && palavras.contains(primeira))) {
      c.touro = t;
      break;
    }
  }
  return c;
}

// ---------- Resumo do dia ----------

/// Texto do manejo de [data] para o WhatsApp: inseminações por touro e
/// inseminador, diagnósticos com a taxa e, se houver [lote], quem faltou.
String resumoDiaIa(String data, {Reg? lote, bool diagnostico = false}) {
  final ias = <Reg>[], dgs = <Reg>[], conf = <Reg>[];
  for (final r in Db.registros('reproducoes')) {
    if (r['tipo'] == 'Monta natural' || !_daFazenda(r['femea_id'])) continue;
    if (_dia(r['data']) == data) ias.add(r);
    // O serviço fechado sozinho pela nova IA não é diagnóstico.
    if (_dia(r['data_diagnostico']) == data && (r['diagnostico'] == 'Prenhe' || r['diagnostico'] == 'Vazia') && r['perda'] != true
        && r['vazia_por'] != 'reinseminacao') {
      dgs.add(r);
    }
    if (_dia(r['data_confirmacao']) == data) conf.add(r);
  }
  String brinco(Reg r) => _t(Db.registro('animais', r['femea_id'])?['brinco']);
  List<String> ordenar(Iterable<String> b) => b.toList()..sort(Db.compararBrinco);
  final f = Db.registro('propriedades', Db.pid);
  final b = StringBuffer('*Inseminação · ${_br(data)}*');
  if (_t(f?['nome']).isNotEmpty) b.write(' · ${f!['nome']}');
  b.writeln();
  if (ias.isNotEmpty) {
    b
      ..writeln()
      ..writeln('*Inseminadas: ${ias.length}*');
    final porTouro = <String, int>{};
    for (final r in ias) {
      final t = _t(r['touro']).isEmpty ? 'Touro não informado' : _t(r['touro']);
      porTouro[t] = (porTouro[t] ?? 0) + 1;
    }
    for (final e in porTouro.entries) {
      b.writeln('• ${e.key}: ${e.value} dose${e.value == 1 ? '' : 's'}');
    }
    final insem = {for (final r in ias) if (_t(r['inseminador']).isNotEmpty) _t(r['inseminador'])};
    if (insem.isNotEmpty) b.writeln('Inseminador: ${insem.join(', ')}');
    final p = lote ?? Db.registro('protocolos', ias.first['protocolo_id']);
    final dg = _int(p?['dg_dias']) ?? 30;
    b.writeln('DG a partir de ${_br(Db.dataEtapa(data, dg))}');
  }
  if (dgs.isNotEmpty) {
    final prenhes = dgs.where((r) => r['diagnostico'] == 'Prenhe').toList();
    final vazias = dgs.where((r) => r['diagnostico'] == 'Vazia').toList();
    b
      ..writeln()
      ..writeln('*Diagnóstico: ${prenhes.length} prenhes de ${dgs.length} (${(prenhes.length * 100 / dgs.length).round()}%)*');
    if (prenhes.isNotEmpty) b.writeln('Prenhes: ${ordenar(prenhes.map(brinco)).join(', ')}');
    if (vazias.isNotEmpty) b.writeln('Vazias: ${ordenar(vazias.map(brinco)).join(', ')}');
  }
  if (conf.isNotEmpty) {
    final perdas = conf.where((r) => r['perda'] == true).toList();
    b
      ..writeln()
      ..writeln('*2º diagnóstico: ${conf.length - perdas.length} confirmadas, ${perdas.length} perdas*');
    if (perdas.isNotEmpty) b.writeln('Perdas: ${ordenar(perdas.map(brinco)).join(', ')}');
  }
  if (ias.isEmpty && dgs.isEmpty && conf.isEmpty) {
    b
      ..writeln()
      ..writeln('Nenhum registro neste dia.');
  }
  if (lote != null) {
    final pend = pendenciasLote(lote, data, diagnostico: diagnostico);
    b
      ..writeln()
      ..writeln('*Lote ${lote['nome']}*: ${pend.feitas} de ${pend.total} ${diagnostico ? 'diagnosticadas' : 'inseminadas'}');
    if (pend.faltam.isNotEmpty) b.writeln('Faltam: ${ordenar(pend.faltam.map((a) => _t(a['brinco']))).join(', ')}');
  }
  return b.toString().trim();
}
