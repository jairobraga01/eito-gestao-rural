// Importação da planilha da estação de monta (IATF), com todas as fases:
// D0 (implante), retirada, inseminação, 1º e 2º diagnóstico e descarte.
// A mesma planilha pode ser importada de novo ao longo da estação: o que já
// está no Eito não se repete, e o que foi preenchido depois (IA, DG) entra.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../util/formato.dart';
import 'analises_ia.dart' show salvarRepasse;
import 'db.dart';
import 'sem_brinco.dart' show proximoProvisorio, semBrincoNoProtocolo;
import 'iatf.dart' show dataIaProtocolo, descartarDoProtocolo, resultadoProtocolo, escoresCio, servicoNoProtocolo, opcoesCiclicidade, saidasBrete, tratamentosIa;
import 'importar_animais.dart' show brincoPadrao, lerCsv;
import 'importar_historico.dart' show dataHistorico;
import 'indicadores.dart' show lancarEcc;
import 'manejo.dart' show protocolosIatf;
import 'modo_ia.dart' show desfazerMudancas, fotoIa, mudancasDesde;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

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

/// Brinco para comparar (veja Db.codigoBrinco): "01" = "1", "A-07" = "A7".
String codigoBrinco(String s) => Db.codigoBrinco(s);

/// Origem gravada nas fêmeas cadastradas pela importação.
const origemImportacaoIatf = 'Importado da planilha de IATF';

/// Colunas aceitas (nomes sem acento e em minúsculas).
const colunasIatf = <String, List<String>>{
  'brinco': ['rg', 'brinco', 'animal', 'numero', 'vaca', 'femea', 'matriz', 'identificacao', 'rfid', 'sisbov'],
  'categoria': ['categoria', 'cat'],
  'raca': ['raca', 'grupo genetico'],
  'pasto': ['lote', 'pasto', 'piquete', 'lote/pasto', 'retiro'],
  'ecc': ['ecc', 'escore', 'escore corporal', 'escore de condicao corporal'],
  'protocolo': ['protocolo', 'protocolo iatf'],
  'data_d0': ['data d0', 'd0', 'data dg+d0', 'data do d0', 'data implante', 'data do implante', 'data'],
  'servico_d0': ['servico d0', 'servico', 'implante d0', 'implantada', 'situacao d0'],
  'dg_d0': ['dg no d0', 'dg', 'dg d0', 'dg anterior', 'situacao', 'prenhez'],
  'implante': ['implante', 'retirada', 'implante na retirada', 'retirada do implante'],
  'data_ia': ['data iatf', 'data ia', 'data da ia', 'data inseminacao', 'data da inseminacao', 'data servico'],
  'tipo': ['tipo', 'tipo de servico', 'metodo'],
  'touro': ['touro', 'semen', 'touro/semen', 'reprodutor'],
  'partida': ['partida', 'lote do semen', 'partida do semen'],
  'inseminador': ['inseminador', 'tecnico'],
  'escore_cio': ['escore de cio', 'escore do cio', 'escore cio', 'intensidade do cio'],
  'cio': ['cio', 'manifestou cio', 'manifestacao de cio', 'cio manifestado', 'apresentou cio'],
  'data_dg1': ['data dg1', 'data 1o dg', 'data do dg1', 'data dg 1', 'data diagnostico', 'data do dg'],
  'dg1': ['dg1', '1o dg', 'dg 1', 'diagnostico', 'resultado'],
  'sexo_feto': ['sexo feto', 'sexo do feto', 'sexagem'],
  'data_dg2': ['data dg2', 'data 2o dg', 'data do dg2', 'data dg 2', 'data confirmacao'],
  'dg2': ['dg2', '2o dg', 'dg 2', 'confirmacao'],
  'descarte': ['descarte', 'refugo'],
  'obs': ['obs', 'observacao', 'observacoes'],
  // Mais detalhes da IA (ficha do Modo Inseminação).
  'bezerro': ['bezerro ao pe', 'bezerro', 'cria ao pe', 'com bezerro'],
  'ciclicidade': ['ciclicidade', 'ciclica'],
  'saida_brete': ['saida do brete', 'saida brete', 'brete'],
  'tratamentos': ['tratamentos', 'tratamento', 'tratamentos na ia'],
  'peso': ['peso (kg)', 'peso', 'peso kg', 'peso na ia'],
  'temperatura': ['temperatura', 'temp', 'temperatura (c)', 'temperatura (oc)'],
  'foliculo_d': ['foliculo d (mm)', 'foliculo d', 'foliculo direito', 'fol d'],
  'foliculo_e': ['foliculo e (mm)', 'foliculo e', 'foliculo esquerdo', 'fol e'],
  'hora': ['hora da ia', 'hora', 'horario', 'hora ia'],
  'repasse_touro': ['touro de repasse', 'touro repasse', 'repasse', 'repasse touro'],
  'repasse_data': ['entrada do touro', 'data repasse', 'data do repasse', 'inicio do repasse', 'entrada repasse'],
  'tecnico': ['tecnico/veterinario', 'tecnico / veterinario', 'veterinario', 'tecnico responsavel', 'medico veterinario'],
};

/// Resultado de diagnóstico: 'Prenhe', 'Vazia' ou null (em branco/ilegível).
String? diagnosticoIatf(String s) {
  final k = _chave(s);
  if (k.isEmpty) return null;
  if (RegExp(r'^(p\+|p\b|prenh|positiv|pos\b|\+|gestante|cheia|sim)').hasMatch(k)) return 'Prenhe';
  if (RegExp(r'^(v-|v\b|vazi|negativ|neg\b|-|nao|falhad)').hasMatch(k)) return 'Vazia';
  return null;
}

/// Meses de gestação anotados no DG ("prenha 6/7" = 6,5; "prenha 4" = 4).
double? mesesGestacao(String s) {
  final m = RegExp(r'(\d+(?:[.,]\d+)?)\s*(?:[/a-]\s*(\d+(?:[.,]\d+)?))?').firstMatch(_chave(s));
  if (m == null) return null;
  final a = double.parse(m[1]!.replaceAll(',', '.'));
  final b = m[2] == null ? null : double.parse(m[2]!.replaceAll(',', '.'));
  final meses = b == null ? a : (a + b) / 2;
  return meses > 0 && meses <= 10 ? meses : null;
}

bool _implantada(String s) {
  final k = _chave(s);
  if (k.isEmpty) return false;
  return !RegExp(r'^(nao|n\b|sem|-)').hasMatch(k);
}

String _tipoServico(String s) {
  final k = _chave(s);
  if (k.isEmpty || k.contains('iatf')) return 'IATF';
  if (k.contains('monta') || k.contains('touro') || k == 'mn') return 'Monta natural';
  if (k == 'te' || k.contains('embri')) return 'TE';
  return 'IA';
}

String? _implante(String s) {
  final k = _chave(s);
  if (k.isEmpty) return null;
  if (k.contains('perd') || k.contains('caiu')) return 'Perda antecipada';
  if (k.contains('nao')) return 'Não retirado';
  if (k.contains('desc')) return 'Desconhecido';
  return 'Retirado normal';
}

