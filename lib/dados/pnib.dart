// PNIB (Programa Nacional de Identificação Individual de Bovinos e Búfalos),
// conforme a Portaria SDA/MAPA nº 1.331, de 21/07/2025, com o cronograma adiado
// em um ano pela Portaria SDA/MAPA nº 1.730, de 23/12/2026 (DOU de 24/12/2026),
// e o Plano Estratégico PNIB do MAPA:
//
// - Etapa 1 (2025): sistema federal e Base Central.
// - Etapa 2 (2026–2027): órgãos estaduais de defesa integram seus sistemas.
// - Etapa 3 (2028–2030): identificação obrigatória das fêmeas vacinadas contra
//   a brucelose (PNCEBT) e dos animais em protocolos privados aprovados.
// - Etapa 4 (2031–2033): todo animal identificado antes da 1ª movimentação.
// - A partir de 01/01/2034: proibido movimentar bovino ou búfalo sem número.
// As etapas são cumulativas e o estado pode antecipar o cronograma.
//
// Número oficial: "076" (Brasil, ISO) + 6 dígitos gerados pelo sistema +
// 6 dígitos de manejo = 15 dígitos, impresso em preto no brinco amarelo.
// Dados obrigatórios por animal: espécie, sexo, mês/ano de nascimento, data de
// cadastro, data de identificação, data de baixa, se é importado e se nasceu
// na propriedade onde foi identificado.
//
// O número fica no campo animais.sisbov (o SISBOV antigo continua aceito).
// Dispositivo, data de identificação e importado: animais.pnib_dispositivo,
// animais.pnib_data e animais.importado. Ajustes em config/pnib.
import 'db.dart';
import 'sanidade_oficial.dart' show ehVacinaBrucelose;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_dois(d.month)}-${_dois(d.day)}';
String _hoje() => _iso(DateTime.now());
String _br(String iso) => iso.length >= 10 ? '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}' : iso;

// ---------- Número oficial ----------

String soDigitos(String s) => s.replaceAll(RegExp(r'\D'), '');

/// Segue o padrão PNIB: 076 + 12 dígitos.
bool ehNumeroPnib(Object? n) => RegExp(r'^076\d{12}$').hasMatch(soDigitos(_t(n)));

/// "076 123456 789012" (como vem impresso no brinco).
String formatarPnib(Object? n) {
  final d = soDigitos(_t(n));
  if (d.length != 15) return _t(n);
  return '${d.substring(0, 3)} ${d.substring(3, 9)} ${d.substring(9)}';
}

/// Os 6 últimos dígitos (número de manejo, o que se lê no curral).
String numeroManejo(Object? n) {
  final d = soDigitos(_t(n));
  return d.length == 15 ? d.substring(9) : '';
}

/// Aviso sobre o formato (não impede gravar: o SISBOV antigo tem outro padrão).
String? avisoNumero(String numero) {
  final d = soDigitos(numero);
  if (d.isEmpty) return null;
  if (d.length != 15) return 'O número do PNIB tem 15 dígitos (este tem ${d.length}).';
  if (!d.startsWith('076')) return 'Não começa com 076 (padrão PNIB). Se for número SISBOV antigo, pode gravar.';
  return null;
}

bool temNumeroOficial(Reg a) => _t(a['sisbov']).trim().isNotEmpty;

/// Os quatro jeitos de identificar aceitos no Plano Estratégico do PNIB.
const dispositivosPnib = [
  'Brinco bandeira eletrônico',
  'Botton eletrônico',
  'Bandeira + botton (um eletrônico)',
  'Dois brincos visuais',
];

bool dispositivoEletronico(Object? d) => _t(d).isNotEmpty && _t(d) != 'Dois brincos visuais';

/// Búfalo pela raça (o resto é bovino).
String especie(Reg a) =>
    RegExp(r'b[uú]fal|murrah|jafarabad|mediterr[aâ]ne|carabao', caseSensitive: false).hasMatch(_t(a['raca']))
        ? 'Bubalino'
        : 'Bovino';

// ---------- Cronograma da Portaria ----------

class EtapaPnib {
  const EtapaPnib(this.numero, this.inicio, this.fim, this.titulo, this.detalhe);
  final int numero;
  final String inicio, fim, titulo, detalhe;
  bool contem(String dia) => dia.compareTo(inicio) >= 0 && dia.compareTo(fim) <= 0;
  String get periodo => numero == 5 ? 'a partir de ${_br(inicio)}' : '${_br(inicio)} a ${_br(fim)}';
}

