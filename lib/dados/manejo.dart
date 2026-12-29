// Fila do dia, intervalo entre partos e projeção de abate da propriedade aberta.
import 'andrologico.dart' show proximaEstacao, situacaoTouros;
import 'db.dart';
import 'sanidade_oficial.dart' show avisosSanidadeOficial, situacaoBrucelose;
import 'pnib.dart' show avisosPnib;
import 'mapa.dart' show rodizio, SituacaoPasto;
import 'gestao.dart' show pendenciasCalendario;
import 'cria.dart' show avisosCria;
import 'enfermaria.dart' show dosesDeHoje, esperandoResultado;
import 'ronda.dart' show rondaAtrasada;
import 'tropa.dart' show avisosTropa;
import 'visita_vet.dart' show visitasVet;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

DateTime _data(String iso) => DateTime.parse(iso.substring(0, 10));
int _dias(String de, String ate) {
  final a = _data(de), b = _data(ate);
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

String _soma(String iso, int dias) => Db.dataEtapa(iso, dias);

/// Protocolos de IATF prontos: etapas pelo dia contado do D0. A última é a inseminação.
const protocolosIatf = <String, List<(int, String)>>{
  'D0-D8-D10': [(0, 'Implante + benzoato de estradiol'), (8, 'Retirada do implante + PGF + eCG + cipionato'), (10, 'IATF')],
  'D0-D7-D9': [(0, 'Implante + benzoato de estradiol'), (7, 'Retirada do implante + PGF + eCG + cipionato'), (9, 'IATF')],
  'D0-D9-D11': [(0, 'Implante + benzoato de estradiol'), (9, 'Retirada do implante + PGF + eCG + cipionato'), (11, 'IATF')],
};

// ---------- Fila do dia ----------

enum TipoFila { visita, enfermaria, protocolo, sanidade, diagnostico, parto, bezerro, pesagem, pasto, ronda, tropa, cio }

class ItemFila {
  const ItemFila(this.tipo, this.chave, this.titulo, this.detalhe, {this.atrasado = false, this.animalId});
  final TipoFila tipo;

  /// Identifica o item para riscar.
  final String chave;
  final String titulo, detalhe;
  final bool atrasado;
  final int? animalId;
}

/// O que fazer hoje no curral: etapas de protocolo, aplicações vencendo,
/// diagnósticos de gestação e partos dos próximos 7 dias (com os atrasados).
List<ItemFila> filaDoDia(String hoje) {
  final pid = Db.pid;
  final ativos = {
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == pid && a['status'] == 'Ativo') _int(a['id']): a,
  };
  String brinco(Object? id) => _t(ativos[_int(id)]?['brinco']);
  final itens = <ItemFila>[];

  // Visita do veterinário marcada: avisa dois dias antes, para juntar o gado.
  for (final v in visitasVet(feitas: false)) {
    final data = _dia(v['data']);
    if (data.length != 10) continue;
    final falta = _dias(hoje, data);
    if (falta > 2) continue;
    final quando = falta == 0 ? 'hoje' : falta == 1 ? 'amanhã' : falta == 2 ? 'em 2 dias' : 'a data passou';
    itens.add(ItemFila(TipoFila.visita, 'visita_${v['id']}_$falta', 'Veterinário · $quando',
        [_t(v['veterinario']), if (_t(v['hora']).isNotEmpty) 'às ${v['hora']}', 'Abra para ver o que juntar'].where((x) => x.isNotEmpty).join(' · '),
        atrasado: falta < 0));
  }

  // Enfermaria: a dose de hoje (ou atrasada) e quem tomou tudo e espera a decisão.
  for (final t in dosesDeHoje(hoje)) {
    itens.add(ItemFila(TipoFila.enfermaria, 'dose_${t.id}_${t.aplicadas.length}', 'Dose ${t.aplicadas.length + 1} de ${t.total} · brinco ${_t(t.animal['brinco'])}',
        [_t(t.reg['produto']), _t(t.reg['dose']), _t(t.reg['doenca'])].where((x) => x.isNotEmpty).join(' · '),
        atrasado: t.atrasada(hoje), animalId: _int(t.animal['id'])));
  }
  for (final t in esperandoResultado()) {
    itens.add(ItemFila(TipoFila.enfermaria, 'sarou_${t.id}', 'Sarou? · brinco ${_t(t.animal['brinco'])}', 'Tomou as ${t.total} doses de ${_t(t.reg['produto'])}',
        animalId: _int(t.animal['id'])));
  }

  // Etapas de protocolo de amanhã (aviso na véspera), de hoje ou atrasadas até 2 dias.
  for (final p in Db.registros('protocolos')) {
    if (_int(p['propriedade_id']) != pid || p['inicio'] == null) continue;
    final descartes = {for (final d in (p['descartes'] as List?) ?? const []) _int(d)};
    final vacas = [
      for (final f in (p['femeas'] as List?) ?? const [])
        if (ativos.containsKey(_int(f)) && !descartes.contains(_int(f))) brinco(f),
    ];
    if (vacas.isEmpty) continue;
    for (final e in (p['etapas'] as List?) ?? const []) {
      final etapa = Map<String, Object?>.from(e as Map);
      final data = _soma(_t(p['inicio']), _int(etapa['dia']) ?? 0);
      final atraso = _dias(data, hoje);
      if (atraso < -1 || atraso > 2) continue;
      final hora = _t(etapa['hora']).isEmpty ? '' : ' às ${etapa['hora']}';
      itens.add(ItemFila(
        TipoFila.protocolo,
        'prot_${p['id']}_${etapa['dia']}',
        '${atraso < 0 ? 'Amanhã$hora · ' : (hora.isEmpty ? '' : 'Hoje$hora · ')}D${etapa['dia']} · ${etapa['nome']}',
        '${p['nome']} · ${vacas.length} ${vacas.length == 1 ? 'vaca' : 'vacas'}: ${vacas.join(', ')}',
        atrasado: atraso > 0,
      ));
    }
  }

  // Aplicações vencidas ou de hoje, ainda não refeitas, por produto.
  final ultima = <String, String>{};
  final sanidade = [
    for (final s in Db.registros('sanidade'))
      if (ativos.containsKey(_int(s['animal_id']))) s,
  ];
  for (final s in sanidade) {
    final k = '${s['animal_id']}|${_t(s['produto']).toLowerCase()}';
    if ((ultima[k] ?? '').compareTo(_dia(s['data'])) < 0) ultima[k] = _dia(s['data']);
  }
  final porProduto = <String, (String, String, Set<String>)>{};
  for (final s in sanidade) {
    final prox = _dia(s['proxima']);
    if (prox.isEmpty || prox.compareTo(hoje) > 0) continue;
    final k = '${s['animal_id']}|${_t(s['produto']).toLowerCase()}';
    if (_dia(s['data']).compareTo(ultima[k] ?? '') < 0) continue; // já refeita
    final atual = porProduto[_t(s['produto'])];
    final desde = atual == null || prox.compareTo(atual.$2) < 0 ? prox : atual.$2;
    porProduto[_t(s['produto'])] = (_t(s['tipo']), desde, {...?atual?.$3, brinco(s['animal_id'])});
  }
  for (final e in porProduto.entries) {
    final (tipo, desde, brincos) = e.value;
    itens.add(ItemFila(
      TipoFila.sanidade,
      'san_${e.key}',
      '${e.key} · ${brincos.length} ${brincos.length == 1 ? 'animal' : 'animais'}',
      '$tipo · ${desde == hoje ? 'vence hoje' : 'vencida desde ${desde.substring(8, 10)}/${desde.substring(5, 7)}'} · ${brincos.join(', ')}',
      atrasado: desde.compareTo(hoje) < 0,
    ));
  }

  // Calendário sanitário pronto (brucelose, raiva, vermífugo...).
  // A brucelose das bezerras na idade já vem na vacinação obrigatória, abaixo.
  final naOficial = {for (final (a, _) in situacaoBrucelose(hoje).pendentes) '${a['brinco']}'};
  for (final (item, todos) in pendenciasCalendario(hoje)) {
    final brincos = item.id == 'brucelose' ? [for (final b in todos) if (!naOficial.contains(b)) b] : todos;
    if (brincos.isEmpty) continue;
    itens.add(ItemFila(
      TipoFila.sanidade,
      'cal_${item.id}_${hoje.substring(0, 7)}',
      '${item.nome} · ${brincos.length} ${brincos.length == 1 ? 'animal' : 'animais'}',
      'Calendário: ${item.descricao} · ${brincos.join(', ')}',
    ));
  }

  // Diagnósticos (30 dias após o serviço, ou 50 na palpação), confirmação
  // da prenhez aos 60 dias e partos dos próximos 7 dias.
  for (final r in Db.registros('reproducoes')) {
    final f = _int(r['femea_id']);
    if (!ativos.containsKey(f) || r['parto_data'] != null) continue;
    final dgDias = _int(Db.registro('protocolos', r['protocolo_id'])?['dg_dias']) ?? 30;
    if (r['diagnostico'] == 'Pendente' && _t(r['data']).isNotEmpty) {
      final dias = _dias(_t(r['data']), hoje);
      // Retorno ao cio: 18 a 24 dias depois do serviço, observar se repetiu.
      if (dias >= 18 && dias <= 24 && r['tipo'] != 'Monta natural') {
        itens.add(ItemFila(TipoFila.cio, 'cio_${r['id']}', 'Observar cio · brinco ${brinco(f)}',
            '${r['tipo']} há $dias dias: se repetir o cio, ficou vazia (reinseminar)', animalId: f));
      }
      if (dias >= dgDias) {
        itens.add(ItemFila(TipoFila.diagnostico, 'diag_${r['id']}', 'Diagnóstico · brinco ${brinco(f)}',
            '${r['tipo']} há $dias dias', atrasado: dias > dgDias + 15, animalId: f));
      }
      continue;
    }
    final desdeIa = _t(r['data']).isEmpty ? 0 : _dias(_t(r['data']), hoje);
    if (r['diagnostico'] == 'Prenhe' &&
        r['tipo'] != 'Monta natural' &&
        r['data_confirmacao'] == null &&
        desdeIa >= 60 &&
        desdeIa <= 120) {
      itens.add(ItemFila(TipoFila.diagnostico, 'conf_${r['id']}', 'Confirmar prenhez · brinco ${brinco(f)}',
          '2º diagnóstico: ${r['tipo']} há $desdeIa dias', atrasado: desdeIa > 75, animalId: f));
    }
    if (r['diagnostico'] == 'Prenhe' && _t(r['parto_previsto']).isNotEmpty) {
      final falta = _dias(hoje, _t(r['parto_previsto']));
      if (falta <= 7) {
        itens.add(ItemFila(
          TipoFila.parto,
          'parto_${r['id']}',
          'Parto · brinco ${brinco(f)}',
          falta < 0 ? 'previsto há ${-falta} dias' : (falta == 0 ? 'previsto para hoje' : 'previsto em $falta dias'),
          atrasado: falta < 0,
          animalId: f,
        ));
      }
    }
  }
  // Maternidade: pasto maternidade, checklist do recém-nascido, mochação, castração e desmama.
  for (final (chave, titulo, detalhe, atrasado) in avisosCria(hoje)) {
    itens.add(ItemFila(chave.startsWith('pesar_') ? TipoFila.pesagem : TipoFila.bezerro, chave, titulo, detalhe, atrasado: atrasado));
  }
  // Vacinação obrigatória (brucelose, comprovação e declaração de rebanho).
  for (final (chave, titulo, detalhe, atrasado) in avisosSanidadeOficial(hoje)) {
    itens.add(ItemFila(TipoFila.sanidade, chave, titulo, detalhe, atrasado: atrasado));
  }
  // PNIB: animais obrigados a ter número oficial e a chegada da etapa 3.
  for (final (chave, titulo, detalhe, atrasado) in avisosPnib(hoje)) {
    itens.add(ItemFila(TipoFila.sanidade, chave, titulo, detalhe, atrasado: atrasado));
  }
  // Touros sem exame andrológico válido antes da estação de monta.
  final estacao = proximaEstacao(hoje);
  if (estacao != null) {
    final inicio = _t(estacao['inicio']).length >= 10 ? _t(estacao['inicio']).substring(0, 10) : hoje;
    final sem = situacaoTouros().where((t) => !t.aptoEm(inicio)).toList();
    if (sem.isNotEmpty) {
      itens.add(ItemFila(TipoFila.sanidade, 'androl_${estacao['id']}_$hoje',
          'Exame andrológico · ${sem.length} ${sem.length == 1 ? 'touro' : 'touros'}',
          'Sem exame válido para a estação de monta (${sem.map((t) => _t(t.touro['brinco'])).join(', ')})',
          atrasado: inicio.compareTo(hoje) <= 0));
    }
  }
  // Rodízio: piquetes com o gado além dos dias de ocupação.
  for (final r in rodizio(hoje)) {
    if (r.situacao != SituacaoPasto.trocar) continue;
    itens.add(ItemFila(TipoFila.pasto, 'pasto_${r.piquete['id']}_$hoje', 'Trocar o gado · ${r.piquete['nome']}',
        'Ocupado há ${r.dias} dias (limite ${r.limite})', atrasado: true));
  }
  // Bebedouros e cochos há dias sem ninguém olhar.
  for (final r in rondaAtrasada(hoje)) {
    itens.add(ItemFila(TipoFila.ronda, 'ronda_${r.ponto['id']}_$hoje', 'Olhar · ${r.ponto['nome']}',
        r.dias == null ? 'Sem visita ainda' : 'Há ${r.dias} dias sem visita', atrasado: r.dias != null && r.dias! > r.limite));
  }
  // Cavalos e burros: ferradura, vacina, vermífugo e exame vencendo em 7 dias.
  for (final (c, x) in avisosTropa(hoje)) {
    final d = _dias(hoje, _dia(x['proxima']));
    itens.add(ItemFila(TipoFila.tropa, 'tropa_${x['id']}', '${x['cuidado']} · ${c['nome']}',
        d < 0 ? 'venceu há ${-d} dia${d == -1 ? '' : 's'}' : d == 0 ? 'vence hoje' : 'vence em $d dia${d == 1 ? '' : 's'}', atrasado: d < 0));
  }
  return itens;
}