/// Escore de cio (1 a 3, aceita meio ponto: 1,5 e 2,5).
String? _escoreCio(String s) {
  final k = _chave(s);
  final n = lerNumero(RegExp(r'^\d+(?:[.,]\d+)?').firstMatch(k)?[0] ?? '');
  if (n == null || n < 1 || n > 3) return null;
  final meio = (n * 2).round() / 2;
  return escoresCio.firstWhere((e) => e.startsWith('${formatarMeses(meio)} '));
}

/// Manifestou cio: 'Sim', 'Não' ou null.
String? _cio(String s) {
  final k = _chave(s);
  if (k.isEmpty) return null;
  if (RegExp(r'^(s|x|1$)').hasMatch(k)) return 'Sim';
  if (RegExp(r'^(n|0$|-)').hasMatch(k)) return 'Não';
  return null;
}

/// Mais detalhes da IA lidos da planilha, nas mesmas chaves e opções da
/// ficha do Modo Inseminação (aparecem no Painel da Inseminação da ficha).
Map<String, Object?> detalhesIa(Map<String, String> d) {
  double? n(String chave, double min, double max) {
    final v = lerNumero(d[chave] ?? '');
    return v != null && v >= min && v <= max ? v : null;
  }

  String? opcao(String chave, List<String> opcoes) {
    final k = _chave(d[chave] ?? '');
    if (k.isEmpty) return null;
    return opcoes.where((o) => _chave(o) == k).firstOrNull ??
        opcoes.where((o) => _chave(o).startsWith(k.substring(0, k.length < 4 ? k.length : 4))).firstOrNull;
  }

  final bez = _chave(d['bezerro'] ?? '');
  final trat = [
    for (final p in (d['tratamentos'] ?? '').split(RegExp(r'[,;+/]')))
      if (_chave(p) case final k when k.isNotEmpty)
        tratamentosIa.where((t) => _chave(t).contains(k) || k.contains(_chave(t).split(' ').last)).firstOrNull ?? p.trim(),
  ];
  String? hora;
  final h = (d['hora'] ?? '').trim();
  if (RegExp(r'^(\d{1,2})\s*[:h]\s*(\d{2})').firstMatch(h) case final m?) {
    hora = '${m[1]!.padLeft(2, '0')}:${m[2]}';
  } else if (double.tryParse(h.replaceAll(',', '.')) case final f? when f > 0 && f < 1) {
    final min = (f * 24 * 60).round();
    hora = '${(min ~/ 60).toString().padLeft(2, '0')}:${(min % 60).toString().padLeft(2, '0')}';
  }
  return {
    if (bez.startsWith('s') || bez == 'x' || bez == '1') 'bezerro': true,
    if (bez.startsWith('n') || bez == '0') 'bezerro': false,
    if (opcao('ciclicidade', opcoesCiclicidade) case final c?) 'ciclicidade': c,
    if (opcao('saida_brete', saidasBrete) case final c?) 'saida_brete': c,
    if (trat.isNotEmpty) 'tratamentos': trat,
    if (n('peso', 100, 1500) case final v?) 'peso': v,
    if (n('temperatura', 30, 45) case final v?) 'temperatura': v,
    if (n('foliculo_d', 1, 50) case final v?) 'foliculo_d': v,
    if (n('foliculo_e', 1, 50) case final v?) 'foliculo_e': v,
    if (hora != null) 'hora': hora,
    if ((d['tecnico'] ?? '').trim().isNotEmpty) 'tecnico': d['tecnico']!.trim(),
  };
}

String? _sexoFeto(String s) {
  final k = _chave(s);
  if (k.startsWith('f')) return 'Fêmea';
  if (k.startsWith('m')) return 'Macho';
  return null;
}

String? _categoria(String s) {
  final k = _chave(s);
  if (k.isEmpty) return null;
  if (k.startsWith('novilh')) return 'Novilha';
  if (k.startsWith('bezerr')) return 'Bezerra';
  if (k.startsWith('primip') || k.contains('primeira cria')) return 'Primípara';
  return 'Vaca'; // vaca, multípara
}

String _somaDias(String iso, int dias) {
  final d = DateTime.parse(iso);
  final e = DateTime(d.year, d.month, d.day + dias);
  return '${e.year.toString().padLeft(4, '0')}-${e.month.toString().padLeft(2, '0')}-${e.day.toString().padLeft(2, '0')}';
}

/// Uma linha da planilha já conferida.
class LinhaIatf {
  LinhaIatf(this.numero, this.brinco);
  final int numero;
  final String brinco;
  final erros = <String>[];
  final avisos = <String>[];

  /// O que esta linha vai lançar (para a tela de conferência).
  final acoes = <String>[];
  int? animalId;

  /// Animal novo a cadastrar (brinco não encontrado).
  Reg? novoAnimal;
  String? d0;

  /// Modelo de protocolo escrito na planilha (se for um dos conhecidos).
  String? protocolo;
  bool entraNoProtocolo = false;

  /// Prenhe já no D0 (serviço anterior): {data, parto_previsto, obs}.
  Reg? prenheAntes;

  /// Prenhe do D0 já no Eito sem os meses: (id do serviço, data e parto pelos meses da planilha).
  (int, Reg)? mesesPrenhe;

  /// Não implantada no D0 (prenhe ou vazia): fica ligada ao lote para os relatórios.
  bool naoImplantada = false;

  /// Touro de repasse do lote (D0) e o dia em que entrou com as vacas.
  (String, String?)? repasse;
  bool descarte = false;
  String? motivoDescarte;

  /// Inseminação nova ou atualização do diagnóstico de uma que já existe.
  Reg? inseminacao;
  int? inseminacaoExistente;
  Reg? diagnostico;

  /// Dados da planilha que faltam no cadastro da vaca que já existia (raça, categoria, lote).
  Reg? completarAnimal;

  /// Campos em branco da inseminação já lançada que a planilha preenche (touro, ECC...).
  Reg? completarServico;

  /// ECC medido no D0 (sem data de IATF ainda): (data, ecc).
  (String, double)? eccD0;
  bool get ok => erros.isEmpty && acoes.isNotEmpty;
}

class ConferenciaIatf {
  ConferenciaIatf(this.linhas, this.ignoradas, this.semNumero, this.erroGeral, {this.protocolo = '', this.dgDias = 30});
  final List<LinhaIatf> linhas;
  final List<String> ignoradas;

  /// Linhas sem número ("sn"), que ficam de fora.
  final List<String> semNumero;
  final String? erroGeral;
  final String protocolo;
  final int dgDias;
  Iterable<LinhaIatf> get boas => linhas.where((l) => l.ok);
  Iterable<LinhaIatf> get jaNoEito => linhas.where((l) => l.erros.isEmpty && l.acoes.isEmpty);
  int get novos => {for (final l in boas) if (l.novoAnimal case final a?) codigoBrinco(_t(a['brinco']))}.length;
  int get noProtocolo => boas.where((l) => l.entraNoProtocolo).length;
  int get naoImplantadas => boas.where((l) => l.naoImplantada).length;
  int get prenhesAntes => boas.where((l) => l.prenheAntes != null).length;
  int get inseminacoes => boas.where((l) => l.inseminacao != null).length;
  int get diagnosticos => boas.where((l) => l.diagnostico != null).length;
  int get descartes => boas.where((l) => l.descarte).length;
}