const etapasPnib = [
  EtapaPnib(1, '2025-01-01', '2025-12-31', 'Estruturação',
      'O MAPA monta o sistema federal e a Base Central de dados.'),
  EtapaPnib(2, '2026-01-01', '2027-12-31', 'Integração dos estados',
      'Os órgãos estaduais de defesa adaptam seus sistemas e se ligam à Base Central. A identificação avança em manejos sanitários e protocolos privados.'),
  EtapaPnib(3, '2028-01-01', '2030-12-31', 'Obrigatória em grupos',
      'Número oficial obrigatório nas fêmeas vacinadas contra a brucelose e nos animais de protocolos privados aprovados, até a primeira movimentação.'),
  EtapaPnib(4, '2031-01-01', '2033-12-31', 'Todo o rebanho',
      'Todo animal que se movimenta no país precisa estar identificado antes da primeira movimentação.'),
  EtapaPnib(5, '2034-01-01', '9999-12-31', 'Obrigatoriedade plena',
      'Fica proibido movimentar bovinos e búfalos sem identificação individual.'),
];

EtapaPnib etapaPnib(String dia) =>
    etapasPnib.firstWhere((e) => e.contem(dia), orElse: () => dia.compareTo('2025-01-01') < 0 ? etapasPnib.first : etapasPnib.last);

// ---------- Ajustes (config/pnib) ----------

Reg configPnib() => Db.registro('config', 'pnib') ?? const {};

Future<void> salvarConfigPnib(Reg v) => Db.salvarConfig('pnib', {
      for (final e in configPnib().entries)
        if (e.key != 'id') e.key: e.value,
      ...v,
    });

/// A fazenda participa de protocolo privado (frigorífico, certificadora, SISBOV).
bool get emProtocoloPrivado => configPnib()['protocolo_privado'] == true;

/// O estado antecipou a obrigação para todo o rebanho.
bool get estadoAntecipou => configPnib()['estado_antecipou'] == true;

// ---------- Obrigação por animal ----------

/// Fêmeas com vacina de brucelose lançada (qualquer data).
Set<int> vacinadasBrucelose() => {
      for (final s in Db.registros('sanidade'))
        if (ehVacinaBrucelose(s['produto']) && _int(s['animal_id']) != null) _int(s['animal_id'])!,
    };

/// Por que o animal já precisa de número oficial em [dia] (null: ainda não é
/// obrigatório, só recomendado). A obrigação vale para sair da fazenda.
String? motivoObrigatorio(Reg a, String dia, {Set<int>? vacinadas}) {
  final etapa = etapaPnib(dia).numero;
  if (etapa >= 4 || estadoAntecipou) return 'Todo o rebanho (etapa ${etapa >= 4 ? etapa : 'antecipada pelo estado'})';
  if (etapa == 3) {
    if (a['sexo'] == 'F' && (vacinadas ?? vacinadasBrucelose()).contains(_int(a['id']))) {
      return 'Fêmea vacinada contra brucelose';
    }
    if (emProtocoloPrivado) return 'Protocolo privado';
  }
  return null;
}

class SituacaoPnib {
  SituacaoPnib(this.dia, this.ativos, this.identificados, this.semNumero, this.soEletronico, this.obrigatorios,
      this.eletronico076, this.femeasVacinadasSemNumero);
  final String dia;
  final int ativos;
  final int identificados;

  /// Sem número oficial, em ordem: obrigatórios, fêmeas, depois os mais velhos.
  final List<Reg> semNumero;

  /// Têm brinco eletrônico, mas sem número oficial lançado.
  final int soEletronico;

  /// Sem número e já obrigados (com o motivo).
  final List<(Reg, String)> obrigatorios;

  /// Sem número oficial, mas o brinco eletrônico já tem código 076 (talvez o oficial).
  final List<Reg> eletronico076;

  /// Fêmeas vacinadas contra brucelose sem número (as primeiras da etapa 3).
  final int femeasVacinadasSemNumero;

  EtapaPnib get etapa => etapaPnib(dia);
  double get percentual => ativos == 0 ? 0 : identificados / ativos;
  int get femeasSemNumero => semNumero.where((a) => a['sexo'] == 'F').length;
}

List<Reg> _ativos(bool todas) => [
      for (final a in Db.registros('animais'))
        if (a['status'] == 'Ativo' && (todas || _int(a['propriedade_id']) == Db.pid)) a,
    ];

