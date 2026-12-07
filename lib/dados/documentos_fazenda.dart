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
Future<List<DocumentoFazenda>> documentosDoAnimal(int animalId) async {
  final q = await _col.where('animal_id', isEqualTo: animalId).get();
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

/// Anexa uma foto ou documento ao animal. Devolve o id.
Future<String> guardarDocumentoAnimal(int animalId, String campo,
    {required String nome, required String tipo, required Uint8List bytes}) async {
  if (bytes.length > limiteDocumento) {
    throw const FormatException('Arquivo maior que 8 MB. Reduza o PDF ou tire uma foto menor.');
  }
  final agora = DateTime.now();
  final id = 'a${animalId}_${campo}_${agora.microsecondsSinceEpoch}';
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
    'animal_id': animalId,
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

/// O anexo ficou no aparelho e sobe quando houver sinal.
class SemSinalAnexo implements Exception {
  const SemSinalAnexo();
}