/// Acha a linha do cabeçalho (até a 30ª) pela coluna do brinco/RG.
int _linhaCabecalho(List<List<String>> tab) {
  final nomes = colunasIatf['brinco']!;
  for (var i = 0; i < tab.length && i < 30; i++) {
    if (tab[i].any((c) => nomes.contains(_chave(c)))) return i;
  }
  return 0;
}

/// Confere a planilha. [protocolo]: modelo usado quando a planilha não diz
/// (chave de [protocolosIatf]). [dgDias]: dias da IA ao 1º diagnóstico.
/// [semNumeroNoLote]: linhas sem número (SN) entram no lote com número
/// provisório (SN-01...). Na reimportação, a 1ª linha SN de um D0 volta para a
/// SN de menor número desse lote, e assim por diante.
ConferenciaIatf conferirIatf(String texto, {String protocolo = 'D0-D8-D10', int dgDias = 30, bool semNumeroNoLote = true, String? hoje}) {
  final dia = hoje ?? DateTime.now().toIso8601String().substring(0, 10);
  final todas = lerCsv(texto);
  if (todas.isEmpty) return ConferenciaIatf([], [], [], 'A planilha está vazia.');
  final h = _linhaCabecalho(todas);
  final tab = todas.sublist(h);
  final mapa = <int, String>{};
  final ignoradas = <String>[];
  for (var i = 0; i < tab.first.length; i++) {
    final k = _chave(tab.first[i]);
    String? achou;
    // Nome exato primeiro; "data" sozinho só vira D0 se não houver "data d0".
    for (final e in colunasIatf.entries) {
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
  if (!mapa.containsValue('brinco')) {
    return ConferenciaIatf([], ignoradas, [], 'Não achei a coluna do brinco (RG ou BRINCO) no cabeçalho.');
  }
  if (!mapa.containsValue('data_d0') && !mapa.containsValue('data_ia')) {
    return ConferenciaIatf([], ignoradas, [], 'Falta a coluna DATA D0 ou DATA IATF.');
  }
  final etapasModelo = protocolosIatf[protocolo] ?? protocolosIatf.values.first;
  final diaIa = etapasModelo.last.$1;

  final porCodigo = <String, Reg>{};
  final repetidos = <String, Set<Reg>>{};
  // Primeiro os códigos atuais; o brinco antigo de uma vaca não ganha do
  // brinco atual de outra.
  for (final antigos in [false, true]) {
    for (final a in Db.registros('animais')) {
      if (_int(a['propriedade_id']) != Db.pid) continue;
      final codigos = antigos
          ? [for (final b in (a['brincos_antigos'] as List?) ?? const []) b is Map ? b['brinco'] : b]
          : [a['sisbov'], a['rfid'], a['brinco']];
      for (final c in codigos) {
        final k = codigoBrinco(_t(c));
        if (k.isEmpty) continue;
        final atual = porCodigo[k];
        if (antigos && atual != null && atual['status'] == 'Ativo') continue;
        // Brinco repetido: fica a fêmea ativa (um macho ou bezerro com o mesmo
        // número não toma o lugar da vaca).
        int nota(Reg x) => (x['status'] == 'Ativo' ? 2 : 0) + (x['sexo'] == 'F' ? 1 : 0);
        if (atual != null && atual['id'] != a['id'] && a['status'] == 'Ativo' && atual['status'] == 'Ativo') {
          repetidos.putIfAbsent(k, () => {atual}).add(a);
        }
        if (atual == null || nota(a) > nota(atual)) porCodigo[k] = a;
      }
    }
  }
  // Vaca cadastrada só pelo nome (sem brinco): o RG da planilha pode ser o nome.
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo' || _t(a['brinco']).trim().isNotEmpty) continue;
    final k = codigoBrinco(_t(a['nome']));
    if (k.isNotEmpty) porCodigo.putIfAbsent(k, () => a);
  }
  final protocolos = [for (final p in Db.registros('protocolos')) if (_int(p['propriedade_id']) == Db.pid) p];
  bool jaNoProtocolo(int animal, String d0) => protocolos.any((p) =>
      _dia(p['inicio']) == d0 && ((p['femeas'] as List?) ?? const []).map(_int).contains(animal));
  bool jaNaoImplantada(int animal, String d0) =>
      protocolos.any((p) =>
          _dia(p['inicio']) == d0 && ((p['nao_implantadas'] as List?) ?? const []).map(_int).contains(animal)) ||
      Db.registros('reproducoes').any((r) =>
          _int(r['femea_id']) == animal && r['data_estimada'] == true && r['diagnostico'] == 'Prenhe' &&
          _dia(r['data_diagnostico']) == d0);
  // Descartada do lote antes da IA (no Eito conta como Não implantada).
  bool jaDescartada(int animal, String d0) => protocolos.any((p) =>
      _dia(p['inicio']) == d0 &&
      ((p['descartes'] as List?) ?? const []).map(_int).contains(animal) &&
      servicoNoProtocolo(p, animal) == null);

  final lotes = <String, int>{
    for (final x in Db.registros('lotes'))
      if (_int(x['propriedade_id']) == Db.pid) _chave(_t(x['nome'])): _int(x['id'])!,
  };
  final linhas = <LinhaIatf>[];
  final semNumero = <String>[];
  final vistos = <String>{};
  // Vacas sem número: fila das SN que já estão em cada lote (por D0) e as novas.
  final snDoLote = <String, List<String>>{};
  final snNovas = <String>{};
  for (var r = 1; r < tab.length; r++) {
    final cel = tab[r];
    final d = {for (final e in mapa.entries) e.value: e.key < cel.length ? cel[e.key].trim() : ''};
    if (d.values.every((v) => v.isEmpty)) continue;
    final numero = h + r + 1;
    var brinco = d['brinco'] ?? '';
    var kb = _chave(brinco);
    final resumo = [d['categoria'], d['raca'], d['pasto'], d['obs']].where((x) => (x ?? '').isNotEmpty).join(', ');
    var provisorio = false;
    if (kb.isEmpty || RegExp(r'^(sn|s/n|s n|sem numero|\?|-)$').hasMatch(kb)) {
      final ia = dataHistorico(d['data_ia'] ?? '');
      final d0sn = dataHistorico(d['data_d0'] ?? '') ?? (ia == null ? null : _somaDias(ia, -diaIa));
      if (!semNumeroNoLote || d0sn == null) {
        semNumero.add('Linha $numero${resumo.isEmpty ? '' : ' · $resumo'}');
        continue;
      }
      final fila = snDoLote.putIfAbsent(d0sn, () => [
            for (final p in protocolos.where((p) => _dia(p['inicio']) == d0sn))
              for (final a in semBrincoNoProtocolo(p)) _t(a['brinco']),
          ]);
      brinco = fila.isNotEmpty ? fila.removeAt(0) : proximoProvisorio(snNovas);
      snNovas.add(brinco);
      d['brinco'] = brinco;
      kb = _chave(brinco);
      provisorio = true;
    }
    final l = LinhaIatf(numero, brinco);
    linhas.add(l);
    if (provisorio) l.avisos.add('sem número na planilha: entra como $brinco (dê o brinco depois no lote)');
    if (!vistos.add('${provisorio ? kb : codigoBrinco(brinco)}|${dataHistorico(d['data_d0'] ?? '')}|${dataHistorico(d['data_ia'] ?? '')}')) {
      l.erros.add('linha repetida na planilha');
      continue;
    }

    // Datas.
    String? data(String campo) {
      final v = d[campo] ?? '';
      if (v.isEmpty) return null;
      final x = dataHistorico(v);
      if (x == null) l.erros.add('${campo.replaceAll('_', ' ').toUpperCase()} "$v" inválida');
      return x;
    }

    var d0 = data('data_d0');
    final iaPlanilha = data('data_ia');
    final dataDg1 = data('data_dg1');
    final dataDg2 = data('data_dg2');
    final dataRepasse = data('repasse_data');
    bool futura(String? x) => x != null && x.compareTo(dia) > 0;
    // Lote marcado para os próximos dias pode entrar; ano errado, não.
    if (d0 != null && d0.compareTo(_somaDias(dia, 60)) > 0) l.erros.add('DATA D0 ${_br(d0)} longe demais no futuro');
    if (futura(iaPlanilha) && iaPlanilha!.compareTo(_somaDias(dia, 75)) > 0) l.erros.add('DATA IATF ${_br(iaPlanilha)} longe demais no futuro');
    if ((futura(dataDg1) && diagnosticoIatf(d['dg1'] ?? '') != null) || (futura(dataDg2) && diagnosticoIatf(d['dg2'] ?? '') != null)) {
      l.erros.add('data do diagnóstico no futuro');
    }
    if (l.erros.isNotEmpty) continue;
    d0 ??= iaPlanilha == null ? null : _somaDias(iaPlanilha, -diaIa);
    l.d0 = d0;
    if (futura(iaPlanilha)) {
      l.avisos.add('IATF marcada para ${_br(iaPlanilha)}: ainda não é lançada como feita');
    }
    final dataIa = futura(iaPlanilha) ? null : iaPlanilha;
    if ((d['repasse_touro'] ?? '').trim().isNotEmpty && d0 != null) {
      l.repasse = (d['repasse_touro']!.trim(), dataRepasse);
    }

    // Animal.
    var a = porCodigo[codigoBrinco(brinco)];
    if (repetidos[codigoBrinco(brinco)] case final r? when a != null) {
      final outros = [for (final x in r) if (x['id'] != a['id']) x];
      if (outros.isNotEmpty) {
        l.avisos.add('brinco repetido no Eito: também é de ${outros.map((x) => x['sexo'] == 'F' ? 'outra fêmea' : 'um macho').join(', ')}; '
            'confira os cadastros');
      }
    }
    if (a != null && a['sexo'] != 'F') {
      l.erros.add('o animal $brinco não é fêmea');
      continue;
    }
    if (a != null && a['status'] != 'Ativo') {
      l.erros.add('o animal $brinco já saiu do rebanho (${a['status']})');
      continue;
    }
    if (a == null) {
      l.novoAnimal = {
        'brinco': brincoPadrao(brinco),
        'sexo': 'F',
        'categoria': _categoria(d['categoria'] ?? '') ?? 'Vaca',
        if ((d['raca'] ?? '').isNotEmpty) 'raca': d['raca'],
        'origem': origemImportacaoIatf,
        if (lotes[_chave(d['pasto'] ?? '')] case final lote?) 'lote_id': lote,
        if ((d['pasto'] ?? '').isNotEmpty) 'obs': 'Pasto/lote na planilha: ${d['pasto']}',
      };
      l.acoes.add('cadastra a fêmea ${_categoria(d['categoria'] ?? '') ?? 'Vaca'}');
    }
    final id = _int(a?['id']);
    l.animalId = id;

    // Vaca que já existia: completa o cadastro com o que estiver em branco.
    if (a != null) {
      final lote = lotes[_chave(d['pasto'] ?? '')];
      final cat = _categoria(d['categoria'] ?? '');
      final notaPasto = 'Pasto/lote na planilha: ${d['pasto']}';
      final novo = <String, Object?>{
        if (_t(a['raca']).trim().isEmpty && (d['raca'] ?? '').isNotEmpty) 'raca': d['raca'],
        if (_t(a['categoria']).trim().isEmpty && cat != null) 'categoria': cat,
        if (a['lote_id'] == null && lote != null) 'lote_id': lote,
        if (a['lote_id'] == null && lote == null && (d['pasto'] ?? '').isNotEmpty && !_t(a['obs']).contains(notaPasto))
          'obs': [if (_t(a['obs']).trim().isNotEmpty) _t(a['obs']).trim(), notaPasto].join(' · '),
      };
      if (novo.isNotEmpty) {
        l.completarAnimal = novo;
        l.acoes.add('completa o cadastro (${[
          if (novo['raca'] != null) 'raça ${novo['raca']}',
          if (novo['categoria'] != null) 'categoria ${novo['categoria']}',
          if (novo['lote_id'] != null) 'lote ${d['pasto']}',
          if (novo['obs'] != null) 'pasto na observação',
        ].join(', ')})');
      }
      if (cat != null && _t(a['categoria']).trim().isNotEmpty && _chave(_t(a['categoria'])) != _chave(cat)) {
        l.avisos.add('categoria no Eito é ${a['categoria']}, na planilha ${d['categoria']}');
      }
    }

    final dgD0 = d['dg_d0'] ?? '';
    final diagD0 = diagnosticoIatf(dgD0);
    // Sem a coluna SERVIÇO D0 (ou com ela em branco), entra no lote quem tem D0 e não está prenhe.
    final servicoD0 = d['servico_d0'] ?? '';
    final implantada = servicoD0.isNotEmpty ? _implantada(servicoD0) : (d0 != null && diagD0 != 'Prenhe');
    final modelo = protocolosIatf.keys.where((k) => _chave(k) == _chave(d['protocolo'] ?? '')).firstOrNull;
    if (modelo != null) l.protocolo = modelo;
    final obs = (d['obs'] ?? '').trim();
    final descarte = _chave(d['descarte'] ?? '').startsWith(RegExp(r's|x|1')) || _chave(obs).contains('descarte');

    // Já prenhe no D0 (de serviço anterior).
    if (!implantada && diagD0 == 'Prenhe') {
      final aberto = id == null
          ? null
          : Db.registros('reproducoes').where((x) =>
              _int(x['femea_id']) == id && x['parto_data'] == null && x['diagnostico'] == 'Prenhe').firstOrNull;
      final meses = mesesGestacao(dgD0);
      if (aberto != null && aberto['data_estimada'] == true && _dia(aberto['parto_previsto']).isEmpty &&
          meses != null && d0 != null) {
        // Lançada antes sem os meses: a planilha agora traz os meses.
        final servico = _somaDias(d0, -(meses * 30.4).round());
        l.mesesPrenhe = (_int(aberto['id'])!, {'data': servico, 'parto_previsto': Db.partoPrevisto(servico)});
        l.acoes.add('prenhe de ${formatarMeses(meses)} meses, parto ~${_br(Db.partoPrevisto(servico))}');
      } else if (aberto != null) {
        l.avisos.add('já está prenhe no Eito (parto ${_dia(aberto['parto_previsto']).isEmpty ? 'sem data' : _br(_dia(aberto['parto_previsto']))})');
      } else if (d0 == null) {
        l.erros.add('prenhe sem data (preencha a DATA D0)');
        continue;
      } else {
        final servico = meses == null ? null : _somaDias(d0, -(meses * 30.4).round());
        l.prenheAntes = {
          'tipo': 'Monta natural',
          'data': servico ?? d0,
          'data_estimada': true,
          'diagnostico': 'Prenhe',
          'data_diagnostico': d0,
          'parto_previsto': servico == null ? null : Db.partoPrevisto(servico),
          'obs': [
            meses == null
                ? 'Prenhe no D0 de ${_br(d0)}, sem idade da gestação (data do serviço desconhecida)'
                : 'Prenhe de ${formatarMeses(meses)} meses no D0 de ${_br(d0)} (serviço estimado)',
            if (obs.isNotEmpty) obs,
          ].join(' · '),
        };
        l.acoes.add(meses == null ? 'prenhe (sem os meses: parto em branco)' : 'prenhe de ${formatarMeses(meses)} meses, parto ~${_br(Db.partoPrevisto(servico))}');
      }
    } else if (!implantada && diagD0 == 'Vazia' && !descarte) {
      l.avisos.add('vazia sem implante');
    }

    // Não implantada (prenhe ou vazia no D0): aparece nos relatórios do lote, fora das taxas.
    // Também a NÃO IMPLANTADA sem o DG anotado (fica como vazia no D0).
    if (!implantada && d0 != null && (diagD0 != null || servicoD0.isNotEmpty) &&
        (id == null || (!jaNaoImplantada(id, d0) && !jaNoProtocolo(id, d0)))) {
      l.naoImplantada = true;
    }

    // A planilha diz IMPLANTADA, mas no Eito ela está Não implantada (ou
    // descartada antes da IA) neste D0: não muda sozinha nem ganha a IA da
    // planilha (planilhas antigas exportavam a descartada como IMPLANTADA).
    final conflito = implantada && d0 != null && id != null &&
        ((jaNaoImplantada(id, d0) && !jaNoProtocolo(id, d0)) || jaDescartada(id, d0));
    if (conflito) {
      l.avisos.add('no Eito está Não implantada neste D0: a IA da planilha não entra. '
          'Se ela foi mesmo implantada, toque no brinco na tela do lote e passe para Implantada');
    }

    // D0: entra no lote de IATF.
    if (implantada && d0 != null && !conflito) {
      if (id != null && jaNoProtocolo(id, d0)) {
        // já está no lote
      } else {
        l.entraNoProtocolo = true;
        l.acoes.add('entra na IATF D0 ${_br(d0)}');
      }
    }

    // Inseminação e diagnósticos.
    final dg1 = diagnosticoIatf(d['dg1'] ?? '');
    final dg2 = diagnosticoIatf(d['dg2'] ?? '');
    if (dataIa != null && !conflito) {
      final existente = id == null
          ? null
          : Db.registros('reproducoes').where((x) => _int(x['femea_id']) == id && _dia(x['data']) == dataIa).firstOrNull;
      final ficha = <String, Object?>{
        if (lerNumero(d['ecc'] ?? '') case final e?) 'ecc': e,
        if (_implante(d['implante'] ?? '') case final i?) 'implante': i,
        // Planilha antiga: a coluna CIO trazia o escore (1 a 3).
        if (_escoreCio(d['escore_cio'] ?? '') ?? (_cio(d['cio'] ?? '') == null ? _escoreCio(d['cio'] ?? '') : null)
            case final c?)
          'escore_cio': c,
        if (_cio(d['cio'] ?? '') case final c?) 'cio': c,
        ...detalhesIa(d),
      };
      // Já prenhe no Eito de um serviço anterior: a IA da planilha não entra.
      final aberto = id == null ? null : Db.registros('reproducoes').where((x) =>
          _int(x['femea_id']) == id && x['parto_data'] == null && x['diagnostico'] == 'Prenhe' &&
          _dia(x['data']).compareTo(dataIa) < 0).firstOrNull;
      if (existente == null && aberto != null) {
        final parto = _dia(aberto['parto_previsto']).length == 10
            ? _dia(aberto['parto_previsto'])
            : (Db.partoPrevisto(_dia(aberto['data'])) ?? '9999');
        if (parto.compareTo(dataIa) <= 0) {
          // Prenhez antiga sem o parto lançado (ela já pariu): a IA entra.
          l.avisos.add('prenhez de ${_br(_dia(aberto['data']))} sem parto lançado (parto previsto ${_br(parto)}): '
              'lance o parto na ficha');
        } else {
          l.erros.add('já está prenhe no Eito (IA de ${_br(_dia(aberto['data']))}, parto previsto ${_br(parto)})');
        }
      }
      if (existente == null) {
        l.inseminacao = {
          ...ficha,
          'tipo': _tipoServico(d['tipo'] ?? ''),
          'data': dataIa,
          if ((d['touro'] ?? '').isNotEmpty) 'touro': d['touro'],
          if ((d['partida'] ?? '').isNotEmpty) 'partida': d['partida'],
          // Touro cadastrado em Sêmen: liga a dose e puxa o preço (o estoque não muda).
          ...?semenDoTouro(d['touro'] ?? '', d['partida'] ?? ''),
          // A dose sai do estoque no fim da gravação (baixarDosesDoLote).
          'dose_baixada': false,
          if ((d['inseminador'] ?? '').isNotEmpty) 'inseminador': d['inseminador'],
          'diagnostico': 'Pendente',
          'data_diagnostico': null,
          'parto_previsto': null,
          'obs': ['Importado da planilha de IATF', if (obs.isNotEmpty) obs].join(' · '),
        };
        l.acoes.add('${_tipoServico(d['tipo'] ?? '')} em ${_br(dataIa)}${(d['touro'] ?? '').isEmpty ? '' : ' · ${d['touro']}'}');
      } else {
        l.inseminacaoExistente = _int(existente['id']);
        // Completa o que ficou em branco na inseminação já lançada.
        final semen = semenDoTouro(d['touro'] ?? '', d['partida'] ?? '') ?? const {};
        final falta = <String, Object?>{
          for (final e in {
            ...ficha,
            if ((d['touro'] ?? '').isNotEmpty) 'touro': d['touro'],
            if ((d['partida'] ?? '').isNotEmpty) 'partida': d['partida'],
            if ((d['inseminador'] ?? '').isNotEmpty) 'inseminador': d['inseminador'],
            if (existente['semen_id'] == null && semen.isNotEmpty) ...{...semen, 'dose_baixada': false},
          }.entries)
            if (_t(existente[e.key]).trim().isEmpty) e.key: e.value,
        };
        // O que a planilha diz diferente do que já está lançado: não muda, só avisa.
        for (final (campo, nome) in const [('touro', 'touro'), ('inseminador', 'inseminador')]) {
          final noEito = _t(existente[campo]).trim(), naPlanilha = (d[campo] ?? '').trim();
          if (noEito.isNotEmpty && naPlanilha.isNotEmpty && !_mesmoNome(noEito, naPlanilha)) {
            l.avisos.add('$nome no Eito é $noEito, na planilha $naPlanilha (fica o do Eito)');
          }
        }
        final dgNoEito = existente['diagnostico'];
        if (dg1 != null && dgNoEito != null && dgNoEito != 'Pendente' && dgNoEito != dg1 &&
            !(dgNoEito == 'Vazia' && existente['perda'] == true)) {
          l.avisos.add('DG no Eito é $dgNoEito, na planilha $dg1 (fica o do Eito; corrija na ficha se a planilha estiver certa)');
        }
        if (falta.isNotEmpty) {
          l.completarServico = falta;
          l.acoes.add('completa a inseminação (${falta.keys.where((k) => k != 'custo_dose' && k != 'semen_id').map((k) => k == 'escore_cio' ? 'escore de cio' : k).join(', ')})');
        }
      }
      final diag = <String, Object?>{};
      final atual = existente?['diagnostico'];
      if (dg1 != null && (existente == null || atual == 'Pendente')) {
        diag.addAll({
          'diagnostico': dg1,
          'data_diagnostico': dataDg1 ?? _somaDias(dataIa, dgDias),
          'parto_previsto': dg1 == 'Prenhe' ? Db.partoPrevisto(dataIa) : null,
          if (_sexoFeto(d['sexo_feto'] ?? '') case final s?) 'sexo_feto': s,
        });
        l.acoes.add('DG1 $dg1');
      }
      final jaConfirmado = existente?['data_confirmacao'] != null;
      if (dg2 != null && (dg1 == 'Prenhe' || atual == 'Prenhe') && !jaConfirmado) {
        final dt = dataDg2 ?? _somaDias(dataIa, 60);
        diag.addAll(dg2 == 'Prenhe'
            ? {'confirmado': true, 'perda': false, 'data_confirmacao': dt}
            : {'confirmado': false, 'perda': true, 'data_confirmacao': dt, 'diagnostico': 'Vazia', 'parto_previsto': null});
        l.acoes.add(dg2 == 'Prenhe' ? 'DG2 confirmada' : 'DG2 vazia (perda embrionária)');
      }
      if (diag.isNotEmpty) l.diagnostico = diag;
    } else if (dg1 != null && !conflito) {
      l.avisos.add('DG1 sem DATA IATF: não lançado');
    }
    // ECC tirado no D0, antes da IATF.
    final eccD0 = lerNumero(d['ecc'] ?? '');
    if (dataIa == null && eccD0 != null && d0 != null &&
        !(id != null && Db.registros('escores').any((e) => _int(e['animal_id']) == id && _dia(e['data']) == d0))) {
      l.eccD0 = (d0, eccD0);
      l.acoes.add('ECC ${formatarMeses(eccD0)} no D0');
    }

    if (descarte && a?['descarte'] != true) {
      l.descarte = true;
      l.motivoDescarte = diagD0 == 'Vazia' || dg1 == 'Vazia' || dg2 == 'Vazia' ? 'Vazia' : null;
      l.acoes.add('marca para descarte');
    }
  }
  // Não implantadas só entram onde há lote de IATF com o mesmo D0.
  final d0sComLote = {
    for (final p in protocolos) _dia(p['inicio']),
    for (final l in linhas) if (l.entraNoProtocolo && l.erros.isEmpty) l.d0,
  };
  for (final l in linhas.where((l) => l.naoImplantada)) {
    if (d0sComLote.contains(l.d0)) {
      l.acoes.add('fica no lote do D0 ${_br(l.d0)} como não implantada');
    } else {
      l.naoImplantada = false;
    }
  }
  return ConferenciaIatf(linhas, ignoradas, semNumero, linhas.isEmpty && semNumero.isEmpty ? 'A planilha só tem o cabeçalho.' : null,
      protocolo: protocolo, dgDias: dgDias);
}