SituacaoPnib situacaoPnib({bool todasPropriedades = false, String? hoje}) {
  final dia = hoje ?? _hoje();
  final ativos = _ativos(todasPropriedades);
  final vac = vacinadasBrucelose();
  final motivos = <int, String>{};
  for (final a in ativos) {
    if (temNumeroOficial(a)) continue;
    final m = motivoObrigatorio(a, dia, vacinadas: vac);
    if (m != null) motivos[_int(a['id'])!] = m;
  }
  final sem = ativos.where((a) => !temNumeroOficial(a)).toList()
    ..sort((x, y) {
      final ox = motivos.containsKey(_int(x['id'])) ? 0 : 1, oy = motivos.containsKey(_int(y['id'])) ? 0 : 1;
      if (ox != oy) return ox.compareTo(oy);
      final fx = x['sexo'] == 'F' ? 0 : 1, fy = y['sexo'] == 'F' ? 0 : 1;
      if (fx != fy) return fx.compareTo(fy);
      final nx = _dia(x['nascimento']), ny = _dia(y['nascimento']);
      if (nx.isEmpty != ny.isEmpty) return nx.isEmpty ? 1 : -1;
      return nx.compareTo(ny);
    });
  final soEle = sem.where((a) => _t(a['rfid']).trim().isNotEmpty).length;
  return SituacaoPnib(
    dia,
    ativos.length,
    ativos.length - sem.length,
    sem,
    soEle,
    [for (final a in sem) if (motivos[_int(a['id'])] != null) (a, motivos[_int(a['id'])]!)],
    sem.where((a) => ehNumeroPnib(a['rfid'])).toList(),
    sem.where((a) => a['sexo'] == 'F' && vac.contains(_int(a['id']))).length,
  );
}

/// Grava o número oficial (confere se já não é de outro animal), o dispositivo
/// e a data de identificação. Brinco eletrônico PNIB sem RFID lançado: o
/// número oficial vira também o eletrônico (é o mesmo código que o bastão lê).
Future<void> gravarNumeroOficial(int animalId, String numero, {String? dispositivo, String? data}) async {
  final n = numero.replaceAll(RegExp(r'\s'), '');
  if (n.isEmpty) return;
  final a = Db.registro('animais', animalId);
  await Db.atualizar('animais', animalId, {
    'sisbov': n,
    'pnib_data': data ?? _t(a?['pnib_data']).ifEmpty(_hoje()),
    if (dispositivo != null) 'pnib_dispositivo': dispositivo,
    if (dispositivoEletronico(dispositivo) && ehNumeroPnib(n) && _t(a?['rfid']).trim().isEmpty) 'rfid': soDigitos(n),
  });
}

/// Usa o código 076 do brinco eletrônico como número oficial (o dono confirma antes).
Future<int> usarEletronicoComoOficial(List<Reg> animais, {String? data}) async {
  var n = 0;
  for (final a in animais) {
    if (temNumeroOficial(a) || !ehNumeroPnib(a['rfid'])) continue;
    try {
      await gravarNumeroOficial(_int(a['id'])!, soDigitos(_t(a['rfid'])), dispositivo: _t(a['pnib_dispositivo']).isEmpty ? 'Brinco bandeira eletrônico' : null, data: data);
      n++;
    } on RegistroDuplicado {
      // Número de outro animal: fica para conferir à mão.
    }
  }
  return n;
}

// ---------- Movimentação (saídas) ----------

/// Saídas que movimentam o animal para outra propriedade (exigem número).
const saidasQueMovimentam = {'Venda', 'Transferência', 'Doação'};

/// Animais sem número oficial que já precisariam dele para sair em [data].
List<(Reg, String)> semNumeroParaSair(List<int> ids, String data, String? tipo) {
  if (!saidasQueMovimentam.contains(tipo)) return const [];
  final vac = vacinadasBrucelose();
  final r = <(Reg, String)>[];
  for (final id in ids) {
    final a = Db.registro('animais', id);
    if (a == null || temNumeroOficial(a)) continue;
    final m = motivoObrigatorio(a, data, vacinadas: vac);
    if (m != null) r.add((a, m));
  }
  return r;
}

/// Texto do aviso ao lançar a saída (null: nada a avisar).
String? avisoSaidaPnib(List<int> ids, String data, String? tipo) {
  final sem = semNumeroParaSair(ids, data, tipo);
  if (sem.isEmpty) return null;
  final lista = sem.take(12).map((s) => '${s.$1['brinco']} (${s.$2})').join('\n');
  final mais = sem.length > 12 ? '\n… e mais ${sem.length - 12}' : '';
  final proibido = data.compareTo('2034-01-01') >= 0;
  return '${sem.length} animal(is) sem número oficial do PNIB:\n\n$lista$mais\n\n'
      '${proibido ? 'Desde 01/01/2034 é proibido movimentar bovino ou búfalo sem identificação individual.' : 'Pelo cronograma do PNIB (Portaria SDA/MAPA nº 1.730/2026), eles precisam estar identificados antes de sair da fazenda (a GTA pode ser negada).'}'
      ' Registrar mesmo assim?';
}

