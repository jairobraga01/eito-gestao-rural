import 'package:eito_gestao_rural/dados/ajuda_telas.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/lixeira.dart';
import 'package:eito_gestao_rural/telas/base.dart';
import 'package:eito_gestao_rural/util/util.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    await Lixeira.ligar();
    Lixeira.esvaziar();
  });
  tearDown(Db.encerrar);

  test('Lixeira: animal apagado volta com as pesagens', () async {
    final vaca = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '12', 'sexo': 'F', 'status': 'Ativo'});
    final pes = await Db.inserir('pesagens', {'animal_id': vaca, 'data': '2026-12-01', 'peso': 420});
    await pumpEventQueue();
    await Db.excluir('animais', vaca);
    await pumpEventQueue();
    expect(Db.registro('animais', vaca), isNull);
    expect(Db.registro('pesagens', pes), isNull);
    expect(Lixeira.itens.value, hasLength(1));
    expect(Lixeira.itens.value.first.titulo, contains('12'));
    expect(await Lixeira.restaurar(Lixeira.itens.value.first), greaterThanOrEqualTo(2));
    await pumpEventQueue();
    expect(Db.registro('animais', vaca)?['brinco'], '12');
    expect(Db.registro('pesagens', pes)?['peso'], 420);
    expect(Lixeira.itens.value, isEmpty);
  });

  testWidgets('o aviso "Apagado… Desfazer" some sozinho', (t) async {
    await t.pumpWidget(MaterialApp(scaffoldMessengerKey: mensageiro, home: const Scaffold()));
    final id = await Db.inserir('chuvas', {'propriedade_id': Db.pid, 'data': '2026-12-01', 'mm': 10});
    await Db.excluir('chuvas', id);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Desfazer'), findsOneWidget);
    await t.pump(const Duration(seconds: 9));
    await t.pumpAndSettle();
    expect(find.text('Desfazer'), findsNothing);
  });

  test('Desfazer não enche a lixeira', () async {
    final id = await Db.inserir('chuvas', {'propriedade_id': Db.pid, 'data': '2026-12-01', 'mm': 10});
    await Db.excluir('chuvas', id, lixeira: false);
    expect(Lixeira.itens.value, isEmpty);
  });

  test('ajuda de cada tela do menu usa o nome que aparece', () {
    for (final t in ['Painel', 'Animais', 'Pesagem', 'Gado vendido', 'Minhas fazendas', 'Números da fazenda']) {
      expect(ajudaDaTela(t), isNotNull, reason: t);
    }
    expect(ajudaDaTela('Tela que não existe'), isNull);
    // Toda chave da ajuda é um nome de tela que existe no menu ou um título de página conhecido.
    final nomes = {for (final i in itensMenu) i.$1, 'Gado vendido', 'Mortes', 'Outras Causas', 'Mapa da fazenda'};
    for (final k in ajudaTelas.keys) {
      expect(nomes.contains(k), isTrue, reason: k);
    }
  });

  testWidgets('tela vazia mostra o botão do primeiro passo', (t) async {
    var tocou = false;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: Vazio('Nenhum animal.', botao: 'Cadastrar o primeiro animal', onBotao: () => tocou = true))));
    await t.tap(find.text('Cadastrar o primeiro animal'));
    expect(tocou, isTrue);
  });
}