String _br(Object? iso) {
  final d = _dia(iso);
  return d.length < 10 ? '-' : '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
}

String formatarMeses(double m) => m == m.roundToDouble() ? '${m.round()}' : m.toStringAsFixed(1).replaceAll('.', ',');

/// Grava as linhas boas. Devolve quantas linhas entraram.
/// Última importação gravada neste aparelho, para o "Desfazer": o valor de
/// antes de cada registro que ela mudou e quantos animais lançou. Fica guardada
/// no aparelho (vale depois de fechar o app) até a próxima importação.
typedef ImportacaoFeita = ({Map<String, Map<int, Reg?>> antes, int animais, DateTime quando, int propriedade});
ImportacaoFeita? ultimaImportacaoIatf;

const _chaveUltima = 'ultima_importacao_iatf';

/// Lê do aparelho a última importação (ao abrir a tela de importação).
Future<ImportacaoFeita?> carregarUltimaImportacao() async {
  if (ultimaImportacaoIatf != null) return ultimaImportacaoIatf;
  try {
    final t = (await SharedPreferences.getInstance()).getString('${_chaveUltima}_${Db.dono}');
    if (t == null || t.isEmpty) return null;
    final j = jsonDecode(t) as Map<String, dynamic>;
    return ultimaImportacaoIatf = (
      antes: {
        for (final MapEntry(key: tab, value: regs) in (j['antes'] as Map<String, dynamic>).entries)
          tab: {
            for (final MapEntry(key: id, value: r) in (regs as Map<String, dynamic>).entries)
              int.parse(id): r == null ? null : Map<String, Object?>.from(r as Map),
          },
      },
      animais: j['animais'] as int,
      quando: DateTime.parse(j['quando'] as String),
      propriedade: j['propriedade'] as int,
    );
  } catch (_) {
    return null;
  }
}

