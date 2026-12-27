// Dados do Eito no Firestore, em usuarios/{uid}/{tabela}/{id}.
// Quem entra pela equipe (gerente ou peão) usa os dados do dono: usuarios/{dono}.
//
// Como funciona:
// - Ao entrar, o app "escuta" todas as tabelas do usuário. O Firestore guarda
//   uma cópia no aparelho (IndexedDB), então tudo abre e funciona sem sinal.
// - As telas leem de uma cópia em memória (rápida) e se atualizam sozinhas
//   quando algo muda, inclusive quando outro aparelho (iPhone/computador) grava.
// - Gravações NÃO esperam a nuvem: vão para o aparelho na hora e o Firestore
//   envia sozinho quando houver internet. [pendentes] mostra quantas faltam.
//
// As funções têm os mesmos nomes da versão antiga do Eito Gestão (SQLite),
// para as telas continuarem iguais. As antigas consultas SQL viraram Dart.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

typedef Reg = Map<String, Object?>;

/// Duração média da gestação bovina (dias). Zebuínos (Nelore) ~290; taurinos ~283.
const diasGestacao = 290;

/// Tabelas que o contador grava (o financeiro).
const tabelasContador = {'contas', 'dividas', 'custos', 'contatos', 'cotacoes', 'config', 'config_fin', 'funcionarios', 'pagamentos_func', 'abates', 'contratos', 'seguros'};

/// Ajustes com dados pessoais e financeiros do dono (CPF e contas do LCDPR,
/// patrimônio, negócio). Ficam em config_fin, que o peão, o veterinário e o
/// zootecnista não leem nem gravam (antes ficavam em config).
const configFinanceira = {'lcdpr', 'patrimonio', 'negocio', 'contas_ajustes'};

/// O que cada papel da equipe grava. Espelha campoGrava em firestore.rules:
/// mudou lá, muda aqui.
const tabelasPorPapel = <String, Set<String>>{
  'peao': {'animais', 'pesagens', 'sanidade', 'reproducoes', 'escores', 'ordenhas', 'pastagens', 'ocorrencias',
    'contagens', 'chuvas', 'insumos', 'estoque', 'semens', 'fotos', 'tarefas', 'config', 'protocolos', 'pesagens_avulsas',
    'maquinas', 'manutencoes', 'volumosos', 'diario'},
  'veterinario': {'animais', 'reproducoes', 'protocolos', 'estacoes', 'semens', 'sanidade', 'escores', 'pesagens',
    'ocorrencias', 'fotos', 'tarefas', 'config', 'estoque', 'pastagens', 'pesagens_avulsas', 'exames_androl', 'diario'},
  'zootecnista': {'pesagens', 'escores', 'insumos', 'precos_insumo', 'batidas', 'estoque', 'formulas', 'dietas',
    'confinamentos', 'cocho', 'fotos', 'tarefas', 'config', 'pastagens', 'ocorrencias', 'animais', 'reproducoes', 'sanidade', 'custos', 'pesagens_avulsas', 'volumosos', 'diario'},
  'contador': tabelasContador,
};

/// Nome amigável das tabelas, para avisar o que o papel não pode lançar.
const _nomeTabela = {
  'saidas': 'vendas e saídas',
  'entradas': 'compras',
  'propriedades': 'propriedades',
  'lotes': 'lotes',
  'piquetes': 'piquetes',
  'custos': 'custos',
  'contas': 'contas',
  'config_fin': 'dados fiscais, do LCDPR e do patrimônio',
  'seguros': 'seguros',
  'diario': 'caderno, recados e ponto',
};

/// Situação do animal conforme o tipo de saída.
const statusPorSaida = {
  'Venda': 'Vendido',
  'Morte': 'Morto',
  'Consumo': 'Consumido',
  'Transferência': 'Transferido',
  'Doação': 'Doado',
  'Troca': 'Trocado',
  'Empréstimo': 'Emprestado',
  'Desaparecido': 'Desaparecido',
};

/// Saídas que podem voltar ao rebanho (animal achado, touro emprestado que voltou).
const saidasQueVoltam = {'Empréstimo', 'Desaparecido'};