// ---------- Avisos na fila do dia ----------

List<(String chave, String titulo, String detalhe, bool atrasado)> avisosPnib(String hoje) {
  final s = situacaoPnib(hoje: hoje);
  if (s.ativos == 0) return const [];
  final r = <(String, String, String, bool)>[];
  if (s.obrigatorios.isNotEmpty) {
    r.add(('pnib_obrig_$hoje', 'PNIB · ${s.obrigatorios.length} animal(is) obrigados sem número oficial',
        'Identificar antes de sair da fazenda (${s.etapa.titulo.toLowerCase()})', true));
  } else if (s.etapa.numero == 2) {
    final faltam = DateTime.parse('2028-01-01').difference(DateTime.parse(hoje)).inDays;
    if (faltam <= 60 && s.femeasVacinadasSemNumero > 0) {
      r.add(('pnib_etapa3_$hoje', 'PNIB · etapa 3 começa em 01/01/2028',
          '${s.femeasVacinadasSemNumero} fêmea(s) vacinada(s) contra brucelose ainda sem número oficial', faltam <= 15));
    }
  }
  return r;
}

// ---------- Plano de ação da fazenda ----------

class ItemPlanoPnib {
  ItemPlanoPnib(this.chave, this.titulo, this.detalhe, this.prazo, {this.feito = false, this.automatico = false});
  final String chave, titulo, detalhe, prazo;
  final bool feito;

  /// Marcado pelo próprio app conforme os lançamentos (não tem caixinha).
  final bool automatico;
  bool atrasado(String hoje) => !feito && prazo.compareTo(hoje) < 0;
}

/// Órgãos estaduais de defesa agropecuária mais comuns (os outros: genérico).
const orgaoDefesaPorUf = {
  'BA': 'ADAB',
  'GO': 'Agrodefesa',
  'TO': 'Adapec',
  'MT': 'Indea-MT',
  'MS': 'Iagro',
  'MG': 'IMA',
  'PR': 'Adapar',
  'PA': 'Adepará',
  'RO': 'Idaron',
  'MA': 'Aged-MA',
  'SC': 'Cidasc',
  'SP': 'Defesa Agropecuária de SP',
};

String orgaoDefesa([String? uf]) {
  final u = uf ?? _t(Db.prop.value?['uf']);
  return orgaoDefesaPorUf[u] ?? 'órgão de defesa agropecuária do estado';
}

