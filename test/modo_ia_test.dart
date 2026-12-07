import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/iatf.dart';
import 'package:eito_gestao_rural/dados/modo_ia.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  Future<int> vaca(String brinco) =>
      Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': brinco, 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca'});

  test('lote em andamento, quem falta e aviso fora da fase', () async {
    final v1 = await vaca('01'), v2 = await vaca('02'), v3 = await vaca('03');
    final p = await Db.salvarProtocolo(nome: 'Estação', inicio: '2026-12-03', etapas: const [
      {'dia': 0, 'nome': 'D0'}, {'dia': 8, 'nome': 'D8'}, {'dia': 10, 'nome': 'IATF'},
    ], femeas: [v1, v2, v3], extras: {'dg_dias': 30});
    await pumpEventQueue();
    expect(protocolosEmAndamento('2026-12-13', diagnostico: false).single['id'], p);
    expect(protocolosEmAndamento('2026-11-20', diagnostico: false), isEmpty);
    expect(pendenciasLote(Db.registro('protocolos', p)!, '2026-12-13', diagnostico: false).faltam, hasLength(3));

    expect(avisoForaDaFase(v1, '2026-12-13', diagnostico: false), isNull);
    expect(avisoForaDaFase(v1, '2026-12-11', diagnostico: false), contains('D8'));
    expect(animalPorBrinco('1')!['id'], v1);

    await inseminarComFicha(femeaId: v1, data: '2026-12-13', tipo: 'IATF');
    await inseminarComFicha(femeaId: v2, data: '2026-12-13', tipo: 'IATF');
    await descartarDoProtocolo(p, v3);
    await pumpEventQueue();
    final lote = Db.registro('protocolos', p)!;
    final pend = pendenciasLote(lote, '2026-12-13', diagnostico: false);
    expect((pend.faltam.length, pend.total), (0, 2));
    expect(avisoForaDaFase(v3, '2026-12-13', diagnostico: false), contains('DESCARTE'));

    // Diagnóstico: as duas aguardam; antes do dia do DG avisa.
    expect(protocolosEmAndamento('2027-01-12', diagnostico: true).single['id'], p);
    final s1 = await Db.reproducaoAberta(v1);
    expect(avisoForaDaFase(v1, '2027-01-05', diagnostico: true, servico: s1), contains('12/01/2027'));
    expect(avisoForaDaFase(v1, '2027-01-12', diagnostico: true, servico: s1), isNull);
    await Db.lancarDiagnostico(s1!['id'] as int, 'Prenhe', '2027-01-12');
    final s2 = await Db.reproducaoAberta(v2);
    await Db.lancarDiagnostico(s2!['id'] as int, 'Vazia', '2027-01-12');
    await pumpEventQueue();
    expect(pendenciasLote(Db.registro('protocolos', p)!, '2027-01-12', diagnostico: true).faltam, isEmpty);
    // 2º DG aparece a partir de 45 dias da IA.
    expect(pendenciasLote(Db.registro('protocolos', p)!, '2027-02-01', diagnostico: true).faltam.single['id'], v1);

    final txt = resumoDiaIa('2027-01-12', lote: Db.registro('protocolos', p), diagnostico: true);
    expect(txt, contains('1 prenhes de 2 (50%)'));
    expect(txt, contains('Vazias: 02'));
  });

  test('desfazer a inseminação devolve a dose e apaga o serviço', () async {
    final v = await vaca('07');
    final semen = await Db.salvarSemen({'touro': 'Bravo', 'doses': 10, 'preco_dose': 30});
    await pumpEventQueue();
    final antes = fotoIa();
    await inseminarComFicha(femeaId: v, data: '2026-12-13', tipo: 'IATF', semenId: semen, ficha: {'ecc': 3.5});
    await pumpEventQueue();
    expect(Db.registro('semens', semen)!['doses'], 9);
    expect(await Db.reproducaoAberta(v), isNotNull);
    expect(await desfazerIa(antes), greaterThan(0));
    await pumpEventQueue();
    expect(Db.registro('semens', semen)!['doses'], 10);
    expect(await Db.reproducaoAberta(v), isNull);
    expect(Db.registros('escores').where((e) => e['animal_id'] == v), isEmpty);

    // Diagnóstico desfeito volta a Pendente.
    await inseminarComFicha(femeaId: v, data: '2026-12-13', tipo: 'IATF');
    await pumpEventQueue();
    final s = (await Db.reproducaoAberta(v))!;
    final foto = fotoIa();
    await Db.lancarDiagnostico(s['id'] as int, 'Vazia', '2027-01-12');
    await pumpEventQueue();
    await desfazerIa(foto);
    await pumpEventQueue();
    final volta = Db.registro('reproducoes', s['id'])!;
    expect((volta['diagnostico'], volta['data_diagnostico']), ('Pendente', null));
  });

  test('desfazer não apaga o que outro celular lançou no meio-tempo', () async {
    final v1 = await vaca('101'), v2 = await vaca('102');
    final semen = await Db.salvarSemen({'touro': 'Bravo', 'doses': 10, 'preco_dose': 30});
    await pumpEventQueue();
    final foto = fotoIa();
    await inseminarComFicha(femeaId: v1, data: '2026-12-13', tipo: 'IATF', semenId: semen);
    // Enquanto isso, o veterinário (outro celular) lança a 102: chega pela nuvem.
    final col = Db.banco.collection('usuarios').doc(Db.dono).collection('reproducoes');
    await col.doc('777').set({'id': 777, 'femea_id': v2, 'data': '2026-12-13', 'tipo': 'IATF', 'diagnostico': 'Pendente'});
    await pumpEventQueue();
    expect(Db.registro('reproducoes', 777), isNotNull);
    foto.terminar();
    await desfazerIa(foto);
    await pumpEventQueue();
    expect(await Db.reproducaoAberta(v1), isNull);
    expect(Db.registro('reproducoes', 777), isNotNull);
    expect(Db.registro('semens', semen)!['doses'], 10);
  });

  test('comando de voz', () {
    const touros = ['Bravo', 'Valor FIV V3 NEJA 1801'];
    var c = lerComandoVozIa('Brinco 23 prenhe macho', touros);
    expect((c.brinco, c.acao, c.sexo, c.touro), ('23', 'prenhe', 'Macho', null));
    c = lerComandoVozIa('45 vazia', touros);
    expect((c.brinco, c.acao), ('45', 'vazia'));
    c = lerComandoVozIa('12 bravo insemina', touros);
    expect((c.brinco, c.acao, c.touro), ('12', 'inseminar', 'Bravo'));
    c = lerComandoVozIa('valor', touros);
    expect((c.brinco, c.touro), (null, 'Valor FIV V3 NEJA 1801'));
    c = lerComandoVozIa('brinco dois fêmea positiva', touros);
    expect((c.brinco, c.acao, c.sexo), ('2', 'prenhe', 'Fêmea'));
    expect(lerComandoVozIa('bom dia', touros).vazio, isTrue);
  });
}