Future<void> _guardarUltima(ImportacaoFeita? u) async {
  try {
    final p = await SharedPreferences.getInstance();
    final chave = '${_chaveUltima}_${Db.dono}';
    if (u == null) {
      await p.remove(chave);
      return;
    }
    await p.setString(chave, jsonEncode({
      'antes': {
        for (final MapEntry(key: tab, value: regs) in u.antes.entries) tab: {for (final e in regs.entries) '${e.key}': e.value},
      },
      'animais': u.animais,
      'quando': u.quando.toIso8601String(),
      'propriedade': u.propriedade,
    }));
  } catch (_) {
    // Sem espaço no aparelho: o Desfazer vale só até fechar o app.
  }
}

/// Grava a conferência e guarda o que mudou para [desfazerUltimaImportacao].
Future<int> gravarIatf(ConferenciaIatf c) async {
  final foto = fotoIa();
  try {
    final n = await _gravarIatf(c);
    foto.terminar();
    ultimaImportacaoIatf = (antes: mudancasDesde(foto), animais: n, quando: DateTime.now(), propriedade: Db.pid);
    await _guardarUltima(ultimaImportacaoIatf);
    return n;
  } finally {
    foto.terminar();
  }
}

/// Volta o que a última importação gravou neste aparelho: apaga as vacas
/// novas, as inseminações, os diagnósticos, o ECC e os lotes que ela criou,
/// devolve as doses de sêmen e o que ela completou. Devolve quantos registros mudou.
Future<int> desfazerUltimaImportacao() async {
  final u = ultimaImportacaoIatf ?? await carregarUltimaImportacao();
  if (u == null || u.propriedade != Db.pid) return 0;
  ultimaImportacaoIatf = null;
  await _guardarUltima(null);
  return desfazerMudancas(u.antes);
}