// ---------- Intervalo entre partos ----------

/// Datas de parto da vaca: partos lançados na reprodução e nascimento das crias.
List<String> partosDaVaca(int vacaId) {
  final datas = <String>{
    for (final r in Db.servicosDaFemea(vacaId))
      if (_int(r['femea_id']) == vacaId && _t(r['parto_data']).isNotEmpty) _dia(r['parto_data']),
    for (final a in Db.filhosDe(vacaId))
      if (_int(a['mae_id']) == vacaId && _t(a['nascimento']).isNotEmpty) _dia(a['nascimento']),
  };
  // Gêmeos ou lançamento duplicado: partos com menos de 60 dias contam como um.
  final ordenadas = datas.toList()..sort();
  final r = <String>[];
  for (final d in ordenadas) {
    if (r.isEmpty || _dias(r.last, d) >= 60) r.add(d);
  }
  return r;
}

/// Intervalo médio entre partos (dias) da vaca, ou null com menos de 2 partos.
double? intervaloEntrePartos(int vacaId) {
  final p = partosDaVaca(vacaId);
  if (p.length < 2) return null;
  return _dias(p.first, p.last) / (p.length - 1);
}

/// Média do intervalo entre partos das vacas ativas da propriedade e quantas entram na conta.
(double?, int) intervaloEntrePartosRebanho() {
  final valores = <double>[];
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo' || a['sexo'] != 'F') continue;
    final v = intervaloEntrePartos(_int(a['id'])!);
    if (v != null) valores.add(v);
  }
  return (valores.isEmpty ? null : valores.reduce((a, b) => a + b) / valores.length, valores.length);
}

