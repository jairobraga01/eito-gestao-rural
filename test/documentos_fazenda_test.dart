import 'dart:typed_data';

import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/documentos_fazenda.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  test('vários anexos por ano em cada campo, com histórico', () async {
    final grande = Uint8List.fromList(List.generate(1500000, (i) => i % 251));
    final a = await guardarDocumento(1, 'car', 2025, nome: 'car25.pdf', tipo: '', bytes: grande);
    await guardarDocumento(1, 'car', 2026, nome: 'car26.pdf', tipo: '', bytes: Uint8List.fromList([9]));
    await guardarDocumento(1, 'car', 2026, nome: 'recibo26.pdf', tipo: '', bytes: Uint8List.fromList([8]));
    await guardarDocumento(2, 'car', 2026, nome: 'outra.pdf', tipo: '', bytes: Uint8List.fromList([7]));
    final docs = await documentosDaPropriedade(1);
    expect([for (final d in docs['car']!) d.nome], ['car26.pdf', 'recibo26.pdf', 'car25.pdf']);
    expect(docs['car']!.last.tipo, 'application/pdf');
    expect((await lerDocumento(a))!.bytes, grande);

    await apagarDocumento(a);
    expect((await documentosDaPropriedade(1))['car']!.length, 2);
    final col = Db.banco.collection('usuarios').doc('teste').collection('documentos');
    expect((await col.get()).docs.length, 6);

    await apagarDocumentosDaPropriedade(1);
    expect(await documentosDaPropriedade(1), isEmpty);
    expect((await col.get()).docs.length, 2);
  });
}