Future<int> _gravarIatf(ConferenciaIatf c) async {
  final boas = c.boas.toList();
  final etapasModelo = protocolosIatf[c.protocolo] ?? protocolosIatf.values.first;
  final agora = DateTime.now().toIso8601String();
  // 1. Animais novos. A mesma vaca pode estar em várias linhas (um D0 em cada).
  final novos = <String, int>{};
  for (final l in boas.where((l) => l.novoAnimal != null)) {
    final k = codigoBrinco(_t(l.novoAnimal!['brinco']));
    if (novos[k] case final ja?) {
      l.animalId = ja;
      continue;
    }
    novos[k] = l.animalId = await Db.inserir('animais', {
      ...l.novoAnimal!,
      'status': 'Ativo',
      'propriedade_id': Db.pid,
      'criado_em': agora,
    });
  }
  // 2. Lotes de IATF: um por D0 (junta no que já existe com o mesmo D0).
  final porD0 = <String, List<int>>{};
  final modeloDoD0 = <String, String>{};
  for (final l in boas.where((l) => l.entraNoProtocolo)) {
    final doD0 = porD0.putIfAbsent(l.d0!, () => []);
    if (!doD0.contains(l.animalId)) doD0.add(l.animalId!);
    if (l.protocolo != null) modeloDoD0.putIfAbsent(l.d0!, () => l.protocolo!);
  }
  final protocoloDoD0 = <String, int>{};
  for (final p in Db.registros('protocolos')) {
    if (_int(p['propriedade_id']) == Db.pid) protocoloDoD0.putIfAbsent(_dia(p['inicio']), () => _int(p['id'])!);
  }
  for (final e in porD0.entries) {
    final existente = protocoloDoD0[e.key];
    if (existente != null) {
      final p = Db.registro('protocolos', existente)!;
      final femeas = Db.ordenarPorBrinco([...((p['femeas'] as List?) ?? const []).map(_int).whereType<int>(), ...e.value]);
      await Db.atualizar('protocolos', existente, {'femeas': femeas});
    } else {
      final modelo = modeloDoD0[e.key] ?? c.protocolo;
      protocoloDoD0[e.key] = await Db.salvarProtocolo(
        nome: modelo,
        inicio: e.key,
        etapas: [for (final (dia, nome) in protocolosIatf[modelo] ?? etapasModelo) {'dia': dia, 'nome': nome}],
        femeas: e.value,
        extras: {'dg_dias': c.dgDias, 'obs': 'Importado da planilha'},
      );
    }
  }
  // Não implantadas do D0 (prenhes ou vazias): ligadas ao lote para os relatórios.
  final naoImplantadas = <int, Set<int>>{};
  for (final l in boas.where((l) => l.naoImplantada)) {
    final pid = protocoloDoD0[l.d0];
    if (pid != null) naoImplantadas.putIfAbsent(pid, () => {}).add(l.animalId!);
  }
  for (final e in naoImplantadas.entries) {
    final p = Db.registro('protocolos', e.key);
    if (p == null) continue;
    final ja = {for (final x in (p['nao_implantadas'] as List?) ?? const []) ?_int(x)};
    await Db.atualizar('protocolos', e.key, {'nao_implantadas': Db.ordenarPorBrinco({...ja, ...e.value}.toList())});
  }
  // Touro de repasse do lote (uma vez por D0; o primeiro que aparecer).
  final repasseFeito = <String>{};
  for (final l in boas) {
    final (touro, inicio) = l.repasse ?? ('', null);
    final pid = protocoloDoD0[l.d0];
    if (touro.isEmpty || pid == null || !repasseFeito.add(l.d0!)) continue;
    final p = Db.registro('protocolos', pid);
    if (p == null) continue;
    await salvarRepasse(pid, touro: touro, inicio: inicio ?? Db.dataEtapa(dataIaProtocolo(p) ?? l.d0!, 10));
  }
  // 3. Prenhes de antes, inseminações, diagnósticos e descartes.
  for (final l in boas) {
    final id = l.animalId!;
    if (l.completarAnimal case final c?) await Db.atualizar('animais', id, c);
    if (l.eccD0 case (final data, final ecc)?) await lancarEcc(id, data, ecc);
    if (l.prenheAntes case final p?) {
      await Db.inserir('reproducoes', {...p, 'femea_id': id});
    }
    if (l.mesesPrenhe case (final rid, final v)?) await Db.atualizar('reproducoes', rid, v);
    if (l.inseminacao case final ia?) {
      // Como no lançamento manual: o serviço anterior que esperava DG fecha como Vazia.
      for (final x in Db.registros('reproducoes').where((x) =>
          _int(x['femea_id']) == id && x['diagnostico'] == 'Pendente' && x['parto_data'] == null &&
          _dia(x['data']).compareTo(_dia(ia['data'])) < 0).toList()) {
        await Db.atualizar('reproducoes', _int(x['id'])!,
            {'diagnostico': 'Vazia', 'data_diagnostico': ia['data'], 'parto_previsto': null, 'vazia_por': 'reinseminacao'});
      }
      final pid = l.d0 == null ? null : protocoloDoD0[l.d0];
      l.inseminacaoExistente = await Db.inserir('reproducoes', {
        ...ia,
        'femea_id': id,
        if (pid != null) 'protocolo_id': pid,
        if (pid != null) 'protocolo': Db.registro('protocolos', pid)?['nome'],
      });
    }
    if (l.completarServico case final c? when l.inseminacaoExistente != null) {
      await Db.atualizar('reproducoes', l.inseminacaoExistente!, c);
    }
    if (l.diagnostico case final dg? when l.inseminacaoExistente != null) {
      await Db.atualizar('reproducoes', l.inseminacaoExistente!, dg);
    }
    if (l.descarte) {
      // No lote de IATF, sai das etapas como descarte (como no Modo Inseminação).
      final lote = l.d0 == null ? null : Db.registro('protocolos', protocoloDoD0[l.d0]);
      if (lote != null && l.inseminacaoExistente == null && ((lote['femeas'] as List?) ?? const []).map(_int).contains(id)) {
        await descartarDoProtocolo(_int(lote['id'])!, id, motivo: l.motivoDescarte);
      }
      await Db.atualizar('animais', id, {'descarte': true, if (l.motivoDescarte != null) 'descarte_motivo': l.motivoDescarte});
    }
  }
  // Doses das inseminações: saem do estoque de sêmen (como no Modo Inseminação).
  // Só chama quando há dose a baixar com o sêmen cadastrado.
  for (final pid in {for (final l in boas) if (l.d0 != null) protocoloDoD0[l.d0]}.whereType<int>()) {
    final p = Db.registro('protocolos', pid);
    if (p != null &&
        dosesPendentesDoLote(p).any((s) =>
            Db.registro('semens', s['semen_id']) != null || semenDoTouro(_t(s['touro']), _t(s['partida'])) != null)) {
      await baixarDosesDoLote(pid);
    }
  }
  return boas.length;
}