String _hoje() {
  final d = DateTime.now();
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Tentativa de gravar um brinco (ou brinco eletrônico) que já existe.
/// Nasceu na fazenda: lançado como nascimento, ou cria de uma vaca daqui que
/// não veio de compra (bezerro comprado ao pé da mãe não conta).
bool nascidoNaFazenda(Reg a) =>
    a['origem'] == 'Nascimento' ||
    (a['mae_id'] != null && a['origem'] != 'Compra' && Db.registro('entradas', a['entrada_id'])?['tipo'] != 'Compra');

/// Vaca adulta: Vaca ou Primípara (novilha de primeira cria).
bool ehVaca(Object? categoria) => categoria == 'Vaca' || categoria == 'Primípara';

class RegistroDuplicado implements Exception {
  const RegistroDuplicado(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Campos que guardam números inteiros (ids e contagens).
const _camposInteiros = {
  'id',
  'propriedade_id',
  'lote_id',
  'piquete_id',
  'mae_id',
  'saida_id',
  'entrada_id',
  'femea_id',
  'cria_id',
  'animal_id',
  'semen_id',
  'protocolo_id',
  'origem_id',
  'rodada',
  'ordem',
  'dias_parida',
  'dg_dias',
  'repasse_de',
  'insumo_id',
  'fornecedor_id',
  'ponto_id',
  'esperado',
  'contado',
  'tipo_doc',
  'conta_banco',
  'doses',
  'quantidade',
  'carencia',
  'propriedade',
};

int? _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

int _comparaNome(Object? a, Object? b) =>
    '${a ?? ''}'.toLowerCase().compareTo('${b ?? ''}'.toLowerCase());

/// Compara textos de data (ISO) como o SQLite: nulos por último.
int _comparaDataDesc(Object? a, Object? b) {
  final x = a?.toString(), y = b?.toString();
  if (x == null && y == null) return 0;
  if (x == null) return 1;
  if (y == null) return -1;
  return y.compareTo(x);
}

int _comparaId(Object? a, Object? b) => (_int(a) ?? 0).compareTo(_int(b) ?? 0);

bool _iguais(Reg? a, Reg b) {
  if (a == null || a.length != b.length) return false;
  for (final e in b.entries) {
    if (!a.containsKey(e.key) || a[e.key] != e.value) return false;
  }
  return true;
}

Reg _normalizar(Map<String, dynamic> m) {
  final r = <String, Object?>{};
  m.forEach((k, v) {
    if (_camposInteiros.contains(k) && v is num) {
      r[k] = v.toInt();
    } else if (v is Timestamp) {
      r[k] = v.toDate().toIso8601String();
    } else {
      r[k] = v;
    }
  });
  return r;
}

/// Junta gravações: atualiza a cópia em memória na hora e manda para o
/// Firestore em lotes (o Firestore aceita até 500 operações por lote).
class _Mudancas {
  /// Cada papel só grava o que as regras do Firestore deixam; o resto seria
  /// recusado na nuvem e sumiria depois de "salvo". Barra e avisa na hora.
  bool _barrado(String tabela) {
    if (Db.podeGravar(tabela)) return false;
    _recusadas.add(tabela);
    return true;
  }

  final _recusadas = <String>{};

  /// Como cada registro estava antes deste lote (null = não existia). Se uma
  /// tabela for barrada, o lote inteiro volta atrás: nunca grava pela metade
  /// (ex.: animais "Vendidos" sem a venda, contas apagadas com a venda de pé).
  final _antes = <(String, String), Reg?>{};

  void _guardar(String tabela, String id) {
    final atual = Db._dados[tabela]?[id];
    _antes.putIfAbsent((tabela, id), () => atual == null ? null : Map.of(atual));
  }

  final _ops = <(String, String, Reg?, bool)>[]; // tabela, id do doc, valores (null = apagar), mesclar

  void gravar(String tabela, Reg v) {
    if (_barrado(tabela)) return;
    final id = '${v['id']}';
    v = Db._carimbar(tabela, Db._dados[tabela]?[id], v);
    _guardar(tabela, id);
    Db._dados[tabela]?[id] = Map.of(v);
    Db._versao++;
    _ops.add((tabela, id, Map.of(v), false));
  }

  void mesclar(String tabela, Object id, Reg v) {
    if (_barrado(tabela)) return;
    final atual = Db._dados[tabela]?['$id'];
    if (atual == null) return; // registro já não existe
    v = Db._carimbar(tabela, atual, v, mesclando: true);
    _guardar(tabela, '$id');
    Db._dados[tabela]!['$id'] = {...atual, ...v};
    Db._versao++;
    _ops.add((tabela, '$id', Map.of(v), true));
  }

  /// Soma [delta] a um campo numérico. Na nuvem vai como incremento, para
  /// não perder baixas feitas em sequência ou em dois aparelhos.
  void somar(String tabela, Object id, String campo, int delta) {
    if (_barrado(tabela)) return;
    final atual = Db._dados[tabela]?['$id'];
    if (atual == null) return;
    _guardar(tabela, '$id');
    Db._dados[tabela]!['$id'] = {...atual, campo: (_int(atual[campo]) ?? 0) + delta};
    Db._versao++;
    _ops.add((tabela, '$id', {campo: FieldValue.increment(delta)}, true));
  }

  /// Acrescenta [item] à lista [campo] (ou tira, com [tirar]). Na nuvem vai
  /// como arrayUnion/arrayRemove: dois aparelhos sem sinal não apagam o item
  /// um do outro ao sincronizar.
  void lista(String tabela, Object id, String campo, Reg item, {bool tirar = false}) {
    if (_barrado(tabela)) return;
    final atual = Db._dados[tabela]?['$id'];
    if (atual == null) return;
    final carimbo = Db._carimbar(tabela, atual, const {}, mesclando: true);
    _guardar(tabela, '$id');
    final l = [for (final x in (atual[campo] as List?) ?? const []) x];
    if (tirar) {
      final i = l.indexWhere((x) => x is Map && _mesmoMapa(x, item));
      if (i >= 0) l.removeAt(i);
    } else {
      l.add(item);
    }
    Db._dados[tabela]!['$id'] = {...atual, ...carimbo, campo: l};
    Db._versao++;
    _ops.add((tabela, '$id', {...carimbo, campo: tirar ? FieldValue.arrayRemove([item]) : FieldValue.arrayUnion([item])}, true));
  }

  /// Põe e tira textos da lista [campo], criando o registro se faltar. Na nuvem
  /// também vai como arrayUnion/arrayRemove.
  void itens(String tabela, String id, String campo, {List<String> por = const [], List<String> tirar = const []}) {
    if (_barrado(tabela)) return;
    final atual = Db._dados[tabela]?[id] ?? {'id': id};
    _guardar(tabela, id);
    final l = {for (final x in (atual[campo] as List?) ?? const []) '$x'}
      ..removeAll(tirar)
      ..addAll(por);
    Db._dados[tabela]?[id] = {...atual, campo: l.toList()};
    Db._versao++;
    if (tirar.isNotEmpty) _ops.add((tabela, id, {'id': id, campo: FieldValue.arrayRemove(tirar)}, true));
    if (por.isNotEmpty) _ops.add((tabela, id, {'id': id, campo: FieldValue.arrayUnion(por)}, true));
  }

  static bool _mesmoMapa(Map a, Map b) => a.length == b.length && a.keys.every((k) => b.containsKey(k) && '${a[k]}' == '${b[k]}');

  /// Lançamentos de outra pessoa que o papel de campo tentou apagar (as
  /// regras só deixam apagar o que a própria pessoa lançou).
  bool _alheio = false;

  /// O último [enviar] foi aceito? Falso quando o papel barrou: nada mudou.
  bool foi = true;

  void apagar(String tabela, Object id) {
    if (_barrado(tabela)) return;
    final p = Db.papel.value;
    final atual = Db._dados[tabela]?['$id'];
    if (p != 'dono' && p != 'gerente' && atual != null && atual['criado_por'] != Db.autor?.uid) {
      _alheio = true;
      return;
    }
    _guardar(tabela, '$id');
    Db._dados[tabela]?.remove('$id');
    Db._versao++;
    _ops.add((tabela, '$id', null, false));
  }

  void enviar() {
    foi = _recusadas.isEmpty && !_alheio;
    if (_recusadas.isNotEmpty || _alheio) {
      // Desfaz no aparelho o que este lote já tinha mudado e não manda nada.
      for (final MapEntry(key: (t, id), value: v) in _antes.entries) {
        if (v == null) {
          Db._dados[t]?.remove(id);
          Db._versao++;
        } else {
          Db._dados[t]?[id] = v;
          Db._versao++;
        }
      }
      _ops.clear();
    }
    _antes.clear();
    final g = Db._gravando;
    if (g != null) {
      for (final (t, id, _, _) in _ops) {
        g.add((t, id));
      }
    }
    const porLote = 450;
    for (var i = 0; i < _ops.length; i += porLote) {
      final b = Db._banco.batch();
      for (final (t, id, v, merge) in _ops.skip(i).take(porLote)) {
        final ref = Db._col(t).doc(id);
        if (v == null) {
          b.delete(ref);
        } else {
          b.set(ref, v, SetOptions(merge: merge));
        }
      }
      // Sem await de propósito: sem sinal, o Future só termina quando a nuvem
      // confirmar. O dado já está gravado no aparelho.
      b.commit().catchError((Object e) {
        debugPrint('Eito: falha ao gravar: $e');
        // A nuvem recusou (o dado volta ao que era na próxima sincronização): avisa.
        if ('$e'.contains('permission-denied')) {
          Db.recusado.value = 'A nuvem não aceitou um lançamento (permissão do seu papel). Ele foi desfeito.';
        }
      });
    }
    _ops.clear();
    if (_recusadas.isNotEmpty) {
      final nomes = {for (final t in _recusadas) _nomeTabela[t] ?? t}.join(', ');
      Db.recusado.value = 'Seu papel na equipe não pode lançar $nomes. Nada foi gravado. Peça ao dono ou ao gerente.';
      _recusadas.clear();
    } else if (_alheio) {
      Db.recusado.value = 'Seu papel na equipe só apaga o que você mesmo lançou. Nada foi apagado. Peça ao dono ou ao gerente.';
    }
    _alheio = false;
    Db._avisar();
  }
}

class Db {
  Db._();

  /// Ordem respeita as ligações (pais antes dos filhos).
  static const tabelas = [
    'propriedades',
    'lotes',
    'piquetes',
    'pastagens',
    'pontos',
    'ocorrencias',
    'contagens',
    'saidas',
    'entradas',
    'semens',
    'protocolos',
    'estacoes',
    'custos',
    'chuvas',
    'insumos',
    'precos_insumo',
    'formulas',
    'batidas',
    'contatos',
    'dividas',
    'contas',
    'cotacoes',
    'estoque',
    'dietas',
    'confinamentos',
    'cocho',
    'tarefas',
    'abates',
    'maquinas',
    'manutencoes',
    'funcionarios',
    'pagamentos_func',
    'volumosos',
    'contratos',
    'escalas',
    'travas',
    'diario',
    'seguros',
    'animais',
    'reproducoes',
    'sanidade',
    'pesagens',
    'escores',
    'ordenhas',
    'pesagens_avulsas',
    'exames_androl',
    'config_fin',
    'config',
  ];

  /// Dono dos dados abertos (o próprio usuário ou quem o pôs na equipe).
  static String? _uid;

  /// Uid do dono da fazenda aberta.
  static String? get dono => _uid;

  /// Papel de quem está usando: 'dono', 'gerente', 'peao', 'veterinario', 'zootecnista' ou 'contador'.
  static final papel = ValueNotifier<String>('dono');
  static bool get ehDono => papel.value == 'dono';
  static bool get ehPeao => papel.value == 'peao';
  static bool get ehVeterinario => papel.value == 'veterinario';
  static bool get ehZootecnista => papel.value == 'zootecnista';
  static bool get ehContador => papel.value == 'contador';

  /// Plano da fazenda (nome vindo de contas/{dono}); vazio = tudo liberado.
  static final planoDaFazenda = ValueNotifier<String?>(null);

  /// Se o papel de quem usa pode gravar na [tabela] (como nas regras do Firestore).
  static bool podeGravar(String tabela) {
    final p = papel.value;
    if (p == 'dono' || p == 'gerente') return true;
    return tabelasPorPapel[p]?.contains(tabela) ?? false;
  }

  /// Registros que este aparelho mudou desde [comecarRegistro] (o que veio da
  /// nuvem, lançado por outras pessoas, não entra). Usado pelo "Desfazer".
  static Set<(String, String)>? _gravando;

  static Set<(String, String)> comecarRegistro() => _gravando = <(String, String)>{};

  /// Foto rasa de todas as tabelas, para o "Desfazer" de um lançamento: os
  /// registros nunca são mudados no lugar (cada mudança troca o mapa inteiro),
  /// então guardar as referências basta.
  static Map<String, Map<String, Reg>> fotoRasa() => {for (final e in _dados.entries) e.key: Map.of(e.value)};

  static void pararRegistro(Set<(String, String)> r) {
    if (identical(_gravando, r)) _gravando = null;
  }

  /// Último lançamento barrado pelo papel (a tela mostra o aviso).
  static final recusado = ValueNotifier<String?>(null);

  /// Peão, veterinário e zootecnista: não veem o financeiro nem os cadastros da fazenda.
  static bool get ehCampo => ehPeao || ehVeterinario || ehZootecnista;

  /// Quem está lançando. Vai gravado em cada registro (quem lançou o quê).
  static ({String uid, String nome})? autor;

  /// Tabelas que o peão e o veterinário não leem (financeiro). As regras do Firestore bloqueiam.
  static const tabelasSemPeao = {'contas', 'dividas', 'custos', 'funcionarios', 'pagamentos_func', 'contratos', 'config_fin', 'seguros'};

  /// Marca quem lançou (registro novo) ou quem alterou (registro existente).
  static Reg _carimbar(String tabela, Reg? atual, Reg v, {bool mesclando = false}) {
    final a = autor;
    if (a == null || tabela == 'config' || tabela == 'config_fin') return v;
    final agora = DateTime.now().toIso8601String();
    if (atual == null && !mesclando) {
      return {...v, 'criado_por': a.uid, 'criado_nome': a.nome, 'criado_em': agora};
    }
    return {
      ...v,
      if (!mesclando && atual?['criado_por'] != null) ...{
        'criado_por': atual!['criado_por'],
        'criado_nome': atual['criado_nome'],
        'criado_em': atual['criado_em'],
      },
      'alterado_por': a.uid,
      'alterado_nome': a.nome,
      'alterado_em': agora,
    };
  }
  static final List<StreamSubscription<QuerySnapshot<Map<String, dynamic>>>> _subs = [];
  static final Map<String, Map<String, Reg>> _dados = {};
  static final Map<String, Set<String>> _pendentesPorTabela = {};

  /// Incrementado a cada mudança; as telas escutam para se atualizar.
  static final changes = ValueNotifier<int>(0);

  /// Quantos lançamentos foram gravados no aparelho e ainda não chegaram à nuvem.
  static final pendentes = ValueNotifier<int>(0);

  /// Os lançamentos que esperam a internet: tabela e registro. O animal que
  /// mudou junto com o próprio lançamento (a pesagem dele, por exemplo) não
  /// conta de novo: para quem lançou, foi um só.
  static List<(String, Reg)> esperando() {
    final todos = [
      for (final MapEntry(key: t, value: ids) in _pendentesPorTabela.entries)
        for (final id in ids) (t, _dados[t]?[id] ?? <String, Object?>{'id': id}),
    ];
    final comLancamento = {
      for (final (t, r) in todos)
        if (t != 'animais') ...[r['animal_id'], r['femea_id']],
    }..remove(null);
    return [
      for (final (t, r) in todos)
        if (t != 'animais' || !comLancamento.contains(r['id'])) (t, r),
    ];
  }

  /// O Firestore falso dos testes não tem fila de envio: diz aqui o que espera.
  @visibleForTesting
  static void marcarEsperando(Map<String, Set<String>> porTabela) {
    _pendentesPorTabela
      ..clear()
      ..addAll(porTabela);
    pendentes.value = esperando().length;
  }

  /// Propriedade (fazenda) selecionada. Todas as telas mostram só os dados dela.
  static final prop = ValueNotifier<Reg?>(null);
  /// Id da propriedade aberta (-1 se ninguém estiver logado).
  static int get pid => _int(prop.value?['id']) ?? -1;

  static bool _avisoAgendado = false;
  static void _avisar() {
    if (_avisoAgendado) return;
    _avisoAgendado = true;
    scheduleMicrotask(() {
      _avisoAgendado = false;
      changes.value++;
    });
  }

  /// Banco usado nos testes (um Firestore falso); no app fica nulo.
  @visibleForTesting
  static FirebaseFirestore? bancoTeste;
  static FirebaseFirestore get _banco => bancoTeste ?? FirebaseFirestore.instance;

  /// Firestore em uso (o falso nos testes). Para o que fica fora das tabelas, como a equipe.
  static FirebaseFirestore get banco => _banco;

  static CollectionReference<Map<String, dynamic>> _col(String t) =>
      _banco.collection('usuarios').doc(_uid).collection(t);

  // ---------- Identificadores ----------

  static int _ultimoId = 0;
  static final _rnd = Random();

  /// Id numérico único entre aparelhos: milissegundos × 1000 + sorteio.
  /// Fica abaixo de 2^53, o maior inteiro exato no navegador.
  static int novoId() {
    var id = DateTime.now().millisecondsSinceEpoch * 1000 + _rnd.nextInt(1000);
    if (id <= _ultimoId) id = _ultimoId + 1;
    _ultimoId = id;
    return id;
  }

  // ---------- Início e fim da sessão ----------

  /// Liga a escuta das tabelas do usuário e carrega a propriedade selecionada.
  /// [dono] e [papel] vêm da equipe; [nome] marca os lançamentos.
  static Future<void> iniciar(String uid, {String? dono, String papel = 'dono', String? nome, List<int>? fazendas}) async {
    await encerrar();
    _uid = dono ?? uid;
    Db.papel.value = papel;
    fazendasLiberadas = papel == 'dono' || fazendas == null || fazendas.isEmpty ? null : fazendas.toSet();
    if (nome != null) autor = (uid: uid, nome: nome);
    final prontos = <Future<void>>[];
    for (final t in tabelas) {
      _dados[t] = {};
      _versao++;
      if (ehCampo && tabelasSemPeao.contains(t)) continue;
      final pronto = Completer<void>();
      _subs.add(_col(t).snapshots(includeMetadataChanges: true).listen(
        (s) {
          if (t == 'propriedades' && !s.metadata.isFromCache) _propsDaNuvem = true;
          _receber(t, s);
          // Num aparelho novo, a primeira resposta vem do cache vazio. Para as
          // propriedades, espera a nuvem antes de concluir que não há nenhuma.
          final podeSeguir = t != 'propriedades' || !s.metadata.isFromCache || s.docs.isNotEmpty;
          if (podeSeguir && !pronto.isCompleted) pronto.complete();
        },
        onError: (Object e) {
          debugPrint('Eito: erro ao ler $t: $e');
          if (!pronto.isCompleted) pronto.complete();
        },
      ));
      prontos.add(pronto.future);
    }
    await Future.wait(prontos).timeout(const Duration(seconds: 15), onTimeout: () => const <void>[]);
    await _carregarPropriedade();
    _moverConfigFinanceira();
    _avisar();
  }

  /// Leva o LCDPR, o patrimônio e o negócio de config para config_fin
  /// (contas antigas). Só quem lê o financeiro faz a mudança.
  static void _moverConfigFinanceira() {
    // O contador não pode apagar o que não lançou (regras): fica para o dono ou o gerente.
    if (!podeApagarConfig) return;
    final m = _Mudancas();
    var mudou = false;
    for (final chave in configFinanceira) {
      final velho = _reg('config', chave);
      if (velho == null) continue;
      if (_reg('config_fin', chave) == null) m.gravar('config_fin', {...velho, 'id': chave});
      m.apagar('config', chave);
      mudou = true;
    }
    if (mudou) m.enviar();
  }

  static bool get podeApagarConfig => ehDono || papel.value == 'gerente';

  /// Lê um ajuste financeiro (config_fin), caindo no config antigo se ainda não mudou.
  static Reg? configFin(String chave) => registro('config_fin', chave) ?? registro('config', chave);

  static Future<void> encerrar() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    _dados.clear();
    _versao++;
    _fotos.clear();
    _pendentesPorTabela.clear();
    pendentes.value = 0;
    prop.value = null;
    _uid = null;
    _propsDaNuvem = false;
    papel.value = 'dono';
    planoDaFazenda.value = null;
    autor = null;
  }

  static void _receber(String t, QuerySnapshot<Map<String, dynamic>> s) {
    final mapa = _dados[t];
    if (mapa == null) return;
    var mudou = false;
    for (final c in s.docChanges) {
      final id = c.doc.id;
      if (c.type == DocumentChangeType.removed) {
        if (mapa.remove(id) != null) mudou = true;
        _versao++;
      } else {
        final novo = _normalizar(c.doc.data() ?? const {});
        if (!_iguais(mapa[id], novo)) {
          mapa[id] = novo;
          mudou = true;
          _versao++;
        }
      }
    }
    _pendentesPorTabela[t] = {for (final d in s.docs) if (d.metadata.hasPendingWrites) d.id};
    final total = esperando().length;
    if (pendentes.value != total) pendentes.value = total;
    if (mudou) {
      if (t == 'propriedades') _atualizarProp();
      _avisar();
    }
  }

  /// Outro aparelho mudou ou apagou a propriedade aberta.
  static void _atualizarProp() {
    final atual = prop.value;
    if (atual == null) return;
    final r = _reg('propriedades', atual['id']);
    if (r != null) {
      if (!_iguais(atual, r)) prop.value = Map.of(r);
      return;
    }
    final outras = _todos('propriedades')..sort((a, b) => _comparaNome(a['nome'], b['nome']));
    if (outras.isNotEmpty) {
      prop.value = Map.of(outras.first);
    } else {
      _carregarPropriedade(); // sem nenhuma: o dono ganha uma nova; a equipe fica sem
    }
  }

  /// A nuvem já respondeu sobre as propriedades (não é só o cache do aparelho).
  static bool _propsDaNuvem = false;

  static Future<void> _carregarPropriedade() async {
    var props = _todos('propriedades');
    if (props.isEmpty) {
      prop.value = null;
      if (!ehDono) return; // a equipe não cria propriedade no lugar do dono
      // Sinal fraco: sem a resposta da nuvem, "nenhuma propriedade" pode ser só
      // demora. Não cria uma propriedade vazia; a tela oferece tentar de novo.
      if (!_propsDaNuvem) return;
      await inserir('propriedades', {'nome': 'Minha propriedade'});
      props = _todos('propriedades');
    }
    props.sort((a, b) => _comparaNome(a['nome'], b['nome']));
    final salvo = _int(_reg('config', 'app')?['propriedade']);
    prop.value = Map.of(props.firstWhere((x) => _int(x['id']) == salvo, orElse: () => props.first));
  }

  static Future<void> selecionarPropriedade(int id) async {
    final r = _reg('propriedades', id);
    if (r == null) return;
    prop.value = Map.of(r);
    if (!ehDono) return; // a escolha do dono fica guardada só para ele
    final m = _Mudancas();
    if (_reg('config', 'app') == null) {
      _dados['config']?['app'] = {'propriedade': id};
      _versao++;
      m._ops.add(('config', 'app', {'propriedade': id}, true));
    } else {
      m.mesclar('config', 'app', {'propriedade': id});
    }
    m.enviar();
  }

  // ---------- Acesso direto (somente leitura) ----------

  static List<Reg> _todos(String t) => t == 'propriedades' && fazendasLiberadas != null
      ? [for (final p in _dados[t]?.values ?? const <Reg>[]) if (fazendasLiberadas!.contains(_int(p['id']))) p]
      : [...?_dados[t]?.values];

  /// Pessoa da equipe que o dono limitou a algumas fazendas: só elas aparecem
  /// (escolha de fazenda, relatórios e saldos). null = todas.
  static Set<int>? fazendasLiberadas;

  /// Muda a cada alteração nos dados deste aparelho (gravação ou o que veio da
  /// nuvem). Os índices abaixo se refazem quando ela muda.
  static int _versao = 0;

  /// Para guardar contas pesadas enquanto os dados não mudam.
  static int get versao => _versao;
  static int _versaoIndice = -1;
  static Map<int, List<Reg>> _servicosPorFemea = {};
  static Map<int, List<Reg>> _filhosPorMae = {};

  static void _conferirIndices() {
    if (_versaoIndice == _versao) return;
    final s = <int, List<Reg>>{};
    for (final r in _dados['reproducoes']?.values ?? const <Reg>[]) {
      final f = _int(r['femea_id']);
      if (f != null) s.putIfAbsent(f, () => []).add(r);
    }
    final m = <int, List<Reg>>{};
    for (final a in _dados['animais']?.values ?? const <Reg>[]) {
      final mae = _int(a['mae_id']);
      if (mae != null) m.putIfAbsent(mae, () => []).add(a);
    }
    _servicosPorFemea = s;
    _filhosPorMae = m;
    _versaoIndice = _versao;
  }

  /// Serviços (reproducoes) da fêmea, sem percorrer a tabela inteira a cada vaca.
  /// Não altere os mapas.
  static List<Reg> servicosDaFemea(Object? femeaId) {
    final id = _int(femeaId);
    if (id == null) return const [];
    _conferirIndices();
    return [...?_servicosPorFemea[id]];
  }

  /// Animais com esta mãe (mae_id). Não altere os mapas.
  static List<Reg> filhosDe(Object? maeId) {
    final id = _int(maeId);
    if (id == null) return const [];
    _conferirIndices();
    return [...?_filhosPorMae[id]];
  }
  static Reg? _reg(String t, Object? id) => id == null ? null : _dados[t]?['$id'];

  /// Todos os registros de uma tabela (todas as propriedades). Não altere os mapas.
  static List<Reg> registros(String tabela) => _todos(tabela);

  /// Um registro pelo id, ou null.
  static Reg? registro(String tabela, Object? id) {
    final r = _reg(tabela, id);
    return r == null ? null : Map.of(r);
  }

  /// Animais desta propriedade (todos os status).
  static Iterable<Reg> _animaisDaProp([int? propriedadeId]) {
    final p = propriedadeId ?? pid;
    return _todos('animais').where((a) => _int(a['propriedade_id']) == p);
  }

  static Set<int> _idsAnimaisDaProp() => {for (final a in _animaisDaProp()) _int(a['id'])!};

  // ---------- Genéricos ----------

  static Future<int> inserir(String tabela, Reg valores) async {
    final id = _int(valores['id']) ?? novoId();
    final v = <String, Object?>{...valores, 'id': id};
    if (tabela == 'animais') _checarAnimal(v);
    (_Mudancas()..gravar(tabela, v)).enviar();
    return id;
  }

  /// Acrescenta ou tira um item de uma lista do registro (ver [_Mudancas.lista]).
  static Future<void> lista(String tabela, int id, String campo, Reg item, {bool tirar = false}) async {
    if (_reg(tabela, id) == null) return;
    (_Mudancas()..lista(tabela, id, campo, item, tirar: tirar)).enviar();
  }

  /// Soma [delta] a um campo numérico (na nuvem vai como incremento).
  static Future<void> somarCampo(String tabela, int id, String campo, int delta) async {
    if (_reg(tabela, id) == null) return;
    (_Mudancas()..somar(tabela, id, campo, delta)).enviar();
  }

  static Future<void> atualizar(String tabela, int id, Reg valores) async {
    final atual = _reg(tabela, id);
    if (atual == null) return;
    if (tabela == 'animais') _checarAnimal({...atual, ...valores, 'id': id});
    (_Mudancas()..mesclar(tabela, id, valores)).enviar();
  }

  /// Passa para [novo] tudo o que [antigo] lançou (login de peão refeito).
  /// Assim o login novo continua podendo apagar o que lançou.
  static void transferirAutoria(String antigo, String novo, String nome) {
    final m = _Mudancas();
    for (final t in tabelas) {
      for (final r in _todos(t).where((r) => r['criado_por'] == antigo).toList()) {
        m.mesclar(t, r['id']!, {'criado_por': novo, 'criado_nome': nome});
      }
    }
    // As tarefas atribuídas ao login antigo passam para o novo (senão somem da lista do peão).
    for (final r in _todos('tarefas').where((r) => r['responsavel'] == antigo).toList()) {
      m.mesclar('tarefas', r['id']!, {'responsavel': novo});
    }
    m.enviar();
  }

  /// Exclui e aplica as mesmas regras do banco antigo (apaga os registros
  /// dependentes ou limpa a ligação).
  static Future<void> excluir(String tabela, int id, {bool lixeira = true}) async {
    final m = _Mudancas();
    final apagado = _reg(tabela, id);
    _apagarCascata(m, tabela, id);
    final antes = Map.of(m._antes);
    m.enviar();
    if (!m.foi) return;
    if (lixeira && apagado != null && aoExcluir != null) {
      aoExcluir!(tabela, apagado, antes);
    } else {
      apagarFotosDe(antes.keys); // sem Lixeira, a foto não tem para onde voltar
    }
  }

  /// Avisado a cada exclusão com o registro apagado e como estava tudo o que
  /// a exclusão mexeu (a Lixeira guarda para poder voltar).
  static void Function(String tabela, Reg apagado, Map<(String, String), Reg?> antes)? aoExcluir;

  static void _apagarCascata(_Mudancas m, String t, int id) {
    switch (t) {
      case 'propriedades':
        for (final l in _todos('lotes').where((x) => _int(x['propriedade_id']) == id)) {
          _apagarCascata(m, 'lotes', _int(l['id'])!);
        }
        for (final p in _todos('piquetes').where((x) => _int(x['propriedade_id']) == id)) {
          _apagarCascata(m, 'piquetes', _int(p['id'])!);
        }
        for (final a in _todos('animais').where((x) => _int(x['propriedade_id']) == id)) {
          _apagarCascata(m, 'animais', _int(a['id'])!);
        }
        for (final s in _todos('saidas').where((x) => _int(x['propriedade_id']) == id)) {
          _apagarCascata(m, 'saidas', _int(s['id'])!);
        }
        for (final e in _todos('entradas').where((x) => _int(x['propriedade_id']) == id)) {
          m.apagar('entradas', e['id']!);
        }
        // Manutenções e pagamentos vão com a máquina e o funcionário.
        final maqs = {for (final x in _todos('maquinas')) if (_int(x['propriedade_id']) == id) _int(x['id'])};
        final funcs = {for (final x in _todos('funcionarios')) if (_int(x['propriedade_id']) == id) _int(x['id'])};
        for (final t in ['protocolos', 'estacoes', 'custos', 'chuvas', 'insumos', 'precos_insumo', 'batidas', 'formulas', 'dividas', 'estoque', 'dietas', 'confinamentos', 'cocho', 'pontos', 'contagens', 'contas', 'tarefas', 'contatos', 'pesagens_avulsas',
          'abates', 'volumosos', 'contratos', 'maquinas', 'funcionarios', 'escalas', 'travas', 'diario', 'seguros']) {
          for (final p in _todos(t).where((x) => _int(x['propriedade_id']) == id)) {
            m.apagar(t, p['id']!);
          }
        }
        for (final x in _todos('manutencoes')) {
          if (_int(x['propriedade_id']) == id || maqs.contains(_int(x['maquina_id']))) m.apagar('manutencoes', x['id']!);
        }
        for (final x in _todos('pagamentos_func')) {
          if (_int(x['propriedade_id']) == id || funcs.contains(_int(x['funcionario_id']))) m.apagar('pagamentos_func', x['id']!);
        }
        for (final s in _todos('semens').where((x) => _int(x['propriedade_id']) == id)) {
          m.apagar('semens', s['id']!);
        }
        for (final o in _todos('ocorrencias').where((x) => _int(x['propriedade_id']) == id)) {
          _apagarCascata(m, 'ocorrencias', _int(o['id'])!);
        }
      case 'lotes':
        for (final a in _todos('animais').where((x) => _int(x['lote_id']) == id)) {
          m.mesclar('animais', a['id']!, {'lote_id': null});
        }
        for (final c in _todos('custos').where((x) => _int(x['lote_id']) == id)) {
          m.mesclar('custos', c['id']!, {'lote_id': null});
        }
        for (final d in _todos('dietas').where((x) => _int(x['lote_id']) == id)) {
          m.apagar('dietas', d['id']!);
        }
        for (final c in _todos('confinamentos').where((x) => _int(x['lote_id']) == id)) {
          m.mesclar('confinamentos', c['id']!, {'lote_id': null});
        }
      case 'confinamentos':
        // O ciclo some com as leituras; os custos do trato ficam (foram gastos de verdade).
        for (final r in _todos('cocho').where((x) => _int(x['confinamento_id']) == id)) {
          m.apagar('cocho', r['id']!);
        }
      case 'cocho':
        // Leitura apagada: o custo do trato sai e o estoque volta.
        // Pelo id, sem depender da memória: o zootecnista não baixa os custos
        // e, sem isso, cada correção do trato deixava o custo e a baixa em dobro.
        final custo = _int(_reg('cocho', id)?['custo_id']);
        if (custo != null) _apagarCascata(m, 'custos', custo);
      case 'custos':
        // Batida ou trato apagado: o que saiu do estoque volta.
        for (final e in _todos('estoque').where((x) => '${x['grupo']}' == '$id')) {
          m.apagar('estoque', e['id']!);
        }
        for (final b in _todos('batidas').where((x) => _int(x['custo_id']) == id)) {
          m.apagar('batidas', b['id']!);
        }
      case 'contas':
        // Pagamento apagado: os vales descontados nele voltam a ficar abertos.
        for (final v in _todos('contas').toList()) {
          final d = [for (final x in (v['descontos'] as List?) ?? const []) if (x is Map) x];
          final resto = [for (final x in d) if (_int(x['conta']) != id) x];
          if (resto.length == d.length && (d.isNotEmpty || _int(v['descontado_em']) != id)) continue;
          m.mesclar('contas', v['id']!, {
            'descontos': resto.isEmpty ? null : resto,
            'vale_descontado': false,
            'descontado_em': resto.isEmpty ? null : resto.last['conta'],
          });
        }
      case 'sanidade':
        // Só deste animal: a dose dele volta para o estoque.
        final grupo = '${_reg('sanidade', id)?['grupo'] ?? ''}';
        final baixa = grupo.isEmpty ? null : _todos('estoque').where((x) => '${x['grupo']}' == grupo).firstOrNull;
        if (baixa != null && baixa['qtd'] is num) {
          final n = _int(baixa['animais']) ??
              int.tryParse(RegExp(r'(\d+) animal').firstMatch('${baixa['motivo'] ?? ''}')?.group(1) ?? '') ??
              1;
          if (n <= 1) {
            m.apagar('estoque', baixa['id']!);
          } else {
            m.mesclar('estoque', baixa['id']!, {
              'qtd': (baixa['qtd'] as num) * (n - 1) / n,
              'animais': n - 1,
              'motivo': 'Sanidade · ${n - 1} animal(is)',
            });
          }
        }
      case 'insumos':
        for (final p in _todos('precos_insumo').where((x) => _int(x['insumo_id']) == id)) {
          m.apagar('precos_insumo', p['id']!);
        }
        for (final e in _todos('estoque').where((x) => _int(x['insumo_id']) == id)) {
          m.apagar('estoque', e['id']!);
        }
        for (final d in _todos('dietas').where((x) => _int(x['insumo_id']) == id)) {
          m.apagar('dietas', d['id']!);
        }
      case 'formulas':
        for (final d in _todos('dietas').where((x) => _int(x['formula_id']) == id)) {
          m.apagar('dietas', d['id']!);
        }
      case 'piquetes':
        for (final p in _todos('pastagens').where((x) => _int(x['piquete_id']) == id)) {
          m.apagar('pastagens', p['id']!);
        }
        for (final c in _todos('contagens').where((x) => _int(x['piquete_id']) == id)) {
          m.apagar('contagens', c['id']!);
        }
        for (final d in _todos('dietas').where((x) => _int(x['piquete_id']) == id)) {
          m.apagar('dietas', d['id']!);
        }
        for (final o in _todos('ocorrencias').where((x) => _int(x['piquete_id']) == id)) {
          m.mesclar('ocorrencias', o['id']!, {'piquete_id': null});
        }
        for (final a in _todos('animais').where((x) => _int(x['piquete_id']) == id)) {
          m.mesclar('animais', a['id']!, {'piquete_id': null});
        }
      case 'pontos':
        for (final o in _todos('ocorrencias').where((x) => _int(x['ponto_id']) == id)) {
          m.mesclar('ocorrencias', o['id']!, {'ponto_id': null});
        }
      case 'saidas':
        for (final a in _todos('animais').where((x) => _int(x['saida_id']) == id)) {
          m.mesclar('animais', a['id']!, {'saida_id': null});
        }
      case 'entradas':
        for (final a in _todos('animais').where((x) => _int(x['entrada_id']) == id)) {
          m.mesclar('animais', a['id']!, {'entrada_id': null});
        }
      case 'semens':
        for (final r in _todos('reproducoes').where((x) => _int(x['semen_id']) == id)) {
          m.mesclar('reproducoes', r['id']!, {'semen_id': null});
        }
      case 'reproducoes':
        // Lançamento apagado (ex.: vaca errada): a dose volta para o estoque.
        // Só se a dose saiu do estoque (a IA importada da planilha não baixou).
        final rep = _reg('reproducoes', id);
        final semen = _reg('semens', rep?['semen_id']);
        if (semen != null && rep?['dose_baixada'] != false) m.somar('semens', semen['id']!, 'doses', 1);
        // O serviço anterior que esta IA fechou sozinha volta a esperar o diagnóstico.
        if (rep != null) {
          for (final x in _todos('reproducoes').where((x) =>
              _int(x['femea_id']) == _int(rep['femea_id']) && x['vazia_por'] == 'reinseminacao' &&
              '${x['data_diagnostico']}'.startsWith('${rep['data']}'.length >= 10 ? '${rep['data']}'.substring(0, 10) : '~') &&
              '${x['id']}' != '$id')) {
            m.mesclar('reproducoes', x['id']!, {'diagnostico': 'Pendente', 'data_diagnostico': null, 'vazia_por': null});
          }
        }
      case 'animais':
        for (final r in _todos('reproducoes').where((x) => _int(x['femea_id']) == id)) {
          m.apagar('reproducoes', r['id']!);
        }
        for (final r in _todos('reproducoes').where((x) => _int(x['cria_id']) == id)) {
          m.mesclar('reproducoes', r['id']!, {'cria_id': null});
        }
        for (final tab in ['sanidade', 'pesagens', 'escores', 'ordenhas', 'exames_androl']) {
          for (final r in _todos(tab).where((x) => _int(x['animal_id']) == id)) {
            m.apagar(tab, r['id']!);
          }
        }
        for (final f in _todos('animais').where((x) => _int(x['mae_id']) == id)) {
          m.mesclar('animais', f['id']!, {'mae_id': null});
        }
    }
    m.apagar(t, id);
  }

  /// Brinco repetido entre os animais ativos da mesma propriedade, ou brinco
  /// eletrônico repetido em qualquer animal ativo.
  static void _checarAnimal(Reg v) {
    if ((v['status'] ?? 'Ativo') != 'Ativo') return;
    final id = _int(v['id']);
    final brinco = '${v['brinco'] ?? ''}'.trim().toLowerCase();
    final rfid = '${v['rfid'] ?? ''}'.trim();
    final sisbov = '${v['sisbov'] ?? ''}'.trim();
    final propId = _int(v['propriedade_id']);
    // "01" e "1" são o mesmo brinco para a busca e o bastão. Quem já tinha os
    // dois cadastrados continua podendo editar: só vale para brinco novo.
    final codigo = codigoBrinco(brinco);
    final antes = _reg('animais', id);
    final novo = antes == null || codigoBrinco('${antes['brinco'] ?? ''}') != codigo;
    for (final a in _todos('animais')) {
      if (_int(a['id']) == id || a['status'] != 'Ativo') continue;
      if (brinco.isNotEmpty &&
          _int(a['propriedade_id']) == propId &&
          '${a['brinco'] ?? ''}'.trim().toLowerCase() == brinco) {
        throw RegistroDuplicado('Já existe um animal ativo com o brinco ${v['brinco']} nesta propriedade.');
      }
      if (novo && codigo.isNotEmpty && _int(a['propriedade_id']) == propId && codigoBrinco('${a['brinco'] ?? ''}') == codigo) {
        throw RegistroDuplicado('O brinco ${v['brinco']} é igual ao ${a['brinco']}, que já está nesta propriedade. Use outro número.');
      }
      if (rfid.isNotEmpty && '${a['rfid'] ?? ''}'.trim() == rfid) {
        throw RegistroDuplicado('Esse brinco eletrônico já é do animal ${a['brinco']}.');
      }
      if (sisbov.isNotEmpty && '${a['sisbov'] ?? ''}'.trim() == sisbov) {
        throw RegistroDuplicado('Esse número oficial (SISBOV) já é do animal ${a['brinco']}.');
      }
      // Número oficial (PNIB) é o mesmo código do chip: não pode ser o eletrônico de outro animal.
      if (sisbov.isNotEmpty && '${a['rfid'] ?? ''}'.trim() == sisbov) {
        throw RegistroDuplicado('Esse número oficial já é o brinco eletrônico do animal ${a['brinco']}.');
      }
      if (rfid.isNotEmpty && '${a['sisbov'] ?? ''}'.trim() == rfid) {
        throw RegistroDuplicado('Esse brinco eletrônico já é o número oficial do animal ${a['brinco']}.');
      }
    }
  }

  // ---------- Propriedades ----------

  static Future<List<Reg>> propriedades() async {
    final qtd = <int, int>{};
    for (final a in _todos('animais')) {
      if (a['status'] != 'Ativo') continue;
      final p = _int(a['propriedade_id']);
      if (p != null) qtd[p] = (qtd[p] ?? 0) + 1;
    }
    return [
      for (final p in _todos('propriedades')) {...p, 'qtd': qtd[_int(p['id'])] ?? 0},
    ]..sort((a, b) => _comparaNome(a['nome'], b['nome']));
  }

  static Future<void> salvarPropriedade(Reg v, {int? id}) async {
    if (id == null) {
      final novo = await inserir('propriedades', v);
      await selecionarPropriedade(novo);
    } else {
      await atualizar('propriedades', id, v);
      if (id == pid) prop.value = Map.of(_reg('propriedades', id)!);
    }
  }

  static Future<void> excluirPropriedade(int id) async {
    await excluir('propriedades', id);
    if (_int(prop.value?['id']) == id) {
      await _carregarPropriedade();
      _avisar();
    }
  }

  // ---------- Animais ----------

  static const ordens = {'Nascimento': 'nascimento', 'Número': 'numero', 'Nome': 'nome'};

  /// Última pesagem de cada animal (por data e, no empate, pela mais recente).
  static Map<int, Reg> _ultimasPesagens() {
    final r = <int, Reg>{};
    for (final p in _todos('pesagens')) {
      final a = _int(p['animal_id']);
      if (a == null) continue;
      final atual = r[a];
      if (atual == null) {
        r[a] = p;
        continue;
      }
      final c = '${p['data']}'.compareTo('${atual['data']}');
      if (c > 0 || (c == 0 && _comparaId(p['id'], atual['id']) > 0)) r[a] = p;
    }
    return r;
  }

  static Reg _completo(Reg a, Map<int, Reg> ultimas) {
    final mae = _reg('animais', a['mae_id']);
    return {
      ...a,
      'mae_brinco': mae?['brinco'],
      'mae_nome': mae?['nome'],
      'lote_nome': _reg('lotes', a['lote_id'])?['nome'],
      'piquete_nome': _reg('piquetes', a['piquete_id'])?['nome'],
      'ultimo_peso': ultimas[_int(a['id'])]?['peso'],
    };
  }

  static Future<List<Reg>> animais({
    String busca = '',
    String? sexo,
    bool soAtivos = false,
    int? loteId,
    int? piqueteId,
    bool semLote = false,
    String ordem = 'numero',
  }) async {
    final ultimas = _ultimasPesagens();
    final b = busca.trim().toLowerCase();
    final lista = <Reg>[];
    for (final a0 in _animaisDaProp()) {
      if (sexo != null && a0['sexo'] != sexo) continue;
      if (soAtivos && a0['status'] != 'Ativo') continue;
      if (loteId != null && _int(a0['lote_id']) != loteId) continue;
      if (piqueteId != null && _int(a0['piquete_id']) != piqueteId) continue;
      if (semLote && a0['lote_id'] != null) continue;
      final a = _completo(a0, ultimas);
      if (b.isNotEmpty) {
        final alvo = [a['brinco'], a['nome'], a['lote_nome'], a['raca'], a['rfid'], a['sisbov'], ..._brincosAntigos(a)]
            .map((x) => '${x ?? ''}'.toLowerCase());
        if (!alvo.any((x) => x.contains(b)) && !_brincosAntigos(a).any((x) => codigoBrinco(x) == codigoBrinco(b))) continue;
      }
      lista.add(a);
    }
    int porOrdem(Reg x, Reg y) {
      switch (ordem) {
        case 'nascimento':
          return _comparaDataDesc(x['nascimento'], y['nascimento']);
        case 'nome':
          String chave(Reg r) {
            final n = '${r['nome'] ?? ''}';
            return (n.isEmpty ? '${r['brinco'] ?? ''}' : n).toLowerCase();
          }
          return chave(x).compareTo(chave(y));
        default:
          return compararBrinco(x['brinco'], y['brinco']);
      }
    }

    lista.sort((x, y) {
      final ax = x['status'] == 'Ativo' ? 0 : 1, ay = y['status'] == 'Ativo' ? 0 : 1;
      return ax != ay ? ax.compareTo(ay) : porOrdem(x, y);
    });
    return lista;
  }

  static Future<Reg?> animal(int id) async {
    final a = _reg('animais', id);
    return a == null ? null : _completo(a, _ultimasPesagens());
  }

  static Future<List<Reg>> filhos(int maeId) async => [
        for (final a in _todos('animais'))
          if (_int(a['mae_id']) == maeId) Map.of(a),
      ]..sort((x, y) => _comparaDataDesc(x['nascimento'], y['nascimento']));

  /// Busca pelo brinco eletrônico (RFID), pelo número oficial (SISBOV) ou pelo brinco visual.
  /// Procura primeiro na propriedade aberta (ativos, depois os demais) e só então nas outras.
  /// Com [soDestaFazenda], não devolve animal de outra propriedade (lançamentos de campo).
  static Future<Reg?> buscarPorCodigo(String codigo, {bool soDestaFazenda = false}) async {
    final c = codigo.trim().toLowerCase();
    if (c.isEmpty) return null;
    final k = codigoBrinco(c);
    bool bate(Reg a) =>
        '${a['rfid'] ?? ''}'.trim().toLowerCase() == c ||
        '${a['sisbov'] ?? ''}'.trim().toLowerCase() == c ||
        codigoBrinco('${a['brinco'] ?? ''}') == k;
    var todos = _todos('animais').where(bate).toList();
    // Brinco que caiu e foi trocado: o número antigo ainda acha o animal.
    if (todos.isEmpty) todos = _todos('animais').where((a) => _brincosAntigos(a).any((b) => codigoBrinco(b) == k)).toList();
    if (todos.isEmpty) return null;
    bool daqui(Reg a) => _int(a['propriedade_id']) == _int(prop.value?['id']);
    int peso(Reg a) => (a['status'] == 'Ativo' ? 0 : 1) + (daqui(a) ? 0 : 2);
    todos.sort((x, y) => peso(x).compareTo(peso(y)));
    if (soDestaFazenda && !daqui(todos.first)) return null;
    return animal(_int(todos.first['id'])!);
  }

  /// Brinco para comparar: minúsculo, sem espaços, traços, pontos ou "nº" e
  /// sem zeros à esquerda nos números ("01" e "1", "A-01" e "A1", "23.0" e "23"
  /// são o mesmo animal).
  static String codigoBrinco(String s) {
    var k = s.trim().toLowerCase().replaceFirst(RegExp(r'^(n[º°o]\.?|rg|brinco)\s*'), '');
    if (RegExp(r'^\d+[.,]0+$').hasMatch(k)) k = k.replaceFirst(RegExp(r'[.,]0+$'), '');
    // Número de cria (4.1, 4-1, 4/1 = 1º bezerro da vaca 4) não é o brinco 41:
    // o separador entre números vira ponto.
    k = k.replaceAll(RegExp(r'(?<=\d)\s*[\-_./,]\s*(?=\d)'), '.');
    k = k.replaceAll(RegExp(r'[\s\-_/]'), '').replaceAll(RegExp(r'\.(?!\d)|(?<!\d)\.'), '');
    return k.replaceAllMapped(RegExp(r'(^|\D)0+(?=\d)'), (m) => m[1]!);
  }

  /// Brincos antigos do animal (trocados quando o brinco caiu).
  static List<String> _brincosAntigos(Reg a) => [
        for (final x in (a['brincos_antigos'] as List?) ?? const []) x is Map ? '${x['brinco'] ?? ''}' : '$x',
      ];

  // ---------- Lotes ----------

  static bool loteAtivo(Reg l) {
    final f = l['data_final'] as String?;
    return f == null || f.isEmpty || f.compareTo(_hoje()) >= 0;
  }

  static Future<List<Reg>> lotes({bool soAtivos = false, int? propriedadeId}) async {
    final p = propriedadeId ?? pid;
    final qtd = <int, int>{};
    for (final a in _todos('animais')) {
      if (a['status'] != 'Ativo') continue;
      final l = _int(a['lote_id']);
      if (l != null) qtd[l] = (qtd[l] ?? 0) + 1;
    }
    final r = [
      for (final l in _todos('lotes'))
        if (_int(l['propriedade_id']) == p) {...l, 'qtd': qtd[_int(l['id'])] ?? 0},
    ]..sort((x, y) {
        final c = _comparaDataDesc(x['data_inicial'], y['data_inicial']);
        return c != 0 ? c : _comparaNome(x['nome'], y['nome']);
      });
    return soAtivos ? r.where(loteAtivo).toList() : r;
  }

  static Future<Reg?> lote(int id) async => registro('lotes', id);

  static Future<int> contarSemLote() async =>
      _animaisDaProp().where((a) => a['status'] == 'Ativo' && a['lote_id'] == null).length;

  static Future<int> salvarLote(Reg v, {int? id, List<int>? animais}) async {
    final m = _Mudancas();
    final int lid;
    if (id == null) {
      lid = novoId();
      m.gravar('lotes', {...v, 'id': lid, 'propriedade_id': pid});
    } else {
      if (v.isNotEmpty) m.mesclar('lotes', id, v);
      lid = id;
    }
    if (animais != null) {
      final novos = animais.toSet();
      final hoje = DateTime.now().toIso8601String().substring(0, 10);
      // O dia da troca: hoje, ou o início do lote novo se for antes.
      final ini = '${v['data_inicial'] ?? ''}';
      final data = id == null && ini.length >= 10 && ini.substring(0, 10).compareTo(hoje) < 0 ? ini.substring(0, 10) : hoje;
      for (final a in _todos('animais')) {
        final aid = _int(a['id'])!;
        if (novos.contains(aid)) continue;
        if (_int(a['lote_id']) == lid && a['status'] == 'Ativo') _mudarLote(m, aid, null, hoje);
      }
      for (final a in novos) {
        _mudarLote(m, a, lid, data);
      }
    }
    m.enviar();
    return lid;
  }

  static Future<void> definirLote(List<int> animalIds, int? loteId, {String? data}) async {
    final m = _Mudancas();
    final d = data ?? DateTime.now().toIso8601String().substring(0, 10);
    for (final a in animalIds) {
      _mudarLote(m, a, loteId, d);
    }
    m.enviar();
  }

  /// Troca o lote do animal e guarda no histórico (movimentos), como Mover.
  static void _mudarLote(_Mudancas m, int animalId, int? loteId, String data) {
    final atual = _reg('animais', animalId);
    if (atual == null) return;
    final mud = {'lote_id': loteId};
    m.mesclar('animais', animalId, {...mud, ...?_comMovimento(atual, mud, data)});
  }

  // ---------- Piquetes e pastagem ----------

  static Future<List<Reg>> piquetes({int? propriedadeId}) async {
    final p = propriedadeId ?? pid;
    final qtd = <int, int>{};
    for (final a in _todos('animais')) {
      if (a['status'] != 'Ativo') continue;
      final q = _int(a['piquete_id']);
      if (q != null) qtd[q] = (qtd[q] ?? 0) + 1;
    }
    final ultimo = <int, String>{};
    for (final ps in _todos('pastagens')) {
      final q = _int(ps['piquete_id']);
      final d = ps['data'] as String?;
      if (q == null || d == null) continue;
      if ((ultimo[q] ?? '').compareTo(d) < 0) ultimo[q] = d;
    }
    return [
      for (final pq in _todos('piquetes'))
        if (_int(pq['propriedade_id']) == p)
          {...pq, 'qtd': qtd[_int(pq['id'])] ?? 0, 'ultimo_manejo': ultimo[_int(pq['id'])]},
    ]..sort((x, y) => _comparaNome(x['nome'], y['nome']));
  }

  static Future<Reg?> piquete(int id) async => registro('piquetes', id);

  static Future<List<Reg>> pastagens({int? piqueteId}) async {
    final r = <Reg>[];
    for (final ps in _todos('pastagens')) {
      final pq = _reg('piquetes', ps['piquete_id']);
      if (pq == null || _int(pq['propriedade_id']) != pid) continue;
      if (piqueteId != null && _int(ps['piquete_id']) != piqueteId) continue;
      r.add({...ps, 'piquete_nome': pq['nome']});
    }
    r.sort((x, y) {
      final c = _comparaDataDesc(x['data'], y['data']);
      return c != 0 ? c : _comparaId(y['id'], x['id']);
    });
    return r;
  }

  static Reg _movimento(int piqueteId, String data, String tipo, List<Reg> animais) => {
        'id': novoId(),
        'piquete_id': piqueteId,
        'data': data,
        'tipo': tipo,
        'quantidade': '${animais.length} cab.',
        'descricao': animais.map((a) => a['brinco']).join(', '),
      };

  /// Coloca os animais no piquete e registra a entrada no histórico de pastagem.
  /// Coloca os animais no piquete: registra a saída do piquete de onde vieram
  /// e ignora quem já está nele (igual a mudar de pasto).
  static Future<void> moverParaPiquete(List<Reg> animais, int piqueteId, String data) async {
    await moverAnimais(animais, {'piquete_id': piqueteId}, data);
  }

  static Future<void> retirarDoPiquete(List<Reg> animais, int piqueteId, String data) async {
    final m = _Mudancas();
    for (final a in animais) {
      m.mesclar('animais', a['id']!, {'piquete_id': null, ...?_comMovimento(_reg('animais', a['id']) ?? a, {'piquete_id': null}, data)});
    }
    m.gravar('pastagens', _movimento(piqueteId, data, 'Saída de animais', animais));
    m.enviar();
  }

  // ---------- Mudanças de lote, piquete, propriedade e categoria ----------

  /// Aplica [mudancas] (chaves propriedade_id, lote_id, piquete_id) aos animais.
  /// Quando o piquete muda, registra a saída e a entrada no histórico de pastagem.
  static Future<void> moverAnimais(List<Reg> animais, Reg mudancas, String data) async {
    // Para outra fazenda: registra a saída daqui e a entrada lá.
    final fazenda = _int(mudancas['propriedade_id']);
    if (fazenda != null && fazenda != pid) {
      if (!podeGravar('saidas') || !podeGravar('entradas')) {
        throw const RegistroDuplicado('Seu acesso não transfere animais entre fazendas. Peça ao dono ou ao gerente.');
      }
      await transferirAnimais([for (final a in animais) _int(a['id'])!], fazenda, {'data': data},
          lote: _int(mudancas['lote_id']), piquete: _int(mudancas['piquete_id']));
      return;
    }
    final m = _Mudancas();
    if (mudancas.containsKey('piquete_id')) {
      final novo = _int(mudancas['piquete_id']);
      final saindo = <int, List<Reg>>{};
      for (final a in animais) {
        final velho = _int(a['piquete_id']);
        if (velho != null && velho != novo) saindo.putIfAbsent(velho, () => []).add(a);
      }
      for (final e in saindo.entries) {
        m.gravar('pastagens', _movimento(e.key, data, 'Saída de animais', e.value));
      }
      final entrando = animais.where((a) => _int(a['piquete_id']) != novo).toList();
      if (novo != null && entrando.isNotEmpty) {
        m.gravar('pastagens', _movimento(novo, data, 'Entrada de animais', entrando));
      }
    }
    for (final a in animais) {
      m.mesclar('animais', a['id']!, {...mudancas, ...?_comMovimento(_reg('animais', a['id']) ?? a, mudancas, data)});
    }
    m.enviar();
  }

  /// Histórico de lote e piquete do animal (campo movimentos): acrescenta a
  /// mudança de [data] quando o lote ou o piquete muda.
  static Reg? _comMovimento(Reg atual, Reg mudancas, String data) {
    final lote = mudancas.containsKey('lote_id') ? mudancas['lote_id'] : atual['lote_id'];
    final piq = mudancas.containsKey('piquete_id') ? mudancas['piquete_id'] : atual['piquete_id'];
    if (_int(lote) == _int(atual['lote_id']) && _int(piq) == _int(atual['piquete_id'])) return null;
    final hist = [for (final x in (atual['movimentos'] as List?) ?? const []) Map<String, Object?>.from(x as Map)];
    if (hist.isEmpty && (atual['lote_id'] != null || atual['piquete_id'] != null)) {
      // Primeiro registro: de onde ele veio (desde a entrada, se houver a data).
      final desde = '${atual['data_entrada'] ?? atual['criado_em'] ?? ''}';
      hist.add({'data': desde.length >= 10 ? desde.substring(0, 10) : data, 'lote_id': atual['lote_id'], 'piquete_id': atual['piquete_id']});
    }
    // Mudança lançada com data antiga: os períodos depois dela deixam de valer
    // (senão o lote antigo seguiria "até hoje" no histórico).
    hist.removeWhere((x) => '${x['data']}'.compareTo(data) >= 0);
    hist.add({'data': data, 'lote_id': lote, 'piquete_id': piq});
    return {'movimentos': hist};
  }

  /// O mesmo histórico, para quem edita o animal pela ficha.
  static Reg? movimentoAoEditar(Reg atual, Reg mudancas, String data) => _comMovimento(atual, mudancas, data);

  /// Muda a categoria dos animais ativos do lote (ex.: Bezerra → Novilha).
  /// Opcionalmente leva todos para outro lote ou para um lote novo. Retorna quantos mudaram.
  static Future<int> migrarLote({
    required int loteId,
    String? deCategoria,
    required String paraCategoria,
    int? destinoLoteId,
    String? novoLote,
    required String data,
  }) async {
    final m = _Mudancas();
    var destino = destinoLoteId;
    if (novoLote != null) {
      destino = novoId();
      m.gravar('lotes', {'id': destino, 'propriedade_id': pid, 'nome': novoLote, 'data_inicial': data});
    }
    var n = 0;
    for (final a in _todos('animais')) {
      if (_int(a['lote_id']) != loteId || a['status'] != 'Ativo') continue;
      final cat = '${a['categoria'] ?? ''}';
      if (deCategoria == '' && cat.isNotEmpty) continue;
      if (deCategoria != null && deCategoria != '' && cat != deCategoria) continue;
      // Categoria de fêmea não vai para macho (nem o contrário), num lote misto.
      final sexoDaCategoria = const {'Bezerra', 'Novilha', 'Primípara', 'Vaca'}.contains(paraCategoria)
          ? 'F'
          : const {'Bezerro', 'Garrote', 'Boi', 'Touro'}.contains(paraCategoria)
              ? 'M'
              : null;
      if (sexoDaCategoria != null && a['sexo'] != null && a['sexo'] != sexoDaCategoria) continue;
      final mud = {'categoria': paraCategoria, if (destino != null) 'lote_id': destino};
      m.mesclar('animais', a['id']!, {...mud, ...?_comMovimento(a, mud, data)});
      n++;
    }
    m.enviar();
    return n;
  }

  // ---------- Reprodução ----------

  /// filtro: null (todas), 'Pendente', 'Prenhe', 'Vazia', 'Parida'
  /// monta: null (todas), true (só monta natural), false (só inseminação/TE)
  static Future<List<Reg>> reproducoes({String? filtro, int? femeaId, bool? monta}) async {
    final r = <Reg>[];
    for (final x in _todos('reproducoes')) {
      final a = _reg('animais', x['femea_id']);
      if (a == null) continue;
      switch (filtro) {
        case 'Pendente':
          if (x['diagnostico'] != 'Pendente') continue;
        case 'Prenhe':
          if (x['diagnostico'] != 'Prenhe' || x['parto_data'] != null) continue;
        case 'Vazia':
          if (x['diagnostico'] != 'Vazia') continue;
        case 'Parida':
          if (x['parto_data'] == null) continue;
      }
      if (femeaId != null) {
        if (_int(x['femea_id']) != femeaId) continue;
      } else if (_int(a['propriedade_id']) != pid) {
        continue;
      }
      if (monta == true && x['tipo'] != 'Monta natural') continue;
      if (monta == false && x['tipo'] == 'Monta natural') continue;
      r.add({
        ...x,
        'brinco': a['brinco'],
        'nome': a['nome'],
        'femea_status': a['status'],
        'cria_brinco': _reg('animais', x['cria_id'])?['brinco'],
      });
    }
    r.sort((x, y) {
      final c = _comparaDataDesc(x['data'], y['data']);
      return c != 0 ? c : _comparaId(y['id'], x['id']);
    });
    return r;
  }

  /// Marca das inseminações e montas que vieram da importação do histórico.
  static const obsHistorico = 'Importado de planilha';

  /// Dias depois do parto previsto em que a prenhez sem parto lançado já acabou.
  static const _folgaParto = 60;

  static String _previsto(Reg r) {
    final p = '${r['parto_previsto'] ?? ''}';
    return p.length >= 10 ? p.substring(0, 10) : partoPrevisto(r['data']) ?? '';
  }

  /// Prenhez importada, sem parto, com o parto previsto vencido há mais de 60 dias em [dia].
  static bool prenhezImportadaVencida(Reg r, String dia) {
    if (r['diagnostico'] != 'Prenhe' || r['parto_data'] != null || !'${r['obs'] ?? ''}'.startsWith(obsHistorico)) return false;
    final previsto = DateTime.tryParse(_previsto(r)), d = DateTime.tryParse(dia);
    return previsto != null && d != null && d.difference(previsto).inDays > _folgaParto;
  }

  /// Fecha a prenhez com o parto na data prevista (não há registro da data certa).
  static Reg partoEstimado(Reg r) => {'parto_data': _previsto(r), 'parto_estimado': true};

  static Reg? _servicoAberto(int femeaId, {Set<int> fora = const {}}) {
    final abertos = _todos('reproducoes')
        .where((r) => _int(r['femea_id']) == femeaId && r['parto_data'] == null && r['diagnostico'] != 'Vazia' && !fora.contains(_int(r['id'])))
        .toList()
      ..sort((x, y) {
        final c = _comparaDataDesc(x['data'], y['data']);
        return c != 0 ? c : _comparaId(y['id'], x['id']);
      });
    return abertos.isEmpty ? null : abertos.first;
  }

  /// Último serviço da fêmea ainda sem parto (e não vazio).
  static Future<Reg?> reproducaoAberta(int femeaId) async {
    final r = _servicoAberto(femeaId);
    return r == null ? null : Map.of(r);
  }

  /// Cria o bezerro, a pesagem ao nascer, fecha o serviço da mãe e
  /// atualiza a categoria da mãe para Vaca.
  static Future<int> registrarNascimento({
    required int maeId,
    required String data,
    required String brinco,
    required String sexo,
    String? nome,
    String? raca,
    String? pai,
    double? peso,
    int? loteId,
    String? obs,
    int? reproducaoId,
    Reg extras = const {},
  }) async {
    final criaId = novoId();
    final cria = <String, Object?>{
      'id': criaId,
      'brinco': brinco,
      'nome': nome,
      'sexo': sexo,
      'raca': raca,
      'categoria': sexo == 'F' ? 'Bezerra' : 'Bezerro',
      'nascimento': data,
      'mae_id': maeId,
      'pai': pai,
      'lote_id': loteId,
      'propriedade_id': pid,
      'origem': 'Nascimento',
      'status': 'Ativo',
      'obs': obs,
      'criado_em': DateTime.now().toIso8601String(),
      ...extras,
    };
    _checarAnimal(cria);
    final m = _Mudancas()..gravar('animais', cria);
    if (peso != null && peso > 0) {
      m.gravar('pesagens', {'id': novoId(), 'animal_id': criaId, 'data': data, 'peso': peso, 'evento': 'Nascimento'});
    }
    final repId = reproducaoId ?? _int(_servicoAberto(maeId)?['id']);
    if (repId != null) {
      m.mesclar('reproducoes', repId, {'parto_data': data, 'cria_id': criaId, 'diagnostico': 'Prenhe'});
    }
    final mae = _reg('animais', maeId);
    final cat = mae?['categoria'];
    // Outra cria da mesma vaca com até 30 dias: é o mesmo parto (gêmeos).
    final gemeo = _todos('animais').any((x) {
      if (_int(x['mae_id']) != maeId || _int(x['id']) == criaId) return false;
      final a = DateTime.tryParse('${x['nascimento']}'), b = DateTime.tryParse(data);
      return a != null && b != null && a.difference(b).inDays.abs() <= 30;
    });
    // 1º parto: primípara; no 2º parto vira vaca.
    if (mae != null && (cat == null || cat == 'Novilha' || cat == 'Bezerra')) {
      m.mesclar('animais', maeId, {'categoria': 'Primípara'});
    } else if (mae != null && cat == 'Primípara' && !gemeo) {
      m.mesclar('animais', maeId, {'categoria': 'Vaca'});
    }
    m.enviar();
    return criaId;
  }

  /// Data prevista do parto para um serviço feito em [dataServico].
  static String? partoPrevisto(Object? dataServico) {
    final d = DateTime.tryParse('${dataServico ?? ''}');
    if (d == null) return null;
    final p = DateTime(d.year, d.month, d.day + diasGestacao);
    return '${p.year.toString().padLeft(4, '0')}-${p.month.toString().padLeft(2, '0')}-${p.day.toString().padLeft(2, '0')}';
  }

  /// Registra IA, IATF ou TE e dá baixa de uma dose do sêmen escolhido.
  /// Se a fêmea tinha serviço aguardando diagnóstico, ele fica como vazia
  /// (repasse). Fêmea já prenhe não recebe novo serviço.
  static Future<int> registrarInseminacao({
    required int femeaId,
    required String data,
    required String tipo,
    int? semenId,
    String? inseminador,
    String? protocolo,
    String? obs,
    String? touro,
    Reg? ficha,
  }) async {
    final m = _Mudancas();
    // Prenhez antiga vinda de planilha, com o parto vencido há muito tempo: não
    // está mais prenhe. Fecha com o parto estimado em vez de barrar o serviço.
    final vencidas = {
      for (final r in _todos('reproducoes'))
        if (_int(r['femea_id']) == femeaId && prenhezImportadaVencida(r, data)) _int(r['id'])!: r,
    };
    for (final r in vencidas.values) {
      m.mesclar('reproducoes', r['id']!, partoEstimado(r));
    }
    final aberto = _servicoAberto(femeaId, fora: vencidas.keys.toSet());
    if (aberto != null) {
      if (aberto['diagnostico'] == 'Prenhe') {
        throw RegistroDuplicado('Esta fêmea já está prenhe (parto previsto ${aberto['parto_previsto'] ?? '-'}).');
      }
      m.mesclar('reproducoes', aberto['id']!, {'diagnostico': 'Vazia', 'data_diagnostico': data, 'parto_previsto': null, 'vazia_por': 'reinseminacao'});
    }
    final semen = _reg('semens', semenId);
    final lote = protocoloDaFemea(femeaId, data);
    protocolo ??= lote?['nome'] as String?;
    final id = novoId();
    m.gravar('reproducoes', {
      ...?ficha,
      'id': id,
      'femea_id': femeaId,
      'tipo': tipo,
      'data': data,
      'semen_id': semen == null ? null : semenId,
      'touro': semen?['touro'] ?? touro,
      'partida': semen?['partida'],
      'custo_dose': semen?['preco_dose'],
      'inseminador': inseminador,
      'protocolo': protocolo,
      'protocolo_id': lote?['id'],
      'diagnostico': 'Pendente',
      'data_diagnostico': null,
      'parto_previsto': null,
      'obs': obs,
    });
    if (semen != null) m.somar('semens', semenId!, 'doses', -1);
    m.enviar();
    return id;
  }

  /// 2º diagnóstico (confirmação, por volta de 60 dias). Prenhe que deu vazia
  /// na confirmação é perda embrionária: fica vazia e marcada como perda.
  static Future<void> lancarConfirmacao(int reproducaoId, bool prenhe, String data, {String? sexoFeto}) async {
    if (_reg('reproducoes', reproducaoId) == null) return;
    await atualizar(
        'reproducoes',
        reproducaoId,
        prenhe
            ? {'confirmado': true, 'perda': false, 'data_confirmacao': data, if (sexoFeto != null) 'sexo_feto': sexoFeto}
            : {'confirmado': false, 'perda': true, 'data_confirmacao': data, 'diagnostico': 'Vazia', 'parto_previsto': null});
  }

  /// Lança o diagnóstico de gestação e calcula o parto previsto.
  /// [sexoFeto]: 'Fêmea' ou 'Macho' quando foi feita a sexagem fetal.
  static Future<void> lancarDiagnostico(int reproducaoId, String diagnostico, String data, {String? sexoFeto}) async {
    final r = _reg('reproducoes', reproducaoId);
    if (r == null) return;
    await atualizar('reproducoes', reproducaoId, {
      if (sexoFeto != null) 'sexo_feto': sexoFeto,
      'diagnostico': diagnostico,
      'data_diagnostico': diagnostico == 'Pendente' ? null : data,
      'parto_previsto': diagnostico == 'Prenhe' ? partoPrevisto(r['data']) : null,
    });
  }

  // ---------- Protocolos de IATF ----------

  /// Protocolos desta propriedade, os mais recentes primeiro.
  static Future<List<Reg>> protocolos() async => [
        for (final p in _todos('protocolos'))
          if (_int(p['propriedade_id']) == pid) Map.of(p),
      ]..sort((x, y) => _comparaDataDesc(x['inicio'], y['inicio']));

  /// Compara brincos em ordem crescente: 2 antes de 10, A-2 antes de A-10.
  /// Os números provisórios (SN-01...) vêm depois dos brincos de verdade.
  static int compararBrinco(Object? a, Object? b) {
    final x = '${a ?? ''}'.trim(), y = '${b ?? ''}'.trim();
    final snx = _reSnBrinco.hasMatch(x), sny = _reSnBrinco.hasMatch(y);
    if (snx != sny) return snx ? 1 : -1;
    final px = _pedacosBrinco.allMatches(x.toLowerCase()).map((m) => m[0]!).toList();
    final py = _pedacosBrinco.allMatches(y.toLowerCase()).map((m) => m[0]!).toList();
    for (var i = 0; i < px.length && i < py.length; i++) {
      final nx = int.tryParse(px[i]), ny = int.tryParse(py[i]);
      final c = nx != null && ny != null ? nx.compareTo(ny) : px[i].compareTo(py[i]);
      if (c != 0) return c;
    }
    final c = px.length.compareTo(py.length);
    return c != 0 ? c : x.compareTo(y);
  }

  static final _reSnBrinco = RegExp(r'^sn\s*-?\s*\d+$', caseSensitive: false);
  static final _pedacosBrinco = RegExp(r'\d+|[^\d\s\-./]+');

  /// Ids dos animais na ordem crescente do brinco (sem repetir).
  static List<int> ordenarPorBrinco(Iterable<int> ids) => ids.toSet().toList()
    ..sort((x, y) {
      final c = compararBrinco(_reg('animais', x)?['brinco'], _reg('animais', y)?['brinco']);
      return c != 0 ? c : x.compareTo(y);
    });

  /// Grava um lote de vacas em protocolo. [etapas]: lista de {dia, nome}, com o D0 em [inicio].
  static Future<int> salvarProtocolo({
    int? id,
    required String nome,
    required String inicio,
    required List<Map<String, Object?>> etapas,
    required List<int> femeas,
    Reg? extras,
  }) async {
    final v = {...?extras, 'nome': nome, 'inicio': inicio, 'etapas': etapas, 'femeas': ordenarPorBrinco(femeas)};
    if (id != null) {
      await atualizar('protocolos', id, v);
      return id;
    }
    return inserir('protocolos', {...v, 'propriedade_id': pid});
  }

  /// Data (ISO) de uma etapa: D0 + dia.
  static String dataEtapa(Object? inicio, Object? dia) {
    final d = DateTime.parse('$inicio'.substring(0, 10));
    final e = DateTime(d.year, d.month, d.day + (_int(dia) ?? 0));
    return '${e.year.toString().padLeft(4, '0')}-${e.month.toString().padLeft(2, '0')}-${e.day.toString().padLeft(2, '0')}';
  }

  /// Protocolo em que a fêmea está cuja inseminação cai perto de [data] (até 5 dias).
  static Reg? protocoloDaFemea(int femeaId, String data) {
    final alvo = DateTime.tryParse(data);
    if (alvo == null) return null;
    for (final p in _todos('protocolos')) {
      if (!((p['femeas'] as List?) ?? const []).map(_int).contains(femeaId)) continue;
      final etapas = (p['etapas'] as List?) ?? const [];
      if (etapas.isEmpty || p['inicio'] == null) continue;
      final ia = DateTime.parse(dataEtapa(p['inicio'], (etapas.last as Map)['dia']));
      if (alvo.difference(ia).inDays.abs() <= 5) return p;
    }
    return null;
  }

  /// Grava um ajuste do app (ex.: valores da projeção de abate) em config/[chave].
  /// LCDPR, patrimônio e negócio vão para config_fin (ver [configFinanceira]).
  static Future<void> salvarConfig(String chave, Reg valores) async {
    if (!configFinanceira.contains(chave)) {
      return (_Mudancas()..gravar('config', {...valores, 'id': chave})).enviar();
    }
    final m = _Mudancas()..gravar('config_fin', {...valores, 'id': chave});
    if (podeApagarConfig && _reg('config', chave) != null) m.apagar('config', chave);
    return m.enviar();
  }

  // ---------- Fila do dia ----------

  static final _comDia = RegExp(r'^\d{4}-\d{2}-\d{2}\|');

  static Set<String> _filaTodas() {
    final f = _reg('config', 'fila');
    final hoje = _hoje();
    return {
      for (final c in (f?['feitos'] as List?) ?? const [])
        if ('$c'.startsWith('$hoje|')) '$c'.substring(hoje.length + 1)
        // Da versão anterior: o dia ficava fora da lista.
        else if (f!['dia'] == hoje && !_comDia.hasMatch('$c')) '$c',
    };
  }

  /// Itens da fila riscados hoje na fazenda aberta. Cada um é gravado com a
  /// fazenda na frente: a mesma vacina pode faltar em outra.
  static Set<String> filaFeitos() => {
        for (final c in _filaTodas())
          if (c.startsWith('$pid|')) c.substring('$pid|'.length),
      };

  static Future<void> marcarFila(String chave, bool feito) async {
    // Um item de cada vez, com o dia na frente: dois celulares sem sinal não
    // apagam o que o outro riscou. Os dias passados saem da lista.
    final hoje = _hoje(), item = '$pid|$chave';
    final f = _reg('config', 'fila');
    final velhos = [
      for (final c in (f?['feitos'] as List?) ?? const [])
        if (_comDia.hasMatch('$c') ? !'$c'.startsWith('$hoje|') : f!['dia'] != hoje) '$c',
    ];
    (_Mudancas()
          ..itens('config', 'fila', 'feitos',
              por: [if (feito) '$hoje|$item'], tirar: [...velhos, if (!feito) ...['$hoje|$item', item]]))
        .enviar();
  }

  // ---------- Foto do animal ----------
  // Fica fora das tabelas escutadas (é pesada): lida só quando a ficha abre.

  static final Map<int, String?> _fotos = {};

  /// Foto (JPEG em base64) do animal, ou null.
  static Future<String?> foto(int animalId) async {
    if (_fotos.containsKey(animalId)) return _fotos[animalId];
    try {
      final d = await _col('fotos').doc('$animalId').get();
      return _fotos[animalId] = d.data()?['imagem'] as String?;
    } catch (e) {
      debugPrint('Eito: erro ao ler foto: $e');
      return null;
    }
  }

  /// Lê todas as fotos da conta (para o backup). Retorna quantas há, ou null sem sinal.
  static Future<int?> carregarFotos() async {
    try {
      final q = await _col('fotos').get();
      for (final d in q.docs) {
        final id = _int(d.data()['animal_id']) ?? int.tryParse(d.id);
        if (id != null) _fotos[id] = d.data()['imagem'] as String?;
      }
      return _fotos.values.whereType<String>().length;
    } catch (e) {
      debugPrint('Eito: erro ao ler as fotos: $e');
      return null;
    }
  }

  /// Apaga as fotos dos animais, das ocorrências e do caderno de [registros] que não
  /// existem mais. Enquanto o item está na Lixeira a foto fica guardada, para
  /// voltar junto.
  static void apagarFotosDe(Iterable<(String, String)> registros) {
    for (final (t, id) in registros) {
      if (!const {'animais', 'ocorrencias', 'diario'}.contains(t) || _dados[t]?[id] != null) continue;
      if (int.tryParse(id) case final n?) _apagarFoto(n);
    }
  }

  /// Apaga a foto fora do lote da exclusão: a foto pode não existir (ou ser de
  /// outra pessoa) e a recusa da nuvem desfaria a exclusão inteira.
  static void _apagarFoto(int id) {
    final tinha = _fotos.containsKey(id) ? _fotos[id] != null : true;
    _fotos.remove(id);
    if (!tinha) return;
    _col('fotos').doc('$id').delete().catchError((Object e) => debugPrint('Eito: foto não apagada: $e'));
  }

  static Future<void> salvarFoto(int animalId, String? base64) async {
    _fotos[animalId] = base64;
    final ref = _col('fotos').doc('$animalId');
    final a = autor;
    final f = base64 == null
        ? ref.delete()
        : ref.set({
            'animal_id': animalId,
            'imagem': base64,
            'data': DateTime.now().toIso8601String(),
            if (a != null) 'criado_por': a.uid,
          });
    f.catchError((Object e) => debugPrint('Eito: falha ao gravar foto: $e'));
    _avisar();
  }

  // ---------- Sêmen ----------

  /// Sêmen (touros) cadastrado nesta propriedade, com o uso de cada um:
  /// usadas, prenhes, vazias e custo das doses usadas.
  static Future<List<Reg>> semens() async {
    final uso = <int, Map<String, num>>{};
    for (final r in _todos('reproducoes')) {
      final s = _int(r['semen_id']);
      if (s == null) continue;
      final u = uso.putIfAbsent(s, () => {'usadas': 0, 'prenhes': 0, 'vazias': 0, 'custo': 0});
      u['usadas'] = u['usadas']! + 1;
      if (r['diagnostico'] == 'Prenhe') u['prenhes'] = u['prenhes']! + 1;
      if (r['diagnostico'] == 'Vazia') u['vazias'] = u['vazias']! + 1;
      if (r['custo_dose'] is num) u['custo'] = u['custo']! + (r['custo_dose'] as num);
    }
    return [
      for (final s in _todos('semens'))
        if (_int(s['propriedade_id']) == pid)
          {...s, 'usadas': 0, 'prenhes': 0, 'vazias': 0, 'custo': 0, ...?uso[_int(s['id'])]},
    ]..sort((a, b) {
        final c = _comparaNome(a['touro'], b['touro']);
        return c != 0 ? c : _comparaNome(a['partida'], b['partida']);
      });
  }

  static Future<int> salvarSemen(Reg v, {int? id}) async {
    if (id == null) return inserir('semens', {...v, 'propriedade_id': pid});
    await atualizar('semens', id, v);
    return id;
  }

  // ---------- Sanidade ----------

  /// Grupo do lançamento. As vacinas importadas antes de 27/12/2026 não tinham
  /// grupo: juntam só as da mesma data e do mesmo produto.
  static String _grupoSanidade(Reg s) {
    final g = '${s['grupo'] ?? ''}';
    return g.isNotEmpty ? g : 'sem|${s['data']}|${'${s['produto'] ?? ''}'.trim().toLowerCase()}';
  }

  static Future<List<Reg>> sanidadeGrupos() async {
    final grupos = <String, Reg>{};
    final brincos = <String, List<String>>{};
    for (final s in _todos('sanidade')) {
      final a = _reg('animais', s['animal_id']);
      if (a == null || _int(a['propriedade_id']) != pid) continue;
      final g = _grupoSanidade(s);
      grupos.putIfAbsent(g, () => {
            'grupo': g,
            for (final k in ['data', 'tipo', 'produto', 'dose', 'carencia', 'proxima', 'obs']) k: s[k],
          });
      brincos.putIfAbsent(g, () => []).add('${a['brinco']}');
    }
    final r = [
      for (final e in grupos.entries) {...e.value, 'qtd': brincos[e.key]!.length, 'brincos': brincos[e.key]!.join(', ')},
    ]..sort((x, y) {
        final c = _comparaDataDesc(x['data'], y['data']);
        return c != 0 ? c : '${y['grupo']}'.compareTo('${x['grupo']}');
      });
    return r;
  }

  static Future<List<Reg>> sanidadeDoAnimal(int animalId) async => [
        for (final s in _todos('sanidade'))
          if (_int(s['animal_id']) == animalId) Map.of(s),
      ]..sort((x, y) {
          final c = _comparaDataDesc(x['data'], y['data']);
          return c != 0 ? c : _comparaId(y['id'], x['id']);
        });

  /// Lança o mesmo manejo para vários animais. Passe [grupo] para juntar
  /// com um lançamento já feito (ex.: vacinação em série no curral).
  static Future<String> lancarSanidade(List<int> animalIds, Reg valores, {String? grupo}) async {
    final g = grupo ?? '${novoId()}';
    final m = _Mudancas();
    for (final id in animalIds) {
      m.gravar('sanidade', {...valores, 'id': novoId(), 'grupo': g, 'animal_id': id});
    }
    _baixaSanidade(m, valores, animalIds.length, g);
    m.enviar();
    return g;
  }

  /// Vacina ou remédio com o mesmo nome de um insumo do estoque: tira do
  /// estoque a dose de cada animal.
  static void _baixaSanidade(_Mudancas m, Reg valores, int animais, String grupo) {
    final produto = '${valores['produto'] ?? ''}'.trim().toLowerCase();
    if (produto.isEmpty || animais == 0) return;
    final insumo = _todos('insumos').where((i) =>
        _int(i['propriedade_id']) == pid && '${i['nome'] ?? ''}'.trim().toLowerCase() == produto).firstOrNull;
    if (insumo == null) return;
    // Dose digitada no manejo ("10 ml") vale mais que a cadastrada no insumo,
    // convertida para a unidade do insumo (frasco em ml, sal em kg...).
    final doseForm = doseNaUnidade('${valores['dose'] ?? ''}', '${insumo['unidade'] ?? ''}');
    final num? dose = doseForm != null && doseForm > 0
        ? doseForm
        : insumo['dose_animal'] is num && (insumo['dose_animal'] as num) > 0
            ? insumo['dose_animal'] as num
            : insumo['unidade'] == 'dose'
                ? 1
                : null; // ml ou g sem dose: não dá para saber quanto saiu
    if (dose == null) return;
    m.gravar('estoque', {
      'id': novoId(),
      'propriedade_id': pid,
      'insumo_id': insumo['id'],
      'data': '${valores['data'] ?? _hoje()}'.substring(0, 10),
      'qtd': -(dose * animais),
      'animais': animais,
      'motivo': 'Sanidade · $animais animal(is)',
      'grupo': grupo,
    });
  }

  static Future<void> excluirGrupoSanidade(String grupo) async {
    // Só os da fazenda aberta, que são os que a lista mostra no grupo.
    final doGrupo = [
      for (final s in _todos('sanidade'))
        if (_grupoSanidade(s) == grupo && (s['grupo'] != null || _int(_reg('animais', s['animal_id'])?['propriedade_id']) == pid)) s,
    ];
    final apagado = doGrupo.firstOrNull;
    final m = _Mudancas();
    for (final s in doGrupo) {
      m.apagar('sanidade', s['id']!);
    }
    for (final e in _todos('estoque').where((x) => '${x['grupo']}' == grupo)) {
      m.apagar('estoque', e['id']!);
    }
    final antes = Map.of(m._antes);
    m.enviar();
    if (apagado != null && m.foi) aoExcluir?.call('sanidade', apagado, antes);
  }

  // ---------- Pesagens ----------

  static Future<List<Reg>> pesagens({int? animalId}) async {
    final ids = animalId == null ? _idsAnimaisDaProp() : {animalId};
    final r = <Reg>[];
    for (final p in _todos('pesagens')) {
      final aid = _int(p['animal_id']);
      if (!ids.contains(aid)) continue;
      final a = _reg('animais', aid);
      if (a == null) continue;
      r.add({...p, 'brinco': a['brinco'], 'nome': a['nome']});
    }
    r.sort((x, y) {
      final c = _comparaDataDesc(x['data'], y['data']);
      return c != 0 ? c : _comparaId(y['id'], x['id']);
    });
    return r;
  }

  static Future<void> lancarPesagens(List<Reg> linhas) async {
    final m = _Mudancas();
    for (final l in linhas) {
      m.gravar('pesagens', {...l, 'id': novoId()});
    }
    m.enviar();
  }

  /// Pesagem rápida (Modo Curral). Devolve o ganho médio diário desde a
  /// pesagem anterior, se houver ao menos um dia entre elas.
  static Future<double?> registrarPesagem(int animalId, double peso,
      {String evento = 'Rotina', String? data}) async {
    final dia = data ?? _hoje();
    final anterior = _ultimasPesagens()[animalId];
    double? gmd;
    if (anterior != null) {
      final d0 = DateTime.tryParse('${anterior['data']}');
      final d1 = DateTime.tryParse(dia);
      if (d0 != null && d1 != null) {
        final dias = DateTime.utc(d1.year, d1.month, d1.day).difference(DateTime.utc(d0.year, d0.month, d0.day)).inDays;
        if (dias >= 1) gmd = (peso - (anterior['peso'] as num)) / dias;
      }
    }
    await inserir('pesagens', {'animal_id': animalId, 'data': dia, 'peso': peso, 'evento': evento});
    return gmd;
  }

  // ---------- Saídas (vendas, mortes...) ----------

  static Future<List<Reg>> saidas() async {
    final brincos = <int, List<String>>{};
    for (final a in _todos('animais')) {
      final s = _int(a['saida_id']);
      if (s != null) brincos.putIfAbsent(s, () => []).add('${a['brinco']}');
    }
    return [
      for (final s in _todos('saidas'))
        if (_int(s['propriedade_id']) == pid) {...s, 'brincos': brincos[_int(s['id'])]?.join(', ') ?? s['brincos']},
    ]..sort((x, y) {
        final c = _comparaDataDesc(x['data'], y['data']);
        return c != 0 ? c : _comparaId(y['id'], x['id']);
      });
  }

  static Future<Reg?> saida(int id) async => registro('saidas', id);

  /// Com [pesagemDeSaida] e peso total, cada animal ganha uma pesagem de saída
  /// com o peso médio (sai junto se a saída for excluída).
  static Future<int> registrarSaida(Reg saida, List<int> animalIds, {bool pesagemDeSaida = false}) async {
    // Animal que já saiu (por exemplo, morte lançada em outro aparelho) não entra em outra saída.
    final inativos = [
      for (final a in animalIds)
        if (_reg('animais', a) != null && _reg('animais', a)!['status'] != 'Ativo') '${_reg('animais', a)!['brinco']}',
    ];
    if (inativos.isNotEmpty) throw RegistroDuplicado('Já saíram do rebanho: ${inativos.join(', ')}.');
    final status = statusPorSaida[saida['tipo']] ?? 'Baixado';
    final id = novoId();
    final m = _Mudancas()
      ..gravar('saidas', {...saida, 'id': id, 'quantidade': animalIds.length, 'propriedade_id': pid});
    final peso = saida['peso_total'];
    final medio = pesagemDeSaida && peso is num && peso > 0 && animalIds.isNotEmpty ? peso / animalIds.length : null;
    for (final a in animalIds) {
      m.mesclar('animais', a, {'status': status, 'saida_id': id, 'piquete_id': null, 'piquete_antes': _reg('animais', a)?['piquete_id']});
      if (medio != null) {
        m.gravar('pesagens',
            {'id': novoId(), 'animal_id': a, 'data': saida['data'], 'peso': medio, 'evento': 'Saída', 'saida_id': id});
      }
    }
    _saidaDosPastos(m, [for (final a in animalIds) ?_reg('animais', a)], saida['data'], id);
    m.enviar();
    return id;
  }

  /// O pasto de onde os [animais] saíram começa a descansar no dia da saída.
  /// [saidaId]: some junto se a saída for desfeita.
  static void _saidaDosPastos(_Mudancas m, List<Reg> animais, Object? data, int saidaId, {String tipo = 'Saída de animais'}) {
    if (!podeGravar('pastagens')) return;
    final dia = '${data ?? _hoje()}'.padRight(10).substring(0, 10).trim();
    final pastos = <int, List<Reg>>{};
    for (final a in animais) {
      final q = _int(a[tipo == 'Saída de animais' && a['piquete_id'] == null ? 'piquete_antes' : 'piquete_id']);
      if (q != null) pastos.putIfAbsent(q, () => []).add(a);
    }
    for (final e in pastos.entries) {
      m.gravar('pastagens', {..._movimento(e.key, dia, tipo, e.value), 'saida_id': saidaId});
    }
  }

  static void _desfazerPastos(_Mudancas m, int saidaId) {
    if (!podeGravar('pastagens')) return;
    for (final p in _todos('pastagens').where((x) => _int(x['saida_id']) == saidaId).toList()) {
      m.apagar('pastagens', p['id']!);
    }
  }

  /// Data corrigida na saída: o histórico dos pastos acompanha.
  static Future<void> corrigirDataDosPastos(int saidaId, String data) async {
    final m = _Mudancas();
    _dataDosPastos(m, saidaId, data);
    m.enviar();
  }

  static void _dataDosPastos(_Mudancas m, int saidaId, String data) {
    if (!podeGravar('pastagens')) return;
    // Na transferência, a entrada no pasto do destino é no mesmo dia.
    final transferencia = _reg('saidas', saidaId)?['interna_para'] != null;
    for (final p in _todos('pastagens').toList()) {
      if (_int(p['saida_id']) == saidaId && (p['tipo'] == 'Saída de animais' || transferencia)) m.mesclar('pastagens', p['id']!, {'data': data});
    }
  }

  /// Transfere os animais para outra fazenda da conta: eles continuam ativos,
  /// mudam de propriedade (para o [lote] e o [piquete] de lá, se vierem) e
  /// ficam registradas a saída aqui e a entrada lá, com a mesma data, peso e GTA.
  static Future<int> transferirAnimais(List<int> animalIds, int destino, Reg saida, {int? lote, int? piquete}) async {
    if (destino == pid) throw RegistroDuplicado('Escolha outra fazenda.');
    final bichos = [for (final a in animalIds) ?_reg('animais', a)];
    final inativos = [for (final a in bichos) if (a['status'] != 'Ativo') '${a['brinco']}'];
    if (inativos.isNotEmpty) throw RegistroDuplicado('Já saíram do rebanho: ${inativos.join(', ')}.');
    final ocupados = {
      for (final a in _todos('animais'))
        if (_int(a['propriedade_id']) == destino && a['status'] == 'Ativo') codigoBrinco('${a['brinco']}'),
    };
    final repetidos = [for (final a in bichos) if (ocupados.contains(codigoBrinco('${a['brinco']}'))) '${a['brinco']}'];
    if (repetidos.isNotEmpty) throw RegistroDuplicado('A outra fazenda já tem os brincos: ${repetidos.join(', ')}.');
    final origemNome = '${_reg('propriedades', pid)?['nome'] ?? 'outra fazenda'}';
    final destinoNome = '${_reg('propriedades', destino)?['nome'] ?? 'outra fazenda'}';
    final brincos = bichos.map((a) => '${a['brinco']}').join(', ');
    final id = novoId(), entrada = novoId();
    final dia = '${saida['data'] ?? _hoje()}'.padRight(10).substring(0, 10).trim();
    final m = _Mudancas()
      ..gravar('saidas', {
        ...saida,
        'id': id,
        'tipo': 'Transferência',
        'quantidade': bichos.length,
        'propriedade_id': pid,
        'destino': destinoNome,
        'interna_para': destino,
        'entrada_id': entrada,
        'brincos': brincos,
        'animal_ids': [for (final a in bichos) a['id']],
        'onde_estavam': [for (final a in bichos) {'id': a['id'], 'lote_id': a['lote_id'], 'piquete_id': a['piquete_id'], 'movimentos': a['movimentos']}],
      })
      ..gravar('entradas', {
        'id': entrada,
        'tipo': 'Transferência',
        'data': saida['data'],
        'quantidade': bichos.length,
        'propriedade_id': destino,
        'peso_total': saida['peso_total'],
        'origem': origemNome,
        'gta': saida['gta'],
        'obs': saida['obs'],
        'interna_de': pid,
        'saida_id': id,
        'brincos': brincos,
      });
    _saidaDosPastos(m, bichos, saida['data'], id);
    for (final a in bichos) {
      final mud = {'lote_id': lote, 'piquete_id': piquete};
      m.mesclar('animais', a['id']!, {'propriedade_id': destino, ...mud, ...?_comMovimento(a, mud, dia)});
    }
    if (piquete != null && podeGravar('pastagens')) {
      m.gravar('pastagens', {..._movimento(piquete, dia, 'Entrada de animais', bichos), 'saida_id': id});
    }
    m.enviar();
    return id;
  }

  /// O animal emprestado voltou ou o desaparecido foi achado: volta a ficar
  /// ativo e a saída fica na lista como histórico ("voltou em").
  static Future<void> voltarAoRebanho(int saidaId, String data) async {
    final animais = _todos('animais').where((x) => _int(x['saida_id']) == saidaId).toList();
    for (final a in animais) {
      _checarAnimal({...a, 'status': 'Ativo'});
    }
    final m = _Mudancas();
    for (final a in animais) {
      // Volta para o pasto em que estava, se ele ainda existe.
      final pasto = _reg('piquetes', a['piquete_antes']) == null ? null : a['piquete_antes'];
      // No histórico, o pasto para no dia da saída e recomeça na volta.
      final la = {...a, 'piquete_id': a['piquete_antes']};
      final fora = {...la, ...?_comMovimento(la, {'piquete_id': null}, '${_reg('saidas', saidaId)?['data'] ?? data}'), 'piquete_id': null};
      m.mesclar('animais', a['id']!, {
        'status': 'Ativo',
        'saida_id': null,
        'piquete_id': pasto,
        'piquete_antes': null,
        if (a['piquete_antes'] != null) 'movimentos': _comMovimento(fora, {'piquete_id': pasto}, data)?['movimentos'] ?? fora['movimentos'],
      });
    }
    _saidaDosPastos(m, [for (final a in animais) ?_reg('animais', a['id'])], data, saidaId, tipo: 'Entrada de animais');
    m.mesclar('saidas', saidaId, {
      'voltou_em': data,
      'brincos': animais.map((a) => '${a['brinco']}').join(', '),
      'animal_ids': [for (final a in animais) a['id']],
    });
    m.enviar();
  }

  /// Desfaz a transferência entre fazendas: os animais voltam para esta
  /// propriedade e somem a saída daqui e a entrada de lá.
  static Future<void> desfazerTransferencia(int saidaId) async {
    final s = _reg('saidas', saidaId);
    final destino = _int(s?['interna_para']);
    if (s == null || destino == null) return;
    final ids = {for (final x in (s['animal_ids'] as List?) ?? const []) _int(x)};
    final estavam = {for (final x in (s['onde_estavam'] as List?) ?? const []) if (x is Map) _int(x['id']): x};
    // Transferências antigas não guardavam os ids: acha pelos brincos.
    final brincos = {for (final b in '${s['brincos'] ?? ''}'.split(',')) if (b.trim().isNotEmpty) codigoBrinco(b.trim())};
    final m = _Mudancas();
    for (final a in _todos('animais')) {
      final dela = ids.isEmpty ? brincos.contains(codigoBrinco('${a['brinco']}')) && a['status'] == 'Ativo' : ids.contains(_int(a['id']));
      if (dela && _int(a['propriedade_id']) == destino) {
        // Volta para o lote e o pasto em que estava, se ainda existem.
        final onde = estavam[_int(a['id'])];
        m.mesclar('animais', a['id']!, {
          'propriedade_id': _int(s['propriedade_id']),
          'lote_id': _reg('lotes', onde?['lote_id']) == null ? null : onde!['lote_id'],
          'piquete_id': _reg('piquetes', onde?['piquete_id']) == null ? null : onde!['piquete_id'],
          if (onde != null && onde.containsKey('movimentos')) 'movimentos': onde['movimentos'],
        });
      }
    }
    _desfazerPastos(m, saidaId);
    if (_int(s['entrada_id']) != null) m.apagar('entradas', _int(s['entrada_id'])!);
    m.apagar('saidas', saidaId);
    m.enviar();
  }

  /// Corrige data, peso, GTA e observação da transferência (aqui e lá).
  static Future<void> corrigirTransferencia(int saidaId, Reg dados) async {
    final s = _reg('saidas', saidaId);
    if (s == null) return;
    final m = _Mudancas()..mesclar('saidas', saidaId, dados);
    if (dados['data'] is String) {
      final antes = '${s['data'] ?? ''}'.padRight(10).substring(0, 10), depois = dados['data'] as String;
      _dataDosPastos(m, saidaId, depois);
      // O histórico de pasto dos animais acompanha.
      for (final id in (s['animal_ids'] as List?) ?? const []) {
        final movs = _reg('animais', id)?['movimentos'];
        if (movs is! List || antes == depois) continue;
        m.mesclar('animais', id as Object, {
          'movimentos': [for (final x in movs) x is Map && '${x['data']}'.startsWith(antes) ? {...x, 'data': depois} : x],
        });
      }
    }
    if (_int(s['entrada_id']) != null && _reg('entradas', s['entrada_id']) != null) {
      m.mesclar('entradas', _int(s['entrada_id'])!, dados);
    }
    m.enviar();
  }

  /// Exclui a saída e devolve os animais ao rebanho ativo.
  /// Lança [RegistroDuplicado] se algum animal voltaria a ficar ativo com o
  /// brinco de outro animal ativo (por exemplo, o brinco foi reaproveitado).
  static Future<void> excluirSaida(int id) async {
    final animais = _todos('animais').where((x) => _int(x['saida_id']) == id).toList();
    for (final a in animais) {
      _checarAnimal({...a, 'status': 'Ativo'});
    }
    final apagado = _reg('saidas', id);
    final m = _Mudancas();
    for (final a in animais) {
      // Volta para o pasto em que estava, se ele ainda existe.
      final pasto = _reg('piquetes', a['piquete_antes']) == null ? null : a['piquete_antes'];
      m.mesclar('animais', a['id']!, {'status': 'Ativo', 'saida_id': null, 'piquete_id': pasto, 'piquete_antes': null});
    }
    for (final p in _todos('pesagens')) {
      if (_int(p['saida_id']) == id) m.apagar('pesagens', p['id']!);
    }
    _desfazerPastos(m, id);
    m.apagar('saidas', id);
    final antes = Map.of(m._antes);
    m.enviar();
    if (apagado != null && m.foi) aoExcluir?.call('saidas', apagado, antes);
  }

  // ---------- Entradas (compras, transferências...) ----------

  static Future<List<Reg>> entradas() async {
    final brincos = <int, List<String>>{};
    for (final a in _todos('animais')) {
      final e = _int(a['entrada_id']);
      if (e != null) brincos.putIfAbsent(e, () => []).add('${a['brinco']}');
    }
    return [
      for (final e in _todos('entradas'))
        if (_int(e['propriedade_id']) == pid) {...e, 'brincos': brincos[_int(e['id'])]?.join(', ') ?? e['brincos']},
    ]..sort((x, y) {
        final c = _comparaDataDesc(x['data'], y['data']);
        return c != 0 ? c : _comparaId(y['id'], x['id']);
      });
  }

  /// Cadastra os animais que chegaram (um por brinco) com os dados comuns em
  /// [animal] e registra a entrada. Com peso total, cada animal ganha uma
  /// pesagem de entrada com o peso médio.
  static Future<int> registrarEntrada(Reg entrada, List<String> brincos, Reg animal) async {
    final lista = [for (final b in brincos) b.trim()]..removeWhere((b) => b.isEmpty);
    final vistos = <String>{};
    for (final b in lista) {
      if (!vistos.add(codigoBrinco(b))) throw RegistroDuplicado('O brinco $b foi digitado duas vezes ("01" e "1" são o mesmo).');
    }
    final id = novoId();
    final data = '${entrada['data'] ?? _hoje()}';
    final peso = entrada['peso_total'];
    final pesoMedio = peso is num && peso > 0 && lista.isNotEmpty ? peso / lista.length : null;
    final novos = [
      for (final b in lista)
        <String, Object?>{
          ...animal,
          'id': novoId(),
          'brinco': b,
          'propriedade_id': pid,
          'origem': entrada['tipo'] == 'Compra' ? 'Compra' : 'Outro',
          'entrada_id': id,
          'status': 'Ativo',
          'criado_em': DateTime.now().toIso8601String(),
        },
    ];
    for (final a in novos) {
      _checarAnimal(a);
    }
    final m = _Mudancas()
      ..gravar('entradas', {...entrada, 'id': id, 'data': data, 'quantidade': lista.length, 'propriedade_id': pid});
    for (final a in novos) {
      m.gravar('animais', a);
      if (pesoMedio != null) {
        m.gravar('pesagens', {'id': novoId(), 'animal_id': a['id'], 'data': data, 'peso': pesoMedio, 'evento': 'Entrada'});
      }
    }
    m.enviar();
    return id;
  }

  /// Exclui a entrada. Com [apagarAnimais], apaga também os animais que
  /// chegaram nela (e o histórico deles); sem, eles continuam no rebanho.
  static Future<void> excluirEntrada(int id, {bool apagarAnimais = false}) async {
    final apagado = _reg('entradas', id);
    final m = _Mudancas();
    if (apagarAnimais) {
      // Só os que ainda estão no rebanho: os vendidos ou mortos ficam ligados às saídas.
      for (final a in _todos('animais').where((x) => _int(x['entrada_id']) == id && x['status'] == 'Ativo')) {
        _apagarCascata(m, 'animais', _int(a['id'])!);
      }
    }
    _apagarCascata(m, 'entradas', id);
    final antes = Map.of(m._antes);
    m.enviar();
    if (apagado != null && m.foi) aoExcluir?.call('entradas', apagado, antes);
  }

  // ---------- Backup ----------

  /// Texto com todos os dados (todas as propriedades). Síncrono de propósito:
  /// o navegador só deixa copiar para a área de transferência logo após o toque.
  /// [documentos]: comprovantes, notas e documentos lidos por lerAnexosDoBackup.
  static String exportarJson({bool comFotos = true, List<Reg> documentos = const []}) {
    final dados = <String, Object?>{};
    for (final t in tabelas) {
      if (t == 'config') {
        // Patrimônio, LCDPR, calendário sanitário e parâmetros vão junto;
        // a fila do dia e o aviso do plano são do momento e ficam de fora.
        dados[t] = [
          if (prop.value != null) {'chave': 'propriedade', 'valor': '$pid'},
          for (final c in _todos('config'))
            if (!_configDoMomento.contains(c['id'])) c,
        ];
      } else {
        dados[t] = _todos(t)..sort((a, b) => _comparaId(a['id'], b['id']));
      }
    }
    return jsonEncode({
      'app': 'eito_gestao_rural',
      'versao': 2,
      'gerado_em': DateTime.now().toIso8601String(),
      'tabelas': dados,
      if (comFotos)
        'fotos': [
          for (final e in _fotos.entries)
            // Vai junto a assinatura dos recibos (da venda e do funcionário).
            if (e.value != null && _temDonoDaFoto(e.key))
              {'animal_id': e.key, 'imagem': e.value},
        ],
      if (documentos.isNotEmpty) 'documentos': documentos,
    });
  }

  /// A foto (ou a assinatura) é de um registro que ainda existe?
  static bool _temDonoDaFoto(int id) =>
      const ['animais', 'ocorrencias', 'diario', 'saidas', 'pagamentos_func', 'custos', 'contas'].any((t) => _reg(t, id) != null);

  /// O que há no backup, para conferir antes de restaurar. Lança
  /// [FormatException] se o texto não for um backup do Eito.
  static ({String geradoEm, int animais, int fotos, int documentos}) conferirBackup(String texto) {
    Object? m;
    try {
      m = jsonDecode(texto);
    } on FormatException {
      throw const FormatException('O arquivo não é um backup do Eito ou está cortado.');
    }
    if (m is! Map || m['tabelas'] is! Map || (m['app'] != 'caderneta_rebanho' && m['app'] != 'eito_gestao_rural')) {
      throw const FormatException('Este arquivo não é um backup do Eito Gestão.');
    }
    final docs = (m['documentos'] as List?) ?? const [];
    return (
      geradoEm: '${m['gerado_em'] ?? ''}',
      animais: (((m['tabelas'] as Map)['animais'] as List?) ?? const []).length,
      fotos: ((m['fotos'] as List?) ?? const []).length,
      documentos: docs.where((d) => d is Map && d['dados'] is Map && (d['dados'] as Map)['partes'] != null).length,
    );
  }

  static const _configDoMomento = {'fila', 'plano_aviso'};

  /// Substitui todos os dados (na nuvem e no aparelho) pelos do backup.
  /// Aceita também backups da versão antiga (APK). Retorna o nº de animais.
  static Future<int> importarJson(String texto) async {
    final mapa = jsonDecode(texto) as Map<String, dynamic>;
    if (mapa['app'] != 'caderneta_rebanho' && mapa['app'] != 'eito_gestao_rural') {
      throw const FormatException('Este texto não é um backup do Eito Gestão.');
    }
    final tabelasBackup = mapa['tabelas'] as Map<String, dynamic>;
    final versao = _int(mapa['versao']) ?? 1;

    final novos = <String, List<Reg>>{};
    int? propriedadeEscolhida;
    final configs = <Reg>[];
    for (final t in tabelas) {
      final linhas = (tabelasBackup[t] as List? ?? const [])
          .map((l) => _normalizar(Map<String, dynamic>.from(l as Map)))
          .toList();
      // config_fin tem chaves de texto como o config (backups antigos trazem
      // o LCDPR e o patrimônio no config): os dois vão para a mesma lista.
      if (t == 'config' || t == 'config_fin') {
        for (final l in linhas) {
          if (l['chave'] == 'propriedade') {
            propriedadeEscolhida = _int(l['valor']);
          } else if (l['id'] is String && !_configDoMomento.contains(l['id'])) {
            configs.add(l);
          }
        }
        continue;
      }
      novos[t] = [for (final l in linhas) if (_int(l['id']) != null) l];
    }

    if (versao < 2) {
      // Backup antigo, sem propriedades: põe tudo numa propriedade padrão.
      final p = novoId();
      novos['propriedades'] = [
        {'id': p, 'nome': 'Minha propriedade'}
      ];
      for (final a in novos['animais']!) {
        a['propriedade_id'] = p;
      }
      for (final s in novos['saidas']!) {
        s['propriedade_id'] = p;
      }
      final lotesPorNome = <String, int>{};
      for (final a in novos['animais']!) {
        final nome = '${a['lote'] ?? ''}'.trim();
        if (nome.isEmpty) continue;
        a['lote_id'] = lotesPorNome.putIfAbsent(nome, () {
          final lid = novoId();
          novos['lotes']!.add({'id': lid, 'propriedade_id': p, 'nome': nome, 'data_inicial': _hoje()});
          return lid;
        });
      }
      propriedadeEscolhida = p;
    }

    final m = _Mudancas();
    for (final t in tabelas) {
      if (t == 'config' || t == 'config_fin') continue;
      final ficam = {for (final l in novos[t]!) '${_int(l['id'])}'};
      for (final antigo in _todos(t)) {
        if (!ficam.contains('${antigo['id']}')) m.apagar(t, antigo['id']!);
      }
      for (final l in novos[t]!) {
        m.gravar(t, {...l, 'id': _int(l['id'])});
      }
    }
    for (final c in configs) {
      final fin = configFinanceira.contains(c['id']);
      m.gravar(fin ? 'config_fin' : 'config', c);
      if (fin && podeApagarConfig && _reg('config', c['id']!) != null) m.apagar('config', c['id']!);
    }
    m.enviar();

    // Fotos uma a uma: cada uma pesa e o lote do Firestore tem limite de tamanho.
    for (final f in (mapa['fotos'] as List?) ?? const []) {
      final foto = Map<String, dynamic>.from(f as Map);
      final id = _int(foto['animal_id']);
      if (id != null && foto['imagem'] is String) await salvarFoto(id, foto['imagem'] as String);
    }

    if (_todos('propriedades').isEmpty) {
      await inserir('propriedades', {'nome': 'Minha propriedade'});
    }
    final escolhida = propriedadeEscolhida != null && _reg('propriedades', propriedadeEscolhida) != null
        ? propriedadeEscolhida
        : _int((_todos('propriedades')..sort((a, b) => _comparaNome(a['nome'], b['nome']))).first['id'])!;
    await selecionarPropriedade(escolhida);
    _avisar();
    return novos['animais']!.length;
  }
}

/// Converte a dose digitada no manejo ("5 ml", "100 g", "2 doses", "5") para a
/// [unidade] do insumo (kg, dose, ml ou un). Sem unidade escrita, vale a do
/// insumo. Devolve null quando não dá para converter (ex.: "5 ml" de uma
/// vacina contada em doses ou frascos): aí vale a dose cadastrada no insumo.
double? doseNaUnidade(String texto, String unidade) {
  final m = RegExp(r'(\d+(?:[.,]\d+)?)\s*([a-zA-Zµ]*)').firstMatch(texto.trim().toLowerCase());
  if (m == null) return null;
  final n = double.tryParse(m[1]!.replaceAll(',', '.'));
  if (n == null) return null;
  final u = m[2]!;
  final volume = switch (u) { 'ml' || 'cc' || 'cm' => 1.0, 'l' || 'lt' || 'litro' || 'litros' => 1000.0, _ => null };
  final massa = switch (u) { 'g' || 'gr' || 'grama' || 'gramas' => 0.001, 'kg' || 'quilo' || 'quilos' => 1.0, 'mg' => 0.000001, _ => null };
  final doses = u.startsWith('dose');
  if (u.isEmpty) return n;
  return switch (unidade) {
    'ml' => volume == null ? null : n * volume,
    'kg' => massa == null ? null : n * massa,
    'dose' => doses ? n : null,
    _ => null,
  };
}
