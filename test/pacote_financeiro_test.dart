import 'package:eito_gestao_rural/dados/carbono.dart';
import 'package:eito_gestao_rural/dados/contratos.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dossie_origem.dart';
import 'package:eito_gestao_rural/dados/extrato_ofx.dart';
import 'package:eito_gestao_rural/dados/reforma_tributaria.dart';
import 'package:eito_gestao_rural/dados/simulador.dart';
import 'package:eito_gestao_rural/dados/vitrine.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const ofx = '''
OFXHEADER:100
<OFX><BANKMSGSRSV1><STMTTRNRS><STMTRS><BANKTRANLIST>
<STMTTRN><TRNTYPE>DEBIT<DTPOSTED>20261105120000[-3:BRT]<TRNAMT>-1500.00<FITID>A1<MEMO>PIX RACAO
<STMTTRN><TRNTYPE>CREDIT<DTPOSTED>20261110<TRNAMT>8200,50<FITID>A2<NAME>TED FRIGORIFICO
<STMTTRN><TRNTYPE>DEBIT<DTPOSTED>20261112<TRNAMT>-99.90<FITID>A3<MEMO>TARIFA
</BANKTRANLIST></STMTRS></STMTTRNRS></BANKMSGSRSV1></OFX>
''';

void main() {
  late int pid;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });

  tearDown(Db.encerrar);

  test('carbono: metano por animal e pegada do rebanho', () async {
    expect(metanoAno(450), closeTo(88.5, 0.5));
    final a = await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '1', 'sexo': 'M', 'status': 'Ativo', 'categoria': 'Boi'});
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-03-01', 'peso': 400});
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-09-01', 'peso': 500});
    final p = pegadaCarbono('2026-11-30');
    expect(p.cabecas, 1);
    expect(p.ganhoKg, 100);
    expect(p.co2eT, closeTo(metanoAno(500) * 28 / 1000, 0.01));
    expect(p.intensidade, greaterThan(0));
  });

  test('extrato OFX: lê e concilia com as contas', () async {
    final t = lerOfx(ofx);
    expect(t.length, 3);
    expect(t[0].data, '2026-11-05');
    expect(t[0].valor, -1500);
    expect(t[1].valor, 8200.5);
    expect(t[1].entrada, isTrue);
    await Db.inserir('contas', {
      'propriedade_id': pid, 'tipo': 'Despesa', 'valor': 1500.0, 'vencimento': '2026-11-03', 'pago': false, //
    });
    final c = conciliar(t);
    expect(c[0].situacao, SituacaoOfx.bate);
    expect(c[1].situacao, SituacaoOfx.nova);
    await confirmarConciliacao(c[0]);
    await pumpEventQueue();
    await lancarDoExtrato(t[2], 'Despesas bancárias');
    await pumpEventQueue();
    final d = conciliar(t);
    expect(d[0].situacao, SituacaoOfx.jaImportada);
    expect(d[2].situacao, SituacaoOfx.jaImportada);
    expect(d[1].situacao, SituacaoOfx.nova);
  });

  test('contratos: pastoreio, arrendamento com reajuste e cobranças', () async {
    final id = await salvarContrato({
      'tipo': 'Pastoreio', 'parte': 'Zé', 'papel': 'recebo', 'inicio': '2026-09-15', 'cabecas': 50, 'preco_cab_mes': 40.0, //
      'movimentos': [
        {'data': '2026-10-20', 'cabecas': 80},
      ],
    });
    final c = Db.registro('contratos', id)!;
    expect(cabecasEm(c, '2026-10-01'), 50);
    expect(valorDoMes(c, '2026-11'), 3200);
    expect(mesesPendentes(c, '2026-11-30'), ['2026-09', '2026-10', '2026-11']);
    expect(await lancarCobranca(c, '2026-11'), isTrue);
    await pumpEventQueue();
    expect(await lancarCobranca(c, '2026-11'), isFalse);
    expect(mesesPendentes(c, '2026-11-30'), isNot(contains('2026-11')));
    final conta = Db.registros('contas').single;
    expect(conta['tipo'], 'Receita');
    expect(conta['vencimento'], '2026-11-10');

    final arr = {'tipo': 'Arrendamento', 'inicio': '2024-01-01', 'valor_mensal': 1000.0, 'reajuste_pct': 10.0};
    expect(valorDoMes(arr, '2024-06'), 1000);
    expect(valorDoMes(arr, '2026-02'), 1210);
    final a = acertoParceria({'percentual': 60.0}, 100);
    expect(a.minha, 60);
    expect(a.dele, 40);
  });

  test('reforma tributária: faturamento e despesas com nota', () async {
    await Db.inserir('contas', {'propriedade_id': pid, 'tipo': 'Receita', 'valor': 360000.0, 'vencimento': '2026-06-10', 'pago': true, 'pago_em': '2026-06-10'});
    await Db.inserir('contas', {
      'propriedade_id': pid, 'tipo': 'Despesa', 'valor': 300.0, 'vencimento': '2026-06-10', 'pago': true, 'pago_em': '2026-06-10', //
      'tipo_doc': 1, 'num_doc': '123', 'categoria': 'Insumos',
    });
    await Db.inserir('contas', {
      'propriedade_id': pid, 'tipo': 'Despesa', 'valor': 100.0, 'vencimento': '2026-06-10', 'pago': true, 'pago_em': '2026-06-10', //
      'tipo_doc': 6, 'categoria': 'Insumos',
    });
    final p = painelReforma('2026-11-30');
    expect(p.faturamento12m, 360000);
    expect(p.percentualLimite, closeTo(0.1, 0.001));
    expect(p.despesasComNota, 300);
    expect(p.despesasSemNota, 100);
  });

  test('simulador: arrobas, margem e mudança de lotação', () {
    const c = Cenario(areaHa: 100, lotacao: 1, gmd: 0.5, precoArroba: 300, custoCabMes: 50, rendimento: 0.5, pesoMedio: 450);
    expect(c.cabecas, 100);
    expect(c.kgGanhosAno, closeTo(18250, 0.01));
    expect(c.arrobas, closeTo(608.33, 0.01));
    expect(c.custo, 60000);
    final d = c.copia(lotacao: 2);
    expect(d.cabecas, 200);
    expect(d.margem, closeTo(c.margem * 2, 0.01));
    expect(cenarioAtual('2026-11-30').areaHa, greaterThan(0));
  });

  test('vitrine e dossiê de origem', () async {
    final a = await Db.inserir('animais', {
      'propriedade_id': pid, 'brinco': '9', 'sexo': 'M', 'status': 'Ativo', 'categoria': 'Garrote', 'raca': 'Nelore', //
      'nascimento': '2025-05-30',
    });
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-11-01', 'peso': 300});
    final r = resumoVitrine([Db.registro('animais', a)!], '2026-11-30');
    expect(r['cabecas'], 1);
    expect(r['raca'], 'Nelore');
    expect(r['peso_medio'], 300);
    expect(r.containsKey('brinco'), isFalse);

    await Db.inserir('entradas', {'propriedade_id': pid, 'tipo': 'Compra', 'data': '2026-05-01', 'quantidade': 10, 'gta': '123'});
    final d = dossieOrigem('2026-11-30');
    expect(d.compras.length, 1);
    expect(d.pendencias.any((p) => p.contains('CAR da fazenda de origem')), isTrue);
    expect(htmlDossieOrigem('2026-11-30', produtor: 'Fulano'), contains('Fulano'));
  });
}