// ---------- Duplicadas de importação ----------

/// Fêmeas que a importação cadastrou de novo porque o brinco veio sem os zeros
/// ("1" na planilha, "01" no Eito): {duplicada: original}.
Map<int, int> duplicadasDaImportacao() {
  final animais = [
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid && (a['status'] ?? 'Ativo') == 'Ativo' && a['sexo'] == 'F') a,
  ];
  final originais = <String, int>{
    for (final a in animais)
      if (a['origem'] != origemImportacaoIatf) codigoBrinco(_t(a['brinco'])): _int(a['id'])!,
  };
  return {
    for (final a in animais)
      if (a['origem'] == origemImportacaoIatf)
        if (originais[codigoBrinco(_t(a['brinco']))] case final o? when o != _int(a['id'])) _int(a['id'])!: o,
  };
}

/// Passa para a vaca original o que foi lançado na duplicada (serviços,
/// lote de IATF e descarte) e apaga a duplicada. Devolve quantas juntou.
Future<int> juntarDuplicadas() async {
  final pares = duplicadasDaImportacao();
  for (final e in pares.entries) {
    final dup = e.key, orig = e.value;
    final daOriginal = [for (final r in Db.registros('reproducoes')) if (_int(r['femea_id']) == orig) r];
    final prenheAberta = daOriginal.any((r) => r['diagnostico'] == 'Prenhe' && r['parto_data'] == null);
    for (final r in [for (final r in Db.registros('reproducoes')) if (_int(r['femea_id']) == dup) r]) {
      final repetido = daOriginal.any((x) => _dia(x['data']) == _dia(r['data'])) ||
          (r['data_estimada'] == true && prenheAberta);
      if (repetido) {
        await Db.excluir('reproducoes', _int(r['id'])!);
      } else {
        await Db.atualizar('reproducoes', _int(r['id'])!, {'femea_id': orig});
      }
    }
    for (final p in Db.registros('protocolos')) {
      List<int>? troca(Object? lista) {
        final l = [for (final x in (lista as List?) ?? const []) _int(x)];
        if (!l.contains(dup)) return null;
        return {for (final x in l) if (x != null) x == dup ? orig : x}.toList();
      }
      final f = troca(p['femeas']), d = troca(p['descartes']), n = troca(p['nao_implantadas']);
      if (f != null || d != null || n != null) {
        await Db.atualizar('protocolos', _int(p['id'])!,
            {if (f != null) 'femeas': f, if (d != null) 'descartes': d, if (n != null) 'nao_implantadas': n});
      }
    }
    final a = Db.registro('animais', dup);
    // O que a duplicada trouxe da planilha e falta na original (raça, categoria, lote...).
    final o = Db.registro('animais', orig);
    if (a != null && o != null) {
      final falta = <String, Object?>{
        for (final k in const ['raca', 'categoria', 'lote_id', 'piquete_id', 'nascimento'])
          if (_t(o[k]).trim().isEmpty && _t(a[k]).trim().isNotEmpty) k: a[k],
        if (_t(a['obs']).trim().isNotEmpty && !_t(o['obs']).contains(_t(a['obs']).trim()))
          'obs': [if (_t(o['obs']).trim().isNotEmpty) _t(o['obs']).trim(), _t(a['obs']).trim()].join(' · '),
      };
      if (falta.isNotEmpty) await Db.atualizar('animais', orig, falta);
    }
    if (a?['descarte'] == true) {
      await Db.atualizar('animais', orig, {'descarte': true, if (a?['descarte_motivo'] != null) 'descarte_motivo': a!['descarte_motivo']});
    }
    await Db.excluir('animais', dup);
  }
  return pares.length;
}