// ---------- Projeção de abate ----------

class ProjecaoAnimal {
  ProjecaoAnimal(this.animal, this.peso, this.gmd, this.dias, this.pesadoEm);
  final Reg animal;

  /// Último peso (kg) e GMD (kg/dia) da primeira à última pesagem.
  final double peso;
  final double? gmd;

  /// Dias até o peso alvo (0 = pronto, pela balança ou pelo GMD; null = sem GMD para calcular).
  final int? dias;

  /// Dia da última pesagem.
  final String pesadoEm;

  /// Peso esperado em [data], pelo GMD desde a última pesagem. Null sem GMD.
  double? pesoEm(String data) {
    final d = _dias(pesadoEm, data);
    return gmd == null ? null : peso + gmd! * (d < 0 ? 0 : d);
  }

  /// Não chega a [alvo] kg até a [data] da venda no ritmo de hoje.
  bool atrasadoPara(double alvo, String data) => peso < alvo && (pesoEm(data) ?? peso) < alvo;

  /// Quanto precisa ganhar por dia, de [hoje] até a [data], para chegar a [alvo].
  double? gmdPreciso(double alvo, String data, String hoje) {
    final dias = _dias(hoje, data);
    return dias <= 0 ? null : (alvo - (pesoEm(hoje) ?? peso)) / dias;
  }
}

