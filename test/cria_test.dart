import 'package:eito_gestao_rural/dados/cadastro_animal.dart' show motivosDescarteSugerido;
import 'package:eito_gestao_rural/dados/cria.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/indicadores.dart' show indicadoresCria;
import 'package:eito_gestao_rural/dados/manejo.dart' show filaDoDia, TipoFila;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int pid;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });

  tearDown(Db.encerrar);

  Future<int> vaca(String brinco, {String categoria = 'Vaca', String nascimento = '2018-01-01'}) => Db.inserir('animais', {
        'propriedade_id': pid,
        'brinco': brinco,
        'sexo': 'F',
        'status': 'Ativo',
        'nascimento': nascimento,
        'categoria': categoria,
      });

  test('parto completo grava escore, vigor, cuidados, notas da mãe, ECC e peso da vaca', () async {
    final v = await vaca('10');
    final id = await registrarParto(
      maeId: v,
      data: '2026-09-01',
      brinco: '501',
      sexo: 'M',
      pai: 'Touro A',
      peso: 32,
      dificuldade: 3,
      vigor: 2,
      umbigo: true,
      colostro: true,
      habilidade: 4,
      ubere: 2,
      eccMae: 3.5,
      pesoMae: 480,
    );
    await pumpEventQueue();
    final c = Db.registro('animais', id)!;
    expect(c['parto_dificuldade'], 3);
    expect(c['vigor'], 2);
    expect(c['umbigo_data'], '2026-09-01');
    expect(c['colostro_data'], '2026-09-01');
    expect(c['mae_ubere'], 2);
    expect(cuidadosPendentes(c), isEmpty);
    expect(Db.registros('escores').any((e) => e['animal_id'] == v && e['ecc'] == 3.5), isTrue);
    expect(Db.registros('pesagens').any((p) => p['animal_id'] == v && p['evento'] == 'Parto' && p['peso'] == 480), isTrue);
    expect(motivosDescarteSugerido(Db.registro('animais', v)!, '2026-10-01'), contains('úbere ruim no último parto'));
  });

  test('nascido morto sai do rebanho como morte e conta na mortalidade até 7 dias', () async {
    final v = await vaca('11');
    final id = await registrarParto(maeId: v, data: '2026-08-10', brinco: 'NM-1', sexo: 'F', natimorto: true, dificuldade: 4);
    await pumpEventQueue();
    expect(Db.registro('animais', id)!['status'], 'Morto');
    final p = painelCria(2026);
    expect(p.partos, 1);
    expect(p.natimortos, 1);
    expect(p.mortes0a7, 1);
    expect(p.dificeis, 1);
  });

  test('checklist do recém-nascido: brinco provisório e falta de cuidados vão para a Fila do dia', () async {
    final v = await vaca('12');
    final id = await registrarParto(maeId: v, data: '2026-12-16', brinco: 'SN-01', sexo: 'F');
    await pumpEventQueue();
    final c = Db.registro('animais', id)!;
    expect(cuidadosPendentes(c), ['Cura do umbigo', 'Colostro', 'Brinco', 'Peso ao nascer']);
    final fila = filaDoDia('2026-12-17').where((i) => i.tipo == TipoFila.bezerro).toList();
    expect(fila.single.titulo, contains('SN-01'));
    await marcarCuidado(id, 'Cura do umbigo', '2026-12-17');
    await pumpEventQueue();
    expect(cuidadosPendentes(Db.registro('animais', id)!), isNot(contains('Cura do umbigo')));
  });

  test('aborto fecha a prenhez como perda e tira dos partos previstos', () async {
    final v = await vaca('13');
    await Db.inserir('reproducoes', {
      'femea_id': v,
      'tipo': 'IATF',
      'data': '2026-05-01',
      'diagnostico': 'Prenhe',
      'parto_previsto': '2027-02-10',
    });
    await pumpEventQueue();
    expect(vacasParaParir('2027-01-20').length, 1);
    await registrarAborto(v, '2026-08-01');
    await pumpEventQueue();
    expect(vacasParaParir('2027-01-20'), isEmpty);
    expect(Db.registros('ocorrencias').where((o) => o['tipo'] == 'Aborto').length, 1);
  });

  test('vacas para parir: novilha separada e aviso do pasto maternidade', () async {
    final n = await vaca('20', categoria: 'Novilha', nascimento: '2024-01-01');
    await Db.inserir('reproducoes', {'femea_id': n, 'tipo': 'IATF', 'data': '2026-04-01', 'diagnostico': 'Prenhe', 'parto_previsto': '2027-01-14'});
    await pumpEventQueue();
    final l = vacasParaParir('2026-12-17');
    expect(l.single.novilha, isTrue);
    expect(l.single.falta, 28);
    final fila = filaDoDia('2026-12-17').where((i) => i.tipo == TipoFila.bezerro).toList();
    expect(fila.single.titulo, contains('pasto maternidade'));
  });

  test('intervalo entre partos acima do limite segue o ajuste da fazenda', () async {
    final v = await vaca('30');
    await registrarParto(maeId: v, data: '2024-01-01', brinco: '601', sexo: 'M');
    await registrarParto(maeId: v, data: '2025-06-01', brinco: '602', sexo: 'M'); // 17 meses
    await pumpEventQueue();
    expect(iepAcimaDoLimite().length, 1); // limite padrão 15 meses
    await salvarConfigCria(ConfigCria(iepLimiteMeses: 18));
    await pumpEventQueue();
    expect(iepAcimaDoLimite(), isEmpty);
    expect(motivosDescarteSugerido(Db.registro('animais', v)!, '2026-01-01').any((m) => m.contains('intervalo')), isFalse);
  });

  test('previsão de desmama projeta o peso pelo ganho diário', () async {
    final v = await vaca('40');
    final c = await registrarParto(maeId: v, data: '2026-06-01', brinco: '701', sexo: 'F', peso: 30);
    await Db.inserir('pesagens', {'animal_id': c, 'data': '2026-09-01', 'peso': 122, 'evento': 'Rotina'}); // 92 dias, 1 kg/dia
    await pumpEventQueue();
    final p = previsaoDesmama('2026-10-01').single;
    expect(p.data, '2026-12-28'); // 210 dias
    expect(p.gmd, closeTo(1.0, 0.001));
    expect(p.pesoProjetado, closeTo(122 + 118, 0.01));
  });

  test('eficiência vaca × bezerro classifica pela relação de pesos', () async {
    final v = await vaca('50');
    final c = await registrarParto(maeId: v, data: '2025-01-01', brinco: '801', sexo: 'M', peso: 30);
    await Db.inserir('pesagens', {'animal_id': c, 'data': '2025-07-25', 'peso': 180, 'evento': 'Desmama'}); // 205 dias
    await Db.inserir('pesagens', {'animal_id': v, 'data': '2025-07-25', 'peso': 500, 'evento': 'Desmama'});
    await pumpEventQueue();
    final e = eficienciaVacaBezerro().single;
    expect(e.razao, closeTo(0.36, 0.001));
    expect(e.classe, 'Baixa');
    // A vaca pesada na desmama não entra como bezerro desmamado.
    expect(indicadoresCria(2025).desmamados, 1);
  });

  test('facilidade de parto por touro marca o touro para evitar em novilhas', () async {
    final n = await vaca('60', categoria: 'Novilha', nascimento: '2023-01-01');
    final m = await vaca('61');
    await registrarParto(maeId: m, data: '2024-02-01', brinco: '900', sexo: 'M'); // vaca já pariu antes
    await registrarParto(maeId: n, data: '2026-02-01', brinco: '901', sexo: 'M', pai: 'Touro B', dificuldade: 3);
    await registrarParto(maeId: m, data: '2026-02-03', brinco: '902', sexo: 'M', pai: 'Touro B', dificuldade: 1);
    await pumpEventQueue();
    final t = facilidadePorTouro().single;
    expect(t.partos, 2);
    expect(t.novilhas, 1);
    expect(t.dificeisNovilhas, 1);
    expect(t.evitarEmNovilhas, isTrue);
  });

  test('painel compara a estação com a anterior e mede a concentração da parição', () async {
    final a = await vaca('70'), b = await vaca('71'), c = await vaca('72');
    await registrarParto(maeId: a, data: '2026-08-01', brinco: '1', sexo: 'M', umbigo: true, colostro: true, peso: 30);
    await registrarParto(maeId: b, data: '2026-08-20', brinco: '2', sexo: 'F');
    await registrarParto(maeId: c, data: '2026-11-15', brinco: '3', sexo: 'F');
    await registrarParto(maeId: a, data: '2025-08-01', brinco: '4', sexo: 'F');
    await pumpEventQueue();
    final p = painelCria(2026);
    expect(p.partos, 3);
    expect(p.concentracao60, closeTo(2 / 3, 0.001));
    expect(p.iepMedio, 365);
    expect(p.checklistCompleto, 1);
    expect(painelCria(2025).partos, 1);
  });

  test('agenda do bezerro traz desmama, mochação e castração quando ligadas', () async {
    await salvarConfigCria(ConfigCria(mochacao: true, castracao: true, castracaoMeses: 6));
    final v = await vaca('80');
    final c = await registrarParto(maeId: v, data: '2026-01-01', brinco: '1001', sexo: 'M');
    await pumpEventQueue();
    final nomes = agendaBezerro(Db.registro('animais', c)!).map((e) => e.nome).toList();
    expect(nomes, containsAll(['Mochação', 'Castração', 'Desmama', 'Cura do umbigo']));
    expect(nomes, isNot(contains('Vacina de brucelose (3 a 8 meses)')));
  });
}
