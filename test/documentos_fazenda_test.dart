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

  test('um anexo por ano em cada campo, com histórico', () async {
    final grande = Uint8List.fromList(List.generate(1500000, (i) => i % 251));
    await guardarDocumento(1, 'car', 2025, nome: 'car25.pdf', tipo: '', bytes: grande);
    await guardarDocumento(1, 'car', 2026, nome: 'car26.pdf', tipo: '', bytes: Uint8List.fromList([9]));
    await guardarDocumento(2, 'car', 2026, nome: 'outra.pdf', tipo: '', bytes: Uint8List.fromList([7]));
    final docs = await documentosDaPropriedade(1);
    expect([for (final d in docs['car']!) d.ano], [2026, 2025]);
    expect(docs['car']!.last.tipo, 'application/pdf');
    expect((await lerDocumento(1, 'car', 2025))!.bytes, grande);

    // Trocar o de 2025 por um menor apaga os pedaços que sobram.
    final pequeno = Uint8List.fromList([1, 2, 3]);
    await guardarDocumento(1, 'car', 2025, nome: 'novo.pdf', tipo: 'application/pdf', bytes: pequeno);
    expect((await lerDocumento(1, 'car', 2025))!.bytes, pequeno);
    final col = Db.banco.collection('usuarios').doc('teste').collection('documentos');
    expect((await col.get()).docs.length, 6);

    await apagarDocumentosDaPropriedade(1);
    expect(await documentosDaPropriedade(1), isEmpty);
    expect((await col.get()).docs.length, 2);
  });
}
