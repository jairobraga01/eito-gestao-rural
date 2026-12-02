// Documentos da fazenda (CAR, DCR, CAFIR, CCIR, ITR) anexados no cadastro da
// propriedade, um por ano em cada campo, guardando o histórico. O arquivo vai
// em base64, em pedaços, na coleção `documentos` do dono (fora das tabelas
// sincronizadas: só é lido quando a pessoa abre o cadastro).

import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'db.dart';

/// Campos do cadastro que aceitam anexo: chave → nome mostrado.
const camposDocumento = {
  'car': 'CAR',
  'matricula': 'Matrícula / DCR',
  'nirf': 'NIRF / CIB (CAFIR)',
  'ccir': 'CCIR',
  'areas': 'Áreas (ITR / ADA)',
};

/// Tamanho máximo do arquivo anexado.
const limiteDocumento = 8 * 1024 * 1024;

// Cada documento do Firestore aceita 1 MiB; o pedaço fica bem abaixo.
const _pedaco = 700000;

class DocumentoFazenda {
  const DocumentoFazenda(
      {required this.campo, required this.ano, required this.nome, required this.tipo, required this.tamanho});
  final String campo;
  final int ano;
  final String nome;
  final String tipo;
  final int tamanho;
}

String _id(int propriedade, String campo, int ano) => 'p${propriedade}_${campo}_$ano';

CollectionReference<Map<String, dynamic>> get _col => Db.banco.collection('usuarios').doc(Db.dono).collection('documentos');

/// Anexos da propriedade por campo, do ano mais novo para o mais antigo.
Future<Map<String, List<DocumentoFazenda>>> documentosDaPropriedade(int propriedade) async {
  final q = await _col.where('propriedade_id', isEqualTo: propriedade)
      .get();
  final r = <String, List<DocumentoFazenda>>{};
  for (final s in q.docs) {
    final d = s.data();
    final campo = '${d['campo']}';
    (r[campo] ??= []).add(DocumentoFazenda(
      campo: campo,
      ano: (d['ano'] as num?)?.toInt() ?? 0,
      nome: '${d['nome'] ?? 'documento'}',
      tipo: '${d['tipo'] ?? ''}',
      tamanho: (d['tamanho'] as num?)?.toInt() ?? 0,
    ));
  }
  for (final l in r.values) {
    l.sort((a, b) => b.ano.compareTo(a.ano));
  }
  return r;
}

/// Guarda o anexo do [campo] no [ano] (troca o que já houver nesse ano).
Future<void> guardarDocumento(int propriedade, String campo, int ano,
    {required String nome, required String tipo, required Uint8List bytes}) async {
  if (bytes.length > limiteDocumento) {
    throw const FormatException('Arquivo maior que 8 MB. Reduza o PDF ou tire uma foto da página.');
  }
  final id = _id(propriedade, campo, ano);
  final b64 = base64Encode(bytes);
  final partes = (b64.length / _pedaco).ceil();
  // Apaga pedaços que sobrariam de um arquivo maior trocado por um menor.
  final antigo = (await _col.doc(id).get()).data();
  final antigas = (antigo?['partes'] as num?)?.toInt() ?? 0;
  for (var i = 0; i < partes; i++) {
    final fim = (i + 1) * _pedaco;
    await _col.doc('${id}_p$i').set({'b64': b64.substring(i * _pedaco, fim > b64.length ? b64.length : fim)});
  }
  for (var i = partes; i < antigas; i++) {
    await _col.doc('${id}_p$i').delete();
  }
  await _col.doc(id).set({
    'propriedade_id': propriedade,
    'campo': campo,
    'ano': ano,
    'nome': nome,
    'tipo': tipo.isEmpty ? _tipoPeloNome(nome) : tipo,
    'tamanho': bytes.length,
    'partes': partes,
    'data': DateTime.now().toIso8601String().substring(0, 10),
  });
}

/// Lê o arquivo do [campo] no [ano] (null se não houver).
Future<({String nome, String tipo, Uint8List bytes})?> lerDocumento(int propriedade, String campo, int ano) async {
  final id = _id(propriedade, campo, ano);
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

/// Tira o anexo do [campo] no [ano].
Future<void> apagarDocumento(int propriedade, String campo, int ano) async {
  final id = _id(propriedade, campo, ano);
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
      await apagarDocumento(propriedade, d.campo, d.ano);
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
