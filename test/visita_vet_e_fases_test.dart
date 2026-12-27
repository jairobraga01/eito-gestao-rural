import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dia_a_dia.dart' show doDiario;
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/dados/visita_vet.dart';
import 'package:eito_gestao_rural/telas/dia_a_dia.dart';
import 'package:eito_gestao_rural/telas/visita_vet.dart';
import 'package:eito_gestao_rural/tema.dart';
import 'package:eito_gestao_rural/util/util.dart' show hojeIso, somaDias;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  Future<void> cadastrar(String nome, {String funcao = 'Veterinário', bool ativo = true}) =>
      salvarFuncionario({'nome': nome, 'funcao': funcao, 'vinculo': vinculoPrestador, 'ativo': ativo});

  Future<void> abrir(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: temaEito(), home: const VisitaVetFormPage()));
    await t.pumpAndSettle();
  }

  test('nomes: cadastrados ativos desta fazenda, depois a equipe e os já usados, sem repetir', () async {
    await cadastrar('Dr. Paulo Lima');
    await cadastrar('Ana Souza', funcao: 'médica veterinária');
    await cadastrar('Zé do Frete', funcao: 'Fretista');
    await cadastrar('Dr. Antigo', ativo: false);
    await Db.inserir('funcionarios', {'propriedade_id': 999, 'nome': 'De Outra', 'funcao': 'Veterinário', 'vinculo': vinculoPrestador});
    await Db.inserir('protocolos', {'propriedade_id': Db.pid, 'nome': 'Lote 1', 'veterinario': 'dr. paulo lima'});
    await Db.inserir('protocolos', {'propriedade_id': Db.pid, 'nome': 'Lote 2', 'veterinario': 'Dra. Rita'});
    await pumpEventQueue();
    expect(veterinariosCadastrados(), ['Ana Souza', 'Dr. Paulo Lima']);
    expect(nomesDeVeterinario(daEquipe: ['Carlos']), ['Ana Souza', 'Dr. Paulo Lima', 'Carlos', 'Dra. Rita']);
  });

  testWidgets('marcar visita: escolhe na seta um dos cadastrados e salva', (t) async {
    await cadastrar('Dr. Paulo Lima');
    await cadastrar('Ana Souza');
    await abrir(t);
    await t.tap(find.byTooltip('Escolher Veterinário'));
    await t.pumpAndSettle();
    expect(find.text('Ana Souza'), findsOneWidget);
    await t.tap(find.text('Dr. Paulo Lima').last);
    await t.pumpAndSettle();
    await t.tap(find.text('SALVAR'));
    await t.pumpAndSettle();
    expect(doDiario('visita_vet').single['veterinario'], 'Dr. Paulo Lima');
  });

  testWidgets('atalhos da data da visita: Hoje e Amanhã', (t) async {
    await abrir(t);
    expect(find.text('Ontem'), findsNothing);
    await t.tap(find.text('Hoje'));
    await t.pumpAndSettle();
    await t.tap(find.text('Amanhã'));
    await t.pumpAndSettle();
    await t.tap(find.text('SALVAR'));
    await t.pumpAndSettle();
    expect(doDiario('visita_vet').single['data'], somaDias(hojeIso(), 1));
  });

  testWidgets('quantos cabem: a fase preenche o peso, que ainda pode mudar', (t) async {
    await Db.inserir('piquetes', {'propriedade_id': Db.pid, 'nome': 'Pasto 1', 'area': 42.0});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: temaEito(), home: const QuantosCabemPage()));
    await t.pumpAndSettle();
    for (final (fase, peso, cabem) in [(7, '210', 90), (12, '360', 52), (14, '420', 45)]) {
      await t.tap(find.byKey(Key('fase-compra-$fase')));
      await t.pumpAndSettle();
      expect(find.widgetWithText(TextField, peso), findsOneWidget);
      expect(find.text('$cabem cabeças'), findsOneWidget);
    }
    await t.enterText(find.widgetWithText(TextField, '420'), '450');
    await t.pumpAndSettle();
    expect(find.text('42 cabeças'), findsOneWidget);
  });

  testWidgets('quantos cabem: soma bezerros, novilhas e vacas e diz se cabe', (t) async {
    await Db.inserir('piquetes', {'propriedade_id': Db.pid, 'nome': 'Pasto 1', 'area': 42.0});
    t.view.physicalSize = const Size(390, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: temaEito(), home: const QuantosCabemPage()));
    await t.pumpAndSettle();
    Future<void> por(int fase, String n) async {
      await t.enterText(find.byKey(Key('somar-fase-$fase')), n);
      await t.pumpAndSettle();
    }

    expect(find.textContaining('Cabe. Sobram'), findsNothing);
    // 30 x 210 + 10 x 360 + 5 x 420 = 12.000 kg = 26,7 UA.
    await por(7, '30');
    await por(12, '10');
    await por(14, '5');
    expect(find.text('45 cabeças = 26,7 UA'), findsOneWidget);
    expect(find.text('Cabe. Sobram 15,3 UA'), findsOneWidget);
    expect(find.text('Ainda dá para pôr mais 32 bezerros(as) ou 19 novilhas/garrotes ou 16 vacas.'), findsOneWidget);
    // 42 UA certinhas: 45 vacas.
    await por(7, '');
    await por(12, '');
    await por(14, '45');
    expect(find.text('Cabe. Sobram 0,0 UA'), findsOneWidget);
    await por(14, '46');
    expect(find.text('Não cabe. Passa 0,9 UA da capacidade'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('um só cadastrado já vem preenchido', (t) async {
    await cadastrar('Dr. Paulo Lima');
    await abrir(t);
    expect(find.text('Dr. Paulo Lima'), findsOneWidget);
  });

  testWidgets('sem nenhum: cadastra ali mesmo e ele já fica escolhido', (t) async {
    await abrir(t);
    t.view.physicalSize = const Size(390, 1400); // o SALVAR do cadastro fica no fim da lista
    await t.tap(find.byKey(const Key('cadastrar-vet')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Dr. Novo');
    await t.tap(find.text('SALVAR'));
    await t.pumpAndSettle();
    expect(find.text('Marcar visita'), findsOneWidget);
    expect(find.text('Dr. Novo'), findsOneWidget);
    expect(ehPrestador(Db.registros('funcionarios').single), isTrue);
  });

  testWidgets('veterinário com acesso pela Equipe aparece na lista', (t) async {
    await Db.banco.collection('usuarios').doc('teste').collection('equipe').doc('v1').set({'nome': 'Carlos Vet', 'papel': 'veterinario'});
    await Db.banco.collection('usuarios').doc('teste').collection('equipe').doc('p1').set({'nome': 'João Peão', 'papel': 'peao'});
    await abrir(t);
    await t.pump(const Duration(seconds: 9));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Escolher Veterinário'));
    await t.pumpAndSettle();
    expect(find.text('Carlos Vet'), findsOneWidget);
    expect(find.text('João Peão'), findsNothing);
  });
}
