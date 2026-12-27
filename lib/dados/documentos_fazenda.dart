// Documentos da fazenda (CAR, DCR, CAFIR, CCIR, ITR) anexados no cadastro da
// propriedade, por ano (um ano pode ter vários arquivos), guardando o histórico. O arquivo vai
// em base64, em pedaços, na coleção `documentos` do dono (fora das tabelas
// sincronizadas: só é lido quando a pessoa abre o cadastro).

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'db.dart';

/// Documentos que aceitam anexo, na ordem da tela: chave → nome mostrado.
/// As chaves 'areas', 'nirf' e 'matricula' vêm da primeira versão (ITR, CAFIR e DCR).
const camposDocumento = {
  'ada': 'ADA (Ato Declaratório Ambiental)',
  'car': 'CAR (Cadastro Ambiental Rural)',
  'ccir': 'CCIR (INCRA)',
  'areas': 'ITR (declaração e recibo)',
  'nirf': 'CAFIR (Receita Federal)',
  'cnir': 'CNIR (dados do imóvel)',
  'matricula': 'DCR (Declaração para Cadastro Rural)',
  'cnd': 'Certidão Negativa de Débitos (tributos federais e dívida ativa da União) do imóvel rural',
  'mapa': 'Cadastro MAPA',
  'sisbi': 'SEMAD-SISBI',
  'atestado_brucelose': 'Atestado de vacinação da brucelose',
};

/// Tamanho máximo do arquivo anexado.
const limiteDocumento = 8 * 1024 * 1024;

// Cada documento do Firestore aceita 1 MiB; o pedaço fica bem abaixo.
const _pedaco = 700000;

class DocumentoFazenda {
  const DocumentoFazenda(
      {required this.id,
      required this.campo,
      required this.ano,
      required this.nome,
      required this.tipo,
      required this.tamanho});
  final String id;
  final String campo;
  final int ano;
  final String nome;
  final String tipo;
  final int tamanho;
}

CollectionReference<Map<String, dynamic>> get _col =>
    Db.banco.collection('usuarios').doc(Db.dono).collection('documentos');

/// Anexos da propriedade por campo, do ano mais novo para o mais antigo
/// (vários arquivos no mesmo ano ficam na ordem em que foram anexados).
Future<Map<String, List<DocumentoFazenda>>> documentosDaPropriedade(int propriedade) async {
  final q = await _col.where('propriedade_id', isEqualTo: propriedade).get();
  final r = <String, List<DocumentoFazenda>>{};
  final ordem = <String, String>{};
  for (final s in q.docs) {
    final d = s.data();
    final campo = '${d['campo']}';
    ordem[s.id] = '${d['criado'] ?? ''}';
    (r[campo] ??= []).add(DocumentoFazenda(
      id: s.id,
      campo: campo,
      ano: (d['ano'] as num?)?.toInt() ?? 0,
      nome: '${d['nome'] ?? 'documento'}',
      tipo: '${d['tipo'] ?? ''}',
      tamanho: (d['tamanho'] as num?)?.toInt() ?? 0,
    ));
  }
  for (final l in r.values) {
    l.sort((a, b) => b.ano != a.ano ? b.ano.compareTo(a.ano) : ordem[a.id]!.compareTo(ordem[b.id]!));
  }
  return r;
}

/// Anexa mais um arquivo ao [campo] no [ano] (um ano pode ter vários). Devolve o id.
Future<String> guardarDocumento(int propriedade, String campo, int ano,
    {required String nome, required String tipo, required Uint8List bytes}) async {
  if (bytes.length > limiteDocumento) {
    throw const FormatException('Arquivo maior que 8 MB. Reduza o PDF ou tire uma foto da página.');
  }
  final agora = DateTime.now();
  final id = 'p${propriedade}_${campo}_${ano}_${agora.microsecondsSinceEpoch}';
  final b64 = base64Encode(bytes);
  final partes = (b64.length / _pedaco).ceil();
  for (var i = 0; i < partes; i++) {
    final fim = (i + 1) * _pedaco;
    await _col.doc('${id}_p$i').set({'b64': b64.substring(i * _pedaco, fim > b64.length ? b64.length : fim)});
  }
  // O registro do anexo vai por último: só aparece com todos os pedaços gravados.
  await _col.doc(id).set({
    'propriedade_id': propriedade,
    'campo': campo,
    'ano': ano,
    'nome': nome,
    'tipo': tipo.isEmpty ? _tipoPeloNome(nome) : tipo,
    'tamanho': bytes.length,
    'partes': partes,
    'data': agora.toIso8601String().substring(0, 10),
    'criado': agora.toIso8601String(),
  });
  return id;
}

/// Lê o arquivo do anexo [id] (null se não houver).
Future<({String nome, String tipo, Uint8List bytes})?> lerDocumento(String id) async {
  final d = (await _col.doc(id).get()).data();
  if (d == null) return null;
  final partes = (d['partes'] as num?)?.toInt() ?? 0;
  final b = StringBuffer();
  for (var i = 0; i < partes; i++) {
    final p = (await _col.doc('${id}_p$i').get()).data();
    b.write(p?['b64'] ?? '');
  }
  return (nome: '${d['nome']}', tipo: '${d['tipo']}', bytes: base64Decode(b.toString()));
}

