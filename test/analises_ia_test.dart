import 'package:eito_gestao_rural/dados/analises_ia.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/iatf.dart';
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

  Future<(int, List<int>)> lote(String inicio, int n, {String nome = 'D0-D8-D10'}) async {
    final ids = [for (var i = 1; i <= n; i++) await vaca('${inicio.substring(2, 4)}$i')];
    final p = await Db.salvarProtocolo(nome: nome, inicio: inicio, etapas: const [
      {'dia': 0, 'nome': 'Implante'}, {'dia': 8, 'nome': 'Retirada'}, {'dia': 10, 'nome': 'IATF'},
    ], femeas: ids, extras: {'dg_dias': 30});
    await pumpEventQueue();
    return (p, ids);
  }

  test('doses, lembretes, custo por prenhe e repasse', () async {
    final (p, ids) = await lote('2026-12-03', 4);
    await Db.salvarSemen({'touro': 'Bravo', 'doses': 3, 'preco_dose': 40});
    await pumpEventQueue();
    final d = dosesParaLote(Db.registro('protocolos', p)!, '2026-12-13');
    expect((d.estoque, d.faltam, d.falta), (3, 4, 1));

    final lembretes = proximasEtapas('2026-12-11');
    expect([for (final l in lembretes) l.etapa], ['D8 · Retirada', 'D10 · IATF']);
    expect(textoLembrete(lembretes.last), contains('4 vacas'));

    final semen = Db.registros('semens').single['id'] as int;
    for (final v in ids) {
      await inseminarComFicha(femeaId: v, data: '2026-12-13', tipo: 'IATF', semenId: semen);
    }
    await pumpEventQueue();
    expect(proximasEtapas('2027-01-11').single.etapa, 'Diagnóstico (DG)');

    // DG: 2 prenhes da IATF, 1 vazia e 1 prenhe do repasse.
    await salvarRepasse(p, touro: 'Nelore 12', inicio: '2026-12-23');
    await pumpEventQueue();
    final lt = Db.registro('protocolos', p)!;
    expect(avisoAndrologicoRepasse(lt), isNull); // sem touro cadastrado ligado
    final servs = [for (final v in ids) (await Db.reproducaoAberta(v))!];
    await Db.lancarDiagnostico(servs[0]['id'] as int, 'Prenhe', '2027-01-12');
    await Db.lancarDiagnostico(servs[1]['id'] as int, 'Prenhe', '2027-01-12');
    await Db.lancarDiagnostico(servs[2]['id'] as int, 'Vazia', '2027-01-12');
    await prenheDoRepasse(servs[3], lt, '2027-01-12', sexoFeto: 'Macho');
    await pumpEventQueue();
    final aberto = (await Db.reproducaoAberta(ids[3]))!;
    expect((aberto['tipo'], aberto['touro'], aberto['data'], aberto['sexo_feto']), ('Monta natural', 'Nelore 12', '2026-12-23', 'Macho'));
    expect(prenhesDoRepasse(lt), 1);
    expect(vaziasParaRessinc(Db.registro('protocolos', p)!), [ids[2]]);

    final (total, prenhes, porPrenhe) = custoPorPrenhe(Db.registro('protocolos', p)!);
    expect((total, prenhes, porPrenhe), (160.0, 2, 80.0)); // 4 doses de R$ 40

    final est = compararEstacoes().single;
    expect(est.estacao, '2026/27');
    expect((est.prenhesIatf, est.diagnosticadas, est.prenhesRepasse, est.vacasPrenhes.length), (2, 4, 1, 3));
    expect(est.prenhezFinal, 0.75);

    final ranking = rankingTouros();
    expect((ranking.single.touro, ranking.single.prenhes, ranking.single.total), ('Bravo', 2, 4));

    // Partos por mês e lote de parição.
    final meses = partosPorMes();
    expect(meses.fold<int>(0, (s, m) => s + m.partos.length), 3);
    final m = meses.first;
    final lid = await criarLoteParicao(m);
    await pumpEventQueue();
    expect(Db.registro('lotes', lid)!['nome'], startsWith('Parição'));
    expect(Db.registros('animais').where((a) => a['lote_id'] == lid).length, m.partos.length);
    expect(await criarLoteParicao(m), lid); // não duplica
  });

  test('estação pela data e simulador', () {
    expect(estacaoDe('2026-12-03'), '2026/27');
    expect(estacaoDe('2027-03-01'), '2026/27');
    expect(estacaoDe('2027-07-01'), '2027/28');
    final (iatf, monta) = simularIatfMonta(EntradaSimulador());
    expect(monta.touros, 4);
    expect(monta.bezerros, 80);
    expect(iatf.touros, 2); // 50 vacas no repasse
    expect(iatf.bezerros, 85);
    expect(iatf.custo, 100 * 130 + 2 * 4000);
    expect(iatf.receita, (50 * 220 + 35 * 200) * 13);
  });

  test('inseminação na ficha da vaca', () async {
    final (p, ids) = await lote('2026-12-03', 2);
    var l = iatfDaVaca(ids[0], '2026-12-04').single;
    expect((l.situacao, l.estacao, l.etapas.length), (SituacaoIatf.semIa, '2026/27', 3));
    expect(l.proximo, contains('D8 · Retirada em 11/12/2026 (em 7 dias)'));
    await inseminarComFicha(femeaId: ids[0], data: '2026-12-13', tipo: 'IATF');
    await descartarDoProtocolo(p, ids[1]);
    await pumpEventQueue();
    l = iatfDaVaca(ids[0], '2026-12-20').single;
    expect((l.situacao, l.dgPrevisto), (SituacaoIatf.aguardando, '2027-01-12'));
    expect(l.proximo, contains('12/01/2027'));
    expect(iatfDaVaca(ids[1], '2026-12-20').single.situacao, SituacaoIatf.descartada);
    final s = (await Db.reproducaoAberta(ids[0]))!;
    await Db.lancarDiagnostico(s['id'] as int, 'Prenhe', '2027-01-12');
    await pumpEventQueue();
    l = iatfDaVaca(ids[0], '2027-01-12').single;
    expect((l.rotulo, l.partoPrevisto), ('Prenhe', Db.partoPrevisto('2026-12-13')));
  });
}