List<ItemPlanoPnib> planoAcaoPnib({String? hoje}) {
  final dia = hoje ?? _hoje();
  final s = situacaoPnib(hoje: dia);
  final c = configPnib();
  bool feito(String k) => c['feito_$k'] == true;
  final orgao = orgaoDefesa();
  final r = <ItemPlanoPnib>[
    ItemPlanoPnib('cadastro', 'Atualizar o cadastro da propriedade no $orgao',
        'Cadastro desatualizado trava o registro dos animais na Base Central.', '2027-12-31', feito: feito('cadastro')),
    ItemPlanoPnib('estado', 'Perguntar ao $orgao se o estado vai antecipar o cronograma',
        'O estado pode adiantar as etapas depois de integrar o sistema. Se antecipou, marque em Ajustes.', '2027-12-31',
        feito: feito('estado')),
    ItemPlanoPnib('protocolos', 'Ver se a fazenda está em protocolo privado e revisar contratos',
        'Frigorífico, certificadora, SISBOV, Cota Hilton: quem lança os dados, prazos e responsabilidade por erro.',
        '2027-12-31', feito: feito('protocolos')),
    ItemPlanoPnib('car', 'Conferir o CAR e a regularidade ambiental',
        'Sem embargo nem sobreposição: os dados da rastreabilidade podem ser cruzados com o CAR.', '2027-12-31',
        feito: feito('car')),
  ];
  final precisam = s.femeasVacinadasSemNumero + (emProtocoloPrivado ? s.semNumero.where((a) => a['sexo'] != 'F').length : 0);
  r.add(ItemPlanoPnib(
      'brincos',
      'Comprar brincos padrão PNIB${precisam > 0 ? ' (~$precisam para a etapa 3)' : ''}',
      'Amarelo, inviolável, com o número 076 em preto. Bandeira ou botton eletrônico (ou dois visuais). Os números da Base Central são gratuitos.',
      '2027-12-31',
      feito: feito('brincos')));
  r.add(ItemPlanoPnib(
      'bezerras',
      'Identificar as bezerras na vacinação da brucelose',
      s.femeasVacinadasSemNumero == 0
          ? 'Nenhuma fêmea vacinada sem número.'
          : '${s.femeasVacinadasSemNumero} fêmea(s) vacinada(s) sem número. Aproveite o manejo de 3 a 8 meses para pôr o brinco.',
      '2028-01-01',
      feito: s.femeasVacinadasSemNumero == 0,
      automatico: true));
  if (emProtocoloPrivado) {
    r.add(ItemPlanoPnib('protocolo_animais', 'Identificar os animais do protocolo privado',
        'Obrigatório na etapa 3, antes da primeira movimentação.', '2028-01-01',
        feito: s.semNumero.isEmpty, automatico: true));
  }
  final anos = 2031 - int.parse(dia.substring(0, 4));
  final meta = anos > 0 ? (s.semNumero.length / anos).ceil() : s.semNumero.length;
  r.add(ItemPlanoPnib(
      'rebanho',
      'Identificar todo o rebanho',
      s.semNumero.isEmpty
          ? 'Todos os animais ativos têm número oficial.'
          : '${s.semNumero.length} sem número${anos > 0 ? ' · meta de ~$meta por ano, começando pelos lotes que vão sair' : ''}.',
      '2030-12-31',
      feito: s.semNumero.isEmpty,
      automatico: true));
  r.add(ItemPlanoPnib('pleno', 'Nenhum animal sai da fazenda sem número oficial',
      'A partir de 01/01/2034 a movimentação sem identificação é proibida. O Eito avisa na hora de lançar a venda.',
      '2034-01-01',
      feito: s.semNumero.isEmpty, automatico: true));
  r.sort((x, y) => x.prazo.compareTo(y.prazo));
  return r;
}

Future<void> marcarItemPlano(String chave, bool v) => salvarConfigPnib({'feito_$chave': v});

// ---------- Planilha ----------

String _csv(Object? v) {
  final s = _t(v).replaceAll('"', '""');
  return s.contains(';') || s.contains('"') || s.contains('\n') ? '"$s"' : s;
}

String _mesAno(Object? nasc) {
  final d = _dia(nasc);
  return d.length >= 7 ? '${d.substring(5, 7)}/${d.substring(0, 4)}' : '';
}

/// Planilha (CSV com ;) com os dados obrigatórios do PNIB: o rebanho ativo e
/// os que já saíram com número oficial (com a data de baixa).
String csvIdentificacao({bool todasPropriedades = false}) {
  final b = StringBuffer('numero_oficial;brinco;brinco_eletronico;numero_manejo;dispositivo;data_identificacao;'
      'data_cadastro;especie;sexo;mes_ano_nascimento;nascimento;importado;nascido_na_propriedade;'
      'data_baixa;situacao;raca;categoria;mae_brinco;propriedade;uf\n');
  final animais = [
    for (final a in Db.registros('animais'))
      if ((todasPropriedades || _int(a['propriedade_id']) == Db.pid) &&
          (a['status'] == 'Ativo' || temNumeroOficial(a)))
        a,
  ]..sort((x, y) {
      final ax = x['status'] == 'Ativo' ? 0 : 1, ay = y['status'] == 'Ativo' ? 0 : 1;
      return ax != ay ? ax.compareTo(ay) : Db.compararBrinco(x['brinco'], y['brinco']);
    });
  for (final a in animais) {
    final p = Db.registro('propriedades', a['propriedade_id']);
    final mae = Db.registro('animais', a['mae_id']);
    final saida = a['status'] == 'Ativo' ? null : Db.registro('saidas', a['saida_id']);
    b.writeln([
      a['sisbov'], a['brinco'], a['rfid'], numeroManejo(a['sisbov']), a['pnib_dispositivo'], _dia(a['pnib_data']),
      _dia(a['criado_em']), especie(a), a['sexo'], _mesAno(a['nascimento']), _dia(a['nascimento']),
      a['importado'] == true ? 'Sim' : 'Não', a['origem'] == 'Nascimento' ? 'Sim' : 'Não',
      _dia(saida?['data']), a['status'], a['raca'], a['categoria'], mae?['brinco'], p?['nome'], p?['uf'],
    ].map(_csv).join(';'));
  }
  return b.toString();
}

extension on String {
  String ifEmpty(String outro) => isEmpty ? outro : this;
}