/// Tira o anexo [id].
Future<void> apagarDocumento(String id) async {
  final d = (await _col.doc(id).get()).data();
  final partes = (d?['partes'] as num?)?.toInt() ?? 0;
  for (var i = 0; i < partes; i++) {
    await _col.doc('${id}_p$i').delete();
  }
  await _col.doc(id).delete();
}

/// Apaga todos os anexos da propriedade (ao excluir a propriedade).
Future<void> apagarDocumentosDaPropriedade(int propriedade) async {
  for (final l in (await documentosDaPropriedade(propriedade)).values) {
    for (final d in l) {
      await apagarDocumento(d.id);
    }
  }
}

String _tipoPeloNome(String nome) {
  final n = nome.toLowerCase();
  if (n.endsWith('.pdf')) return 'application/pdf';
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  return 'application/octet-stream';
}

// ---------- Fotos e documentos do animal ----------

/// Tipos de anexo do animal: fotos extras e documentos.
const camposDocumentoAnimal = {
  'foto_lateral': 'Foto lateral',
  'foto_frente': 'Foto de frente',
  'marca': 'Marca a fogo',
  'gta': 'GTA',
  'registro': 'Registro genealógico (ABCZ)',
  'exame': 'Exame (andrológico, brucelose, tuberculose)',
  'nota': 'Nota fiscal de compra',
  'outro': 'Outro',
};

/// Anexos do animal, do mais novo para o mais antigo.
Future<List<DocumentoFazenda>> documentosDoAnimal(int animalId) => _anexosDe('animal_id', animalId);

/// Anexa uma foto ou documento ao animal. Devolve o id.
Future<String> guardarDocumentoAnimal(int animalId, String campo,
        {required String nome, required String tipo, required Uint8List bytes}) =>
    _guardarAnexo('animal_id', 'a', animalId, campo, nome: nome, tipo: tipo, bytes: bytes);

// ---------- Documentos da venda ----------

/// Documentos de cada venda (saída): GTA, nota fiscal e romaneio.
const camposDocumentoVenda = {
  'gta': 'GTA',
  'nota': 'Nota fiscal',
  'romaneio': 'Romaneio',
  'outro': 'Outro',
};

/// Anexos de uma morte (guardados como os da venda, pelo id da saída).
const camposDocumentoMorte = {
  'foto': 'Foto do animal',
  'laudo': 'Laudo do veterinário',
  'outro': 'Outro',
};

/// Anexos da venda, do mais novo para o mais antigo.
Future<List<DocumentoFazenda>> documentosDaVenda(int saidaId) => _anexosDe('saida_id', saidaId);

/// Anexa a foto ou o PDF da GTA, da nota ou do romaneio à venda. Devolve o id.
Future<String> guardarDocumentoVenda(int saidaId, String campo,
        {required String nome, required String tipo, required Uint8List bytes}) =>
    _guardarAnexo('saida_id', 'v', saidaId, campo, nome: nome, tipo: tipo, bytes: bytes);

/// Apaga os anexos da venda (ao excluir a venda).
Future<void> apagarDocumentosDaVenda(int saidaId) async {
  for (final d in await documentosDaVenda(saidaId)) {
    await apagarDocumento(d.id);
  }
}

// ---------- Documentos da compra ----------

/// Anexos da compra (entrada), do mais novo para o mais antigo. Mesmos tipos da venda.
Future<List<DocumentoFazenda>> documentosDaCompra(int entradaId) => _anexosDe('entrada_id', entradaId);

/// Anexa a foto ou o PDF da GTA, da nota ou do romaneio à compra. Devolve o id.
Future<String> guardarDocumentoCompra(int entradaId, String campo,
        {required String nome, required String tipo, required Uint8List bytes}) =>
    _guardarAnexo('entrada_id', 'c', entradaId, campo, nome: nome, tipo: tipo, bytes: bytes);

/// Apaga os anexos da compra (ao excluir a compra).
Future<void> apagarDocumentosDaCompra(int entradaId) async {
  for (final d in await documentosDaCompra(entradaId)) {
    await apagarDocumento(d.id);
  }
}

// ---------- Documentos da conta (recibo, nota, boleto, comprovante) ----------

const camposDocumentoConta = {
  'recibo': 'Recibo ou nota',
  'boleto': 'Boleto',
  'comprovante': 'Comprovante de pagamento',
  'outro': 'Outro',
};

Future<List<DocumentoFazenda>> documentosDaConta(int contaId) => _anexosDe('conta_id', contaId);

/// Contas que têm algum anexo, ao vivo. Lê só o registro de cada anexo, não o arquivo.
Stream<Set<int>> contasComAnexo() => _col
    .where('conta_id', isGreaterThan: 0)
    .snapshots()
    .map((q) => {for (final d in q.docs) if (d.data()['conta_id'] case final num id) id.toInt()});