/// Sêmen cadastrado nesta propriedade com o nome do [touro] (e a [partida],
/// se informada): {semen_id, partida, custo_dose}. Null se não achar.
/// Sêmen cadastrado para o touro da planilha. Aceita o nome escrito de outro
/// jeito: todas as palavras da planilha precisam estar no cadastro, com até uma
/// letra de diferença nas palavras de 4 letras ou mais ("LLA ANTONY" acha
/// "LLA Anthony 454"; "VALOR V3" acha "Valor FIV V3").
Reg? semenDoTouro(String touro, String partida) {
  if (touro.trim().isEmpty) return null;
  final todos = [for (final s in Db.registros('semens')) if (_int(s['propriedade_id']) == Db.pid) s];
  var candidatos = [for (final s in todos) if (_chave(_t(s['touro'])) == _chave(touro)) s];
  if (candidatos.isEmpty) {
    final palavras = _palavras(touro);
    if (palavras.isEmpty) return null;
    candidatos = [
      for (final s in todos)
        if (palavras.every((p) => _palavras(_t(s['touro'])).any((c) => _parecida(p, c)))) s,
    ];
    // Nomes de touros diferentes que batem os dois: não escolhe.
    if ({for (final s in candidatos) _chave(_t(s['touro']))}.length > 1) return null;
  }
  if (candidatos.isEmpty) return null;
  final s = candidatos.where((s) => partida.isNotEmpty && _chave(_t(s['partida'])) == _chave(partida)).firstOrNull ??
      candidatos.first;
  return {
    'semen_id': s['id'],
    if (_t(s['partida']).isNotEmpty && partida.isEmpty) 'partida': s['partida'],
    if (s['preco_dose'] is num) 'custo_dose': s['preco_dose'],
  };
}

List<String> _palavras(String s) =>
    [for (final p in _chave(s).split(RegExp(r'[^a-z0-9]+'))) if (p.length >= 2) p];

/// Mesmo nome escrito de outro jeito: todas as palavras do nome mais curto
/// aparecem no outro, com até uma letra de diferença ("LLA ANTONY" = "LLA Anthony 454").
bool _mesmoNome(String a, String b) {
  var x = _palavras(a), y = _palavras(b);
  if (x.isEmpty || y.isEmpty) return _chave(a) == _chave(b);
  if (x.length > y.length) (x, y) = (y, x);
  return x.every((p) => y.any((q) => _parecida(p, q)));
}

bool _parecida(String a, String b) {
  if (a == b) return true;
  if (a.length < 4 || b.length < 4 || (a.length - b.length).abs() > 1) return false;
  // Distância de edição até 1.
  var i = 0, j = 0, dif = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      i++;
      j++;
      continue;
    }
    if (++dif > 1) return false;
    if (a.length > b.length) {
      i++;
    } else if (b.length > a.length) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  return dif + (a.length - i) + (b.length - j) <= 1;
}

/// Inseminações do lote importadas da planilha cuja dose ainda não saiu do
/// estoque de sêmen.
List<Reg> dosesPendentesDoLote(Reg p) => [
      for (final v in resultadoProtocolo(p).vacas)
        if (v.servico case final s? when s['dose_baixada'] == false && s['tipo'] != 'Monta natural') s,
    ];

/// Baixa do estoque de sêmen as doses das inseminações importadas do lote
/// (uma por IA). Liga o sêmen pelo nome do touro quando falta. Devolve quantas
/// doses baixou e os touros que não estão em Sêmen e touros.
Future<(int, Set<String>)> baixarDosesDoLote(int protocoloId) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) return (0, <String>{});
  var n = 0;
  final semCadastro = <String>{};
  for (final s in dosesPendentesDoLote(p)) {
    var semenId = _int(s['semen_id']);
    final extra = <String, Object?>{};
    if (semenId == null || Db.registro('semens', semenId) == null) {
      final achado = semenDoTouro(_t(s['touro']), _t(s['partida']));
      if (achado == null) {
        semCadastro.add(_t(s['touro']).trim().isEmpty ? 'sem touro na planilha' : _t(s['touro']).trim());
        continue;
      }
      semenId = _int(achado['semen_id']);
      extra.addAll({'semen_id': semenId, if (s['custo_dose'] == null && achado['custo_dose'] != null) 'custo_dose': achado['custo_dose']});
    }
    // Marca antes de baixar: se algo falhar no meio, não baixa de novo.
    await Db.atualizar('reproducoes', _int(s['id'])!, {...extra, 'dose_baixada': true});
    await Db.somarCampo('semens', semenId!, 'doses', -1);
    n++;
  }
  return (n, semCadastro);
}
