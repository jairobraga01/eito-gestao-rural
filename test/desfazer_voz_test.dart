import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/desfazer.dart';
import 'package:eito_gestao_rural/telas/atalhos_app.dart';
import 'package:eito_gestao_rural/telas/base.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  test('Desfazer volta só o que foi lançado depois da foto', () async {
    final vaca = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '7', 'sexo': 'F', 'status': 'Ativo'});
    final antiga = await Db.inserir('pesagens', {'animal_id': vaca, 'data': '2026-01-01', 'peso': 300});
    await pumpEventQueue();
    final foto = FotoLancamento.comecar();
    final nova = await Db.inserir('pesagens', {'animal_id': vaca, 'data': '2026-12-19', 'peso': 350});
    await Db.atualizar('animais', vaca, {'categoria': 'Vaca'});
    await pumpEventQueue();
    expect(foto.terminar(), greaterThanOrEqualTo(2));
    expect(await foto.desfazer(), greaterThanOrEqualTo(2));
    await pumpEventQueue();
    expect(Db.registro('pesagens', nova), isNull);
    expect(Db.registro('pesagens', antiga), isNotNull);
    expect(Db.registro('animais', vaca)?['categoria'], isNull);
  });

  test('voz: "abrir ..." e "mostrar a vaca ..." viram pedido de abrir tela', () {
    expect(pedidoDeAbrir('Abrir vacinação')?.secao, secSanidade);
    expect(pedidoDeAbrir('abrir a chuva')?.secao, secChuva);
    expect(pedidoDeAbrir('ir para vendas')?.secao, secVendas);
    expect(pedidoDeAbrir('mostrar a vaca 48')?.brinco, '48');
    expect(pedidoDeAbrir('brinco 45 peso 450'), isNull);
    expect(pedidoDeAbrir('abrir xyzw'), isNull);
  });
}
