import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/forragem.dart';
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/dados/maquinas.dart';
import 'package:eito_gestao_rural/dados/metas.dart';
import 'package:eito_gestao_rural/dados/pnib.dart';
import 'package:eito_gestao_rural/dados/romaneio.dart';
import 'package:eito_gestao_rural/dados/troca.dart';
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

  Future<int> animal(String brinco, String sexo, {String? sisbov, String? nascimento, String? categoria, int? piquete}) =>
      Db.inserir('animais', {
        'propriedade_id': pid,
        'brinco': brinco,
        'sexo': sexo,
        'status': 'Ativo',
        'sisbov': sisbov,
        'nascimento': nascimento,
        'categoria': categoria,
        'piquete_id': piquete,
      });

  test('PNIB: fêmeas primeiro, número oficial e planilha', () async {
    final m = await animal('1', 'M', nascimento: '2020-01-01');
    final f2 = await animal('2', 'F', nascimento: '2023-01-01');
    await animal('3', 'F', nascimento: '2021-01-01');
    await animal('4', 'M', sisbov: '105000000000001');
    var s = situacaoPnib();
    expect(s.ativos, 4);
    expect(s.identificados, 1);
    expect([for (final a in s.semNumero) a['brinco']], ['3', '2', '1']);
    expect(s.femeasSemNumero, 2);
    await gravarNumeroOficial(m, ' 105 000000000002 ');
    s = situacaoPnib();
    expect(s.identificados, 2);
    expect(Db.registro('animais', m)!['sisbov'], '105000000000002');
    await expectLater(gravarNumeroOficial(f2, '105000000000001'), throwsA(isA<RegistroDuplicado>()));
    final csv = csvIdentificacao();
    expect(csv.split('\n').first, startsWith('numero_oficial;brinco'));
    expect(csv, contains('105000000000002;1;'));
  });

  test('romaneio: rendimento por animal, total e uso na projeção', () async {
    final a = await animal('1', 'M');
    final b = await animal('2', 'M');
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-05-01', 'peso': 540});
    await Db.inserir('pesagens', {'animal_id': b, 'data': '2026-05-01', 'peso': 500});
    await Db.inserir('pesagens', {'animal_id': b, 'data': '2026-07-01', 'peso': 999}); // depois da venda: não conta
    final venda = await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-06-01'}, [a, b]);
    final v = Db.registro('saidas', venda)!;
    expect(vendasParaRomaneio().single['id'], venda);
    final itens = itensDaVenda(v);
    expect([for (final i in itens) i['peso_vivo']], [540, 500]);
    await salvarRomaneio({
      'saida_id': venda,
      'preco_arroba': 300,
      'descontos': 100,
      'itens': [
        {'animal_id': a, 'peso_vivo': 540, 'carcaca': 297},
        {'animal_id': b, 'peso_vivo': 500, 'carcaca': 270},
      ],
    });
    final r = ResultadoAbate(romaneioDaVenda(venda)!);
    expect(r.carcaca, 567);
    expect(r.rendimento, closeTo(567 / 1040, 1e-9));
    expect(r.valor, closeTo(567 / 15 * 300 - 100, 1e-9));
    expect(rendimentoMedio()!.$1, closeTo(567 / 1040, 1e-9));
    await Db.salvarConfig('abate', {'alvo': 540, 'rendimento': 52, 'arroba': 300});
    await usarRendimentoNaProjecao(rendimentoMedio()!.$1);
    expect(Db.registro('config', 'abate')!['rendimento'], 54.5);
    expect(Db.registro('config', 'abate')!['alvo'], 540);
    // Só os totais.
    final t = ResultadoAbate({'carcaca_total': 270, 'peso_vivo_total': 500});
    expect(t.rendimento, 0.54);
  });

  test('metas: farol e GMD recente', () async {
    const i = IndicadorMeta('gmd', 'GMD', 'kg/dia');
    expect(farol(i, 0.5, 0.6), Farol.verde);
    expect(farol(i, 0.5, 0.46), Farol.amarelo);
    expect(farol(i, 0.5, 0.3), Farol.vermelho);
    expect(farol(i, null, 0.3), Farol.semMeta);
    const c = IndicadorMeta('custo', 'Custo', 'R\$', menorMelhor: true);
    expect(farol(c, 200, 190), Farol.verde);
    expect(farol(c, 200, 215), Farol.amarelo);
    final a = await animal('1', 'M');
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-04-01', 'peso': 300});
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-06-01', 'peso': 361});
    expect(gmdRecente('2026-06-15'), closeTo(61 / 61, 1e-9));
    await salvarMetas({'gmd': 0.8, 'prenhez': null});
    expect(metaDe('gmd'), 0.8);
    expect(metaDe('prenhez'), isNull);
    expect(realizado('2026-06-15').keys, containsAll(['gmd', 'custo_arroba']));
  });

  test('relação de troca e histórico', () async {
    final c = ContaTroca(pesoBoi: 540, rendimento: 0.5, arroba: 300, precoReposicao: 2700);
    expect(c.arrobasBoi, 18);
    expect(c.valorBoi, 5400);
    expect(c.relacao, 2);
    await salvarTroca('2026-06-15', 'Bezerro desmamado', c);
    await salvarTroca('2026-06-15', 'Bezerro desmamado', c); // mesmo dia e tipo: substitui
    expect(historicoTroca().length, 1);
    expect(historicoTroca().first['relacao'], 2);
  });

  test('orçamento forrageiro: capacidade, seca e matéria seca', () async {
    final p = await Db.inserir('piquetes', {'propriedade_id': pid, 'nome': 'P1', 'area': 10, 'capacidade': 1.5});
    await Db.inserir('piquetes', {'propriedade_id': pid, 'nome': 'Sem cap', 'area': 5});
    for (var i = 0; i < 12; i++) {
      final a = await animal('$i', 'M', piquete: p);
      await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-06-01', 'peso': 450});
    }
    await animal('fora', 'F', categoria: 'Vaca'); // fora de piquete: 450 kg pela categoria
    await salvarAjustesForragem(50, 5, 2.5);
    final o = orcamentoForrageiro();
    expect(o.uaAtual, closeTo(13, 1e-9));
    expect(o.capacidadeAguas, 15);
    expect(o.capacidadeSeca, 7.5);
    expect(o.sobraSeca, closeTo(-5.5, 1e-9));
    expect(o.piquetesSemCapacidade, ['Sem cap']);
    expect(o.toneladasMsSeca, closeTo(5.5 * 450 * 0.025 * 150 / 1000, 1e-9));
  });

  test('máquinas: óleo, revisão, consumo e custo', () async {
    final id = await salvarMaquina({'nome': 'Trator', 'unidade': 'h', 'horimetro_inicial': 1000, 'intervalo_oleo': 250, 'intervalo_revisao': 500});
    final m = Db.registro('maquinas', id)!;
    await lancarManutencao(m, {'tipo': 'Abastecimento', 'data': '2026-03-01', 'horimetro': 1100, 'litros': 100, 'valor': 600});
    await lancarManutencao(m, {'tipo': 'Troca de óleo', 'data': '2026-04-01', 'horimetro': 1200, 'valor': 400});
    await lancarManutencao(m, {'tipo': 'Abastecimento', 'data': '2026-05-01', 'horimetro': 1300, 'litros': 150, 'valor': 900});
    final s = situacaoMaquina(m, '2026-06-15');
    expect(s.horimetro, 1300);
    expect(s.faltaOleo, 150); // 1200 + 250 - 1300
    expect(s.faltaRevisao, 200); // 1000 + 500 - 1300
    expect(s.gastoAno, 1900);
    expect(s.consumo, closeTo(250 / 200, 1e-9));
    final custos = Db.registros('custos').where((c) => c['categoria'] == 'Combustível e máquinas').toList();
    expect(custos.length, 3);
    await pumpEventQueue();
    await excluirManutencao(manutencoesDa(id).first);
    await pumpEventQueue();
    expect(Db.registros('custos').where((c) => c['categoria'] == 'Combustível e máquinas').length, 2);
  });

  test('funcionários: diárias devidas, pagamentos e custo de mão de obra', () async {
    final d = await salvarFuncionario({'nome': 'Zé', 'forma': 'Diária', 'diaria': 120});
    final f = Db.registro('funcionarios', d)!;
    await lancarPagamento(f, {'tipo': diariasTrabalhadas, 'data': '2026-06-05', 'dias': 5, 'valor': 600});
    await lancarPagamento(f, {'tipo': 'Adiantamento', 'data': '2026-06-06', 'valor': 200});
    var c = contaDoMes(f, '2026-06');
    expect(c.devido, 600);
    expect(c.pago, 200);
    expect(c.saldo, 400);
    expect(c.dias, 5);
    expect(Db.registros('custos').where((x) => x['categoria'] == 'Mão de obra').length, 1);
    final m = await salvarFuncionario({'nome': 'Ana', 'forma': 'Mensal', 'salario': 2000});
    final fm = Db.registro('funcionarios', m)!;
    await lancarPagamento(fm, {'tipo': 'Salário', 'data': '2026-06-30', 'valor': 2000});
    c = contaDoMes(fm, '2026-06');
    expect(c.saldo, 0);
    expect(folhaDoAno(2026), 2200);
    await pumpEventQueue();
    await excluirPagamento(lancamentosDe(m).first);
    await pumpEventQueue();
    expect(folhaDoAno(2026), 200);
  });
}