class ProjecaoLote {
  ProjecaoLote(this.nome, this.animais);
  final String nome;

  /// O lote no cadastro (null = animais sem lote).
  Reg? get lote => Db.registro('lotes', animais.first.animal['lote_id']);

  /// Data marcada para vender o lote.
  String? get vendaEm {
    final d = _dia(lote?['venda_em']);
    return d.length == 10 ? d : null;
  }

  /// Quem não chega ao peso [alvo] até a data da venda, do mais longe para o mais perto.
  List<ProjecaoAnimal> atrasados(double alvo) {
    final d = vendaEm;
    if (d == null) return const [];
    double falta(ProjecaoAnimal a) => alvo - (a.pesoEm(d) ?? a.peso);
    return [for (final a in animais) if (a.atrasadoPara(alvo, d)) a]..sort((a, b) => falta(b).compareTo(falta(a)));
  }

  final List<ProjecaoAnimal> animais;

  double get pesoMedio => animais.map((a) => a.peso).reduce((a, b) => a + b) / animais.length;
  double? get gmdMedio {
    final g = [for (final a in animais) if (a.gmd != null) a.gmd!];
    return g.isEmpty ? null : g.reduce((a, b) => a + b) / g.length;
  }

  int get prontos => animais.where((a) => a.dias == 0).length;

