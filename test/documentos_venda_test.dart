import 'dart:typed_data';

import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/documentos_fazenda.dart';
import 'package:eito_gestao_rural/telas/anexos.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  test('GTA, nota e romaneio ficam na venda e na compra certas', () async {
    final gta = await guardarDocumentoVenda(7, 'gta', nome: 'gta.pdf', tipo: '', bytes: Uint8List.fromList([1, 2]));
    await guardarDocumentoVenda(7, 'romaneio', nome: 'romaneio.jpg', tipo: 'image/jpeg', bytes: Uint8List.fromList([3]));
    await guardarDocumentoCompra(7, 'nota', nome: 'nf.pdf', tipo: '', bytes: Uint8List.fromList([4]));
    await guardarDocumentoAnimal(7, 'gta', nome: 'animal.pdf', tipo: '', bytes: Uint8List.fromList([5]));

    final venda = await documentosDaVenda(7);
    expect({for (final d in venda) d.campo}, {'gta', 'romaneio'});
    expect(venda.firstWhere((d) => d.campo == 'gta').tipo, 'application/pdf');
    expect((await lerDocumento(gta))!.bytes, [1, 2]);
    expect([for (final d in await documentosDaCompra(7)) d.nome], ['nf.pdf']);
    expect([for (final d in await documentosDoAnimal(7)) d.nome], ['animal.pdf']);
    expect(await documentosDaVenda(8), isEmpty);

    await apagarDocumentosDaVenda(7);
    expect(await documentosDaVenda(7), isEmpty);
    expect((await documentosDaCompra(7)).length, 1);
    await apagarDocumentosDaCompra(7);
    expect(await documentosDaCompra(7), isEmpty);
    expect((await documentosDoAnimal(7)).length, 1);
  });

  testWidgets('tela de documentos da venda lista e oferece GTA, nota e romaneio', (tester) async {
    await tester.runAsync(() => guardarDocumentoVenda(3, 'nota', nome: 'nf-123.pdf', tipo: '', bytes: Uint8List.fromList([1])));
    await tester.pumpWidget(const MaterialApp(home: DocumentosVendaPage(saidaId: 3)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('Nota fiscal'), findsOneWidget);
    expect(find.textContaining('nf-123.pdf'), findsOneWidget);
    await tester.tap(find.text('Anexar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('anexo-gta')), findsOneWidget);
    expect(find.byKey(const Key('anexo-romaneio')), findsOneWidget);
  });
}
