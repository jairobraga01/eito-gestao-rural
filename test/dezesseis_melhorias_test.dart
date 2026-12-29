import 'package:eito_gestao_rural/dados/agua_pasto.dart';
import 'package:eito_gestao_rural/dados/cadernos.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dia_a_dia.dart' show salvarNoDiario;
import 'package:eito_gestao_rural/dados/dose_peso.dart';
import 'package:eito_gestao_rural/dados/epi.dart';
import 'package:eito_gestao_rural/dados/gado_furtado.dart';
import 'package:eito_gestao_rural/dados/ganho_pasto.dart';
import 'package:eito_gestao_rural/dados/herbicida.dart';
import 'package:eito_gestao_rural/dados/horas_extras.dart';
import 'package:eito_gestao_rural/dados/passagem_servico.dart';
import 'package:eito_gestao_rural/dados/socorro.dart';
import 'package:eito_gestao_rural/dados/vermifugo.dart';
import 'package:eito_gestao_rural/telas/animais.dart' show AnimaisPage;
import 'package:eito_gestao_rural/telas/cadernos.dart';
import 'package:eito_gestao_rural/telas/dose_peso.dart';
import 'package:eito_gestao_rural/telas/mover.dart';
import 'package:eito_gestao_rural/telas/tropa.dart' show TropaPage;
import 'package:eito_gestao_rural/tema.dart';
import 'package:eito_gestao_rural/util/util.dart' show hojeIso, somaDias;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Dose pelo peso, socorro, furto, horas extras, água, vermífugo, EPI, luz, cidade,
/// ganho por pasto, herbicida, passagem, ferramentas, geladeira, embalagens e aceiro.
void main() {
  late int pid;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });
  tearDown(Db.encerrar);

  Reg reg(String tabela, int id) => Db.registro(tabela, id)!;
  Future<int> pasto(String n, [Map<String, Object?> m = const {}]) => Db.inserir('piquetes', {'propriedade_id': pid, 'nome': n, ...m});
  Future<int> boi(String b, [Map<String, Object?> m = const {}]) => Db.inserir('animais', {'propriedade_id': pid, 'brinco': b, 'sexo': 'M', 'categoria': 'Boi', 'status': 'Ativo', ...m});

  group('Dose pelo peso', () {
    test('usa a última pesagem, arredonda para cima e conta os frascos', () async {
      final a = await boi('1'), b = await boi('2');
      await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-10-01', 'peso': 300});
      await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-12-01', 'peso': 410});
      await pumpEventQueue();
      final l = dosesPorPeso([reg('animais', a), reg('animais', b)], ml: 1, porKg: 50);
      final da = l.firstWhere((d) => d.animal['id'] == a), db = l.firstWhere((d) => d.animal['id'] == b);
      expect((da.peso, da.ml, da.pesadoEm), (410, 8.5, '2026-12-01')); // 8,2 sobe para 8,5
      expect(db.pesadoEm, isNull);
      expect(arredondarDose(8), 8);
      expect(frascos(500, 500), 2); // com a sobra de 5%
      expect(frascos(470, 500), 1);
      expect(dosesPorPeso([reg('animais', a)], ml: 0, porKg: 50), isEmpty);
    });

    test('lança cada um com a sua dose, num grupo só, baixa o estoque e guarda a bula', () async {
      final ids = [await boi('1'), await boi('2')];
      final ins = await Db.inserir('insumos', {'propriedade_id': pid, 'nome': 'Doramectina', 'unidade': 'ml'});
      await Db.inserir('pesagens', {'animal_id': ids[0], 'data': '2026-12-01', 'peso': 400});
      await Db.inserir('pesagens', {'animal_id': ids[1], 'data': '2026-12-01', 'peso': 250});
      await pumpEventQueue();
      await lancarDoses(dosesPorPeso([for (final i in ids) reg('animais', i)], ml: 1, porKg: 50),
          produto: 'Doramectina', tipo: 'Antiparasitário', data: '2026-12-29', ml: 1, porKg: 50, frasco: 500, carencia: 35);
      await pumpEventQueue();
      final s = Db.registros('sanidade').toList();
      expect({for (final x in s) x['animal_id']: x['dose']}, {ids[0]: '8 ml', ids[1]: '5 ml'});
      expect(s.map((x) => x['grupo']).toSet().length, 1);
      expect(s.every((x) => x['carencia'] == 35), isTrue);
      expect(Db.registros('estoque').where((e) => e['insumo_id'] == ins).fold<num>(0, (t, e) => t + (e['qtd'] as num)), -13);
      expect(bulaGuardada('DORAMECTINA'), (1, 50, 500));
    });
  });

  test('Socorro: a mensagem leva a localização da sede', () async {
    await Db.atualizar('propriedades', pid, {'nome': 'Boa Vista', 'uf': 'BA', 'sede_lat': -15.31, 'sede_lng': -49.12});
    await salvarSocorro({'chegar': 'Porteira azul'});
    await pumpEventQueue();
    expect(coordenadasSede(), '-15.31000, -49.12000');
    expect(textoSocorro(), allOf(contains('Boa Vista, BA'), contains('q=-15.31000,-49.12000'), contains('Porteira azul')));
  });

  test('Gado furtado: relação com os sinais e baixa como Desaparecido', () async {
    final p = await pasto('Brejo'), a = await boi('77', {'marca': 'JB', 'raca': 'Nelore <b>', 'piquete_id': p});
    final id = await salvarNoDiario('furto', {'data': '2026-12-20', 'piquete_id': p, 'animais': [a], 'bo': '123/2026'});
    await pumpEventQueue();
    expect(textoFurto(reg('diario', id)), allOf(contains('1 cabeça da'), contains('marca JB'), contains('Brejo'), contains('123/2026')));
    final h = htmlFurto(reg('diario', id), dono: 'Fulano', fotos: {a: 'QUJD'});
    expect(h, allOf(contains('Fulano'), contains('base64,QUJD'), contains('Nelore &lt;b&gt;')));
    await baixarFurtados(reg('diario', id), '2026-12-21');
    await pumpEventQueue();
    expect(reg('animais', a)['status'], 'Desaparecido');
    expect(jaBaixado(reg('diario', id)), isTrue);
    expect(animaisDoFurto(reg('diario', id)).length, 1); // a relação continua inteira
  });

  test('Horas extras: por dia, com tolerância, sábado, domingo, almoço e turno repartido', () async {
    Future<void> ponto(String d, String e, String? s) => salvarNoDiario('ponto', {'pessoa': 'João', 'data': d, 'entrada': e, 'saida': s});
    await ponto('2026-12-01', '07:00', '11:00'); // terça, dois turnos: 9h30
    await ponto('2026-12-01', '13:00', '18:30');
    await ponto('2026-12-02', '07:00', '15:10'); // 10 minutos não contam
    await ponto('2026-12-05', '07:00', '12:00'); // sábado, 1h a mais
    await ponto('2026-12-06', '07:00', '10:00'); // domingo
    await ponto('2026-12-07', '07:00', null); // sem saída
    await pumpEventQueue();
    final h = horasExtras('2026-12')['João']!;
    expect((h.extras, h.domingo), (150, 180));
    expect(textoExtras(h), '2h30 a mais · 3h00 no domingo');
    await ponto('2026-12-08', '07:00', '17:00'); // uma marcação só, com 1h de almoço
    await salvarJornada(const Jornada(almoco: 60));
    await pumpEventQueue();
    expect(horasExtras('2026-12')['João']!.dias['2026-12-08'], 60);
    expect(horasExtras('2026-11'), isEmpty);
  });

  test('Água: falta, aperto, sobra e quanto dura a guardada', () async {
    final a = await pasto('A'), b = await pasto('B');
    for (var i = 0; i < 10; i++) {
      await boi('$i', {'piquete_id': a});
    }
    await pumpEventQueue();
    AguaDoPasto de(int id) => aguaPorPasto().firstWhere((x) => x.piquete['id'] == id);
    expect(de(b).situacao, SituacaoAgua.semGado);
    expect(de(a).situacao, SituacaoAgua.semDados);
    final precisa = de(a).precisa;
    expect(precisa, greaterThan(300));
    await salvarBebedouro(a, capacidade: precisa / 2, vazao: precisa / 48);
    await pumpEventQueue();
    expect(de(a).situacao, SituacaoAgua.falta);
    expect(de(a).horasGuardadas!.round(), 12);
    await salvarBebedouro(a, vazao: precisa / 12);
    await mudarLitrosPorUa(50);
    await pumpEventQueue();
    expect(de(a).situacao, SituacaoAgua.sobra);
  });

  test('Vermífugo: reconhece o grupo, avisa a repetição e lê o exame de fezes', () async {
    expect(grupoDoVermifugo('Ivermectina 1%'), grupoLactona);
    expect(grupoDoVermifugo('Moxidectina'), grupoLactona);
    expect(grupoDoVermifugo('Sulfóxido de albendazol'), grupoBenzimidazol);
    expect(grupoDoVermifugo('Ivermectina + Albendazol'), isNull); // dois grupos: a pessoa diz
    expect(grupoDoVermifugo('Marca X'), isNull);
    final ids = {for (var i = 0; i < 6; i++) await boi('$i')};
    await Db.lancarSanidade(ids.toList(), {'data': '2026-05-10', 'tipo': 'Antiparasitário', 'produto': 'Ivermectina'});
    await Db.lancarSanidade([ids.first], {'data': '2026-08-10', 'tipo': 'Antiparasitário', 'produto': 'Levamisol'}); // só um: não é do lote
    await pumpEventQueue();
    expect(avisoRepetido('Doramectina', ids, '2026-09-01'), contains('10/05/2026'));
    expect(avisoRepetido('Levamisol', ids, '2026-09-01'), isNull);
    expect(avisoRepetido('Marca X', ids, '2026-09-01'), isNull);
    await dizerGrupo('Marca X', grupoLactona);
    await pumpEventQueue();
    expect(avisoRepetido('marca x', ids, '2026-09-01'), isNotNull);
    expect(reducaoOpg({'opg_antes': 500, 'opg_depois': 100}), 80);
    expect(reducaoOpg({'opg_antes': 500}), isNull);
  });

  test('EPI: só vale a última entrega e o último curso', () async {
    await salvarNoDiario('epi', {'pessoa': 'Zé', 'data': '2026-01-01', 'itens': ['Botina', 'Luva'], 'trocar_em': '2026-07-01'});
    await salvarNoDiario('epi', {'pessoa': 'Zé', 'data': '2026-07-02', 'itens': ['Botina'], 'trocar_em': '2027-01-02'});
    await salvarNoDiario('treino', {'pessoa': 'Zé', 'data': '2025-01-01', 'curso': 'Motosserra', 'vence_em': '2026-12-31'});
    await pumpEventQueue();
    expect(vencimentosEquipe('2026-12-31'), [('Zé', 'Trocar Luva', '2026-07-01'), ('Zé', 'Curso: Motosserra', '2026-12-31')]);
    expect(htmlFichaEpi(reg('diario', Db.registros('diario').first['id'] as int), assinatura: 'QUJD'), contains('base64,QUJD'));
  });

  test('Luz: só avisa com 3 meses antes e do mesmo medidor', () async {
    Future<int> conta(String m, num k, [String med = 'Sede']) => salvarNoDiario('luz', {'data': '$m-01', 'medidor': med, 'kwh': k});
    await conta('2026-08', 100);
    await conta('2026-09', 100);
    await conta('2026-10', 900, 'Poço');
    final out = await conta('2026-10', 100);
    final nov = await conta('2026-12', 150);
    await pumpEventQueue();
    expect(acimaDaMedia(reg('diario', out)), isNull);
    expect(acimaDaMedia(reg('diario', nov)), closeTo(50, 0.01));
    expect(luzDisparou('2026-12-29').single.$1['id'], nov);
    expect(luzDisparou('2027-06-01'), isEmpty);
  });

  test('Ganho por pasto: divide pelos dias em cada um', () async {
    final a = await pasto('A', {'area': 10}), b = await pasto('B');
    final id = await boi('1', {
      'piquete_id': b,
      'movimentos': [
        {'data': '2026-01-01', 'piquete_id': a},
        {'data': '2026-03-02', 'piquete_id': b}, // 60 dias em A
      ],
    });
    for (final (d, kg) in [('2026-01-01', 200), ('2026-03-02', 260), ('2026-05-01', 290), ('2026-05-05', 330)]) {
      await Db.inserir('pesagens', {'animal_id': id, 'data': d, 'peso': kg});
    }
    await pumpEventQueue();
    final l = ganhoPorPasto('2025-12-01', '2026-06-01');
    expect([for (final g in l) (g.piquete['nome'], g.gmd, g.dias)], [('A', 1.0, 60), ('B', 0.5, 60)]); // a de 4 dias não conta
    expect(l.first.kgHa, 6);
    expect(l.first.poucos, isTrue);
    expect(ganhoPorPasto('2026-06-01', '2026-07-01'), isEmpty);
  });

  test('Herbicida: fecha até o prazo e sai da passagem de serviço quando libera', () async {
    final p = await pasto('Sede');
    await Db.inserir('pastagens', {'piquete_id': p, 'data': '2026-12-01', 'tipo': 'Herbicida', 'dias_sem_gado': 30});
    await Db.inserir('pastagens', {'piquete_id': p, 'data': '2026-12-01', 'tipo': 'Roçada', 'dias_sem_gado': 90});
    await boi('1', {'piquete_id': p});
    await pumpEventQueue();
    expect(pastosFechados('2026-12-30').single.cabecas, 1);
    expect(avisoHerbicida(p, '2026-12-30'), contains('31/12/2026'));
    expect(avisoHerbicida(p, '2026-12-31'), isNull);
    expect(avisoHerbicida(p, '2026-11-30'), isNull);
    expect(textoPassagem('2026-12-30', de: 'João'), allOf(contains('Sai: João'), contains('Sede: herbicida'), contains('Sede: 1 cabeça')));
    expect(textoPassagem('2026-12-30', fora: {'Onde está o gado'}), isNot(contains('1 cabeça')));
    expect(textoPassagem('2026-12-31'), isNot(contains('herbicida')));
  });

  test('Cadernos: cidade, ferramenta, geladeira, embalagem e fogo', () async {
    await salvarNoDiario('cidade', {'data': '2026-12-29', 'item': 'Arame', 'qtd': '2 rolos'});
    await salvarNoDiario('cidade', {'data': '2026-12-29', 'item': 'Sal', 'comprado_em': '2026-12-29'});
    await salvarNoDiario('ferramenta', {'data': '2026-12-01', 'item': 'Motosserra', 'com': 'Vizinho'});
    await pumpEventQueue();
    expect(textoCidade(), '*Lista da cidade*\n• Arame: 2 rolos');
    expect(ferramentas().length, 1);

    await salvarNoDiario('geladeira', {'data': '2026-12-20', 'temp': 11});
    await pumpEventQueue();
    expect(geladeiraFora('2026-12-22'), isNotNull);
    expect(geladeiraFora('2026-12-29'), isNull); // já faz dias
    await salvarNoDiario('geladeira', {'data': '2026-12-21', 'temp': 8});
    await pumpEventQueue();
    expect(geladeiraFora('2026-12-22'), isNull);

    expect(prazoEmbalagem('2026-03-10'), '2027-03-10');
    expect(prazoEmbalagem('2028-02-29'), '2029-02-28');
    await salvarNoDiario('embalagem', {'data': '2026-01-20', 'produto': 'X', 'devolver_ate': '2027-01-20'});
    await pumpEventQueue();
    expect(embalagensVencendo('2026-12-29').length, 1);
    expect(embalagensVencendo('2026-06-01'), isEmpty);

    expect(prazoAceiro('2026-05-31'), '2026-05-31');
    expect(prazoAceiro('2026-12-29'), '2027-05-31');
    await montarListaFogo('2027-05-31', '2026-12-29');
    await pumpEventQueue();
    await montarListaFogo('2027-05-31', '2026-12-29'); // de novo não repete
    await pumpEventQueue();
    expect(aceiros().length, servicosFogo.length);
    expect(aceirosVencendo('2026-12-29'), isEmpty);
    expect(aceirosVencendo('2027-05-10').length, servicosFogo.length);
  });

  Future<void> abrir(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: temaEito(), home: w));
    await t.pumpAndSettle();
  }

  testWidgets('Dose: preenche a bula e mostra os ml e os frascos', (t) async {
    await t.runAsync(() async {
      final lote = await Db.inserir('lotes', {'propriedade_id': pid, 'nome': 'Recria', 'status': 'Ativo'});
      for (var i = 0; i < 3; i++) {
        final a = await boi('$i', {'lote_id': lote});
        await Db.inserir('pesagens', {'animal_id': a, 'data': hojeIso(), 'peso': 400});
      }
      await pumpEventQueue();
    });
    await abrir(t, const DosePesoPage());
    await t.enterText(find.widgetWithText(TextField, 'Dose da bula'), '1');
    await t.enterText(find.widgetWithText(TextField, 'Para cada'), '50');
    await t.enterText(find.widgetWithText(TextField, 'Tamanho do frasco'), '50');
    await t.tap(find.text('Escolha'));
    await t.pumpAndSettle();
    await t.tap(find.text('Recria').last);
    await t.pumpAndSettle();
    expect(find.text('24 ml para 3 animais'), findsOneWidget);
    expect(find.textContaining('Leve 1 frasco de 50 ml'), findsOneWidget);
  });

  testWidgets('Lista da cidade: põe, marca comprado', (t) async {
    await abrir(t, const ListaCidadePage());
    await t.enterText(find.widgetWithText(TextField, 'O que falta'), 'Arame');
    await t.tap(find.text('Pôr na lista'));
    await t.pumpAndSettle();
    expect(find.text('Para comprar (1)'), findsOneWidget);
    await t.tap(find.byType(Checkbox).first);
    await t.pumpAndSettle();
    expect(find.text('Para comprar (0)'), findsOneWidget);
    expect(listaCidade(comprados: true).single['item'], 'Arame');
  });

  testWidgets('Animais abre o cadastro de cavalos e burros', (t) async {
    await abrir(t, const AnimaisPage());
    await t.tap(find.text('Cavalos, éguas, burros e mulas'));
    await t.pumpAndSettle();
    expect(find.byType(TropaPage), findsOneWidget);
  });

  testWidgets('Mudar de pasto avisa do herbicida e só muda se confirmar', (t) async {
    late int a, b;
    await t.runAsync(() async {
      a = await pasto('A');
      b = await pasto('B');
      await boi('1', {'piquete_id': a});
      await Db.inserir('pastagens', {'piquete_id': b, 'data': somaDias(hojeIso(), -2), 'tipo': 'Herbicida (invasoras)', 'dias_sem_gado': 30});
      await pumpEventQueue();
    });
    await abrir(t, MudarPastoPage(origem: a, destino: b));
    await t.tap(find.text('MUDAR TODOS'));
    await t.pumpAndSettle();
    expect(find.text('Pasto com herbicida'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(Db.registros('animais').single['piquete_id'], a);
  });
}