  /// Dias até a metade do lote chegar ao peso (mediana), ou null sem GMD.
  int? get diasMediana {
    final d = [for (final a in animais) if (a.dias != null) a.dias!]..sort();
    return d.isEmpty ? null : d[(d.length - 1) ~/ 2];
  }
}

/// Valor em reais de um animal vivo: peso × rendimento ÷ 15 kg por arroba × preço.
double valorArroba(double peso, double rendimento, double precoArroba) => peso * rendimento / 15 * precoArroba;

/// Com [hoje], os dias contam de hoje: desconta o que já passou da última pesagem.
ProjecaoAnimal? projetarAnimal(Reg animal, List<Reg> pesagens, double alvo, {String? hoje}) {
  final ps = [for (final p in pesagens) if (p['peso'] is num && _t(p['data']).isNotEmpty) p]
    ..sort((a, b) {
      final c = _dia(a['data']).compareTo(_dia(b['data']));
      return c != 0 ? c : (_int(a['id']) ?? 0).compareTo(_int(b['id']) ?? 0);
    });
  if (ps.isEmpty) return null;
  final peso = (ps.last['peso'] as num).toDouble();
  double? gmd;
  if (ps.length >= 2) {
    final dias = _dias(_t(ps.first['data']), _t(ps.last['data']));
    if (dias > 0) gmd = (peso - (ps.first['peso'] as num)) / dias;
  }
  final int? dias;
  if (peso >= alvo) {
    dias = 0;
  } else if (gmd != null && gmd > 0) {
    final faltam = ((alvo - peso) / gmd).ceil(), passou = hoje == null ? 0 : _dias(_t(ps.last['data']), hoje);
    dias = faltam - passou < 0 ? 0 : (passou > 0 ? faltam - passou : faltam);
  } else {
    dias = null;
  }
  return ProjecaoAnimal(animal, peso, gmd, dias, _dia(ps.last['data']));
}

/// Animais ativos com pesagem, agrupados por lote.
List<ProjecaoLote> projecaoAbate(double alvo, {String? hoje}) {
  final pid = Db.pid;
  final pesagens = <int?, List<Reg>>{};
  for (final p in Db.registros('pesagens')) {
    pesagens.putIfAbsent(_int(p['animal_id']), () => []).add(p);
  }
  final porLote = <String, List<ProjecaoAnimal>>{};
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != pid || a['status'] != 'Ativo') continue;
    final pr = projetarAnimal(a, pesagens[_int(a['id'])] ?? const [], alvo, hoje: hoje);
    if (pr == null) continue;
    final lote = _t(Db.registro('lotes', a['lote_id'])?['nome']);
    porLote.putIfAbsent(lote.isEmpty ? 'Sem lote' : lote, () => []).add(pr);
  }
  return [
    for (final e in porLote.entries)
      ProjecaoLote(e.key, e.value..sort((a, b) => (a.dias ?? 1 << 30).compareTo(b.dias ?? 1 << 30))),
  ]..sort((a, b) => a.nome.compareTo(b.nome));
}