/// Anexa a foto ou o PDF do recibo, do boleto ou do comprovante à conta.
Future<String> guardarDocumentoConta(int contaId, String campo,
        {required String nome, required String tipo, required Uint8List bytes}) =>
    _guardarAnexo('conta_id', 'k', contaId, campo, nome: nome, tipo: tipo, bytes: bytes);

Future<void> apagarDocumentosDaConta(int contaId) async {
  for (final d in await documentosDaConta(contaId)) {
    await apagarDocumento(d.id);
  }
}

Future<List<DocumentoFazenda>> _anexosDe(String chave, int dono) async {
  final q = await _col.where(chave, isEqualTo: dono).get();
  final r = [
    for (final s in q.docs)
      DocumentoFazenda(
        id: s.id,
        campo: '${s.data()['campo']}',
        ano: (s.data()['ano'] as num?)?.toInt() ?? 0,
        nome: '${s.data()['nome'] ?? 'documento'}',
        tipo: '${s.data()['tipo'] ?? ''}',
        tamanho: (s.data()['tamanho'] as num?)?.toInt() ?? 0,
      ),
  ];
  final criado = {for (final s in q.docs) s.id: '${s.data()['criado'] ?? ''}'};
  return r..sort((a, b) => criado[b.id]!.compareTo(criado[a.id]!));
}

Future<String> _guardarAnexo(String chave, String prefixo, int dono, String campo,
    {required String nome, required String tipo, required Uint8List bytes}) async {
  if (bytes.length > limiteDocumento) {
    throw const FormatException('Arquivo maior que 8 MB. Reduza o PDF ou tire uma foto menor.');
  }
  final agora = DateTime.now();
  final id = '$prefixo${dono}_${campo}_${agora.microsecondsSinceEpoch}';
  final b64 = base64Encode(bytes);
  final partes = (b64.length / _pedaco).ceil();
  // Sem esperar a nuvem peça por peça (na web o await só termina com sinal):
  // grava tudo no aparelho e espera a confirmação no máximo 15 s.
  final envios = <Future<void>>[];
  for (var i = 0; i < partes; i++) {
    final fim = (i + 1) * _pedaco;
    envios.add(_col.doc('${id}_p$i').set({'b64': b64.substring(i * _pedaco, fim > b64.length ? b64.length : fim)}));
  }
  envios.add(_col.doc(id).set({
    chave: dono,
    'campo': campo,
    'ano': agora.year,
    'nome': nome,
    'tipo': tipo.isEmpty ? _tipoPeloNome(nome) : tipo,
    'tamanho': bytes.length,
    'partes': partes,
    'data': agora.toIso8601String().substring(0, 10),
    'criado': agora.toIso8601String(),
  }));
  final todos = Future.wait(envios);
  try {
    await todos.timeout(const Duration(seconds: 15));
  } on TimeoutException {
    todos.ignore(); // sobe quando o sinal voltar
    throw const SemSinalAnexo();
  }
  return id;
}

// ---------- Cópia de segurança ----------

/// Quantos anexos a conta tem e quanto pesam. Lê só o registro de cada um. Null sem sinal.
Future<({int quantos, int bytes})?> tamanhoDosAnexos() async {
  try {
    final q = await _col.where('partes', isGreaterThan: 0).get();
    return (quantos: q.docs.length, bytes: q.docs.fold<int>(0, (s, d) => s + ((d.data()['tamanho'] as num?)?.toInt() ?? 0)));
  } catch (_) {
    return null;
  }
}

/// Todos os anexos (registros e pedaços dos arquivos), para a cópia de segurança.
Future<List<Reg>> lerAnexosDoBackup() async => [
      for (final d in (await _col.get()).docs) {'id': d.id, 'dados': d.data()},
    ];

/// Volta os anexos do backup [texto]. Os que já estão na conta ficam. Devolve
/// quantos arquivos voltaram.
Future<int> restaurarAnexos(String texto) async {
  final lista = (jsonDecode(texto) as Map)['documentos'];
  if (lista is! List) return 0;
  var n = 0;
  // Os pedaços antes do registro: o anexo só aparece com o arquivo inteiro.
  bool registro(Object? x) => x is Map && x['dados'] is Map && (x['dados'] as Map)['partes'] != null;
  for (final x in [...lista.where((x) => !registro(x)), ...lista.where(registro)]) {
    if (x is! Map || x['dados'] is! Map || !RegExp(r'^\w+$').hasMatch('${x['id']}')) continue;
    final envio = _col.doc('${x['id']}').set(Map<String, dynamic>.from(x['dados'] as Map));
    // Sem sinal fica no aparelho e sobe depois: não segura a restauração.
    await envio.timeout(const Duration(seconds: 15), onTimeout: () => envio.ignore());
    if (registro(x)) n++;
  }
  return n;
}

/// O anexo ficou no aparelho e sobe quando houver sinal.
class SemSinalAnexo implements Exception {
  const SemSinalAnexo();
}
