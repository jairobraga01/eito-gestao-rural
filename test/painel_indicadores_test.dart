import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/painel_indicadores.dart';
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

  Indicador ind(PainelIndicadores p, String k) => p.indicadores.firstWhere((i) => i.chave == k);

  test('referência: menor é melhor e maior é melhor', () {
    expect(refDesembolso.cor(80), CorFaixa.verde);
    expect(refDesembolso.cor(120), CorFaixa.amarelo);
    expect(refDesembolso.cor(150), CorFaixa.vermelho);
    expect(refGmd.cor(0.6), CorFaixa.verde);
    expect(refGmd.cor(0.4), CorFaixa.amarelo);
    expect(refGmd.cor(0.2), CorFaixa.vermelho);
    expect(refGmd.cor(null), CorFaixa.semDado);
    expect(refLotacao.posicao(5), 1);
    expect(refLotacao.posicao(-1), 0);
  });

  test('sem lançamentos, tudo fica sem dados e não há nota', () {
    final p = painelIndicadores('2026-12-20');
    expect(p.indicadores.every((i) => i.cor == CorFaixa.semDado), isTrue);
    expect(p.nota, isNull);
  });

  test('calcula os cinco indicadores dos últimos 12 meses', () async {
    await Db.atualizar('propriedades', pid, {'area_pastagem': 10});
    final ids = <int>[];
    for (var i = 0; i < 10; i++) {
      ids.add(await Db.inserir('animais',
          {'propriedade_id': pid, 'brinco': '$i', 'sexo': 'M', 'status': 'Ativo', 'categoria': 'Boi'}));
    }
    // Pesagens: 450 kg → 510 kg em 100 dias = 0,6 kg/dia.
    for (final id in ids) {
      await Db.inserir('pesagens', {'animal_id': id, 'data': '2026-09-01', 'peso': 450});
      await Db.inserir('pesagens', {'animal_id': id, 'data': '2026-12-10', 'peso': 510});
    }
    // 12.000 em 12 meses ÷ 10 cab ÷ 12 = R$ 100/cab/mês; a de 2025 fica fora.
    await Db.inserir('custos', {'propriedade_id': pid, 'data': '2026-03-01', 'valor': 9000, 'categoria': 'Ração e sal'});
    await Db.inserir('custos', {'propriedade_id': pid, 'data': '2026-06-01', 'valor': 3000, 'categoria': 'Sanidade'});
    await Db.inserir('custos', {'propriedade_id': pid, 'data': '2025-06-01', 'valor': 50000});
    await Db.inserir('saidas', {'propriedade_id': pid, 'data': '2026-05-01', 'tipo': 'Morte', 'quantidade': 1});
    await Db.inserir('saidas', {
      'propriedade_id': pid,
      'data': '2026-08-01',
      'tipo': 'Venda',
      'quantidade': 2,
      'valor_total': 6000,
      'arrobas': 20,
    });

    final p = painelIndicadores('2026-12-20', arrobaReferencia: 300);
    expect(ind(p, 'desembolso').valor, closeTo(100, 0.01));
    expect(ind(p, 'desembolso').cor, CorFaixa.amarelo);
    expect(ind(p, 'gmd').valor, closeTo(0.6, 0.001));
    expect(ind(p, 'gmd').cor, CorFaixa.verde);
    // 10 × 510 kg = 11,33 UA em 10 ha.
    expect(ind(p, 'lotacao').valor, closeTo(1.133, 0.01));
    expect(ind(p, 'lotacao').cor, CorFaixa.amarelo);
    expect(ind(p, 'mortalidade').valor, closeTo(1 / 11, 0.001));
    expect(ind(p, 'mortalidade').cor, CorFaixa.vermelho);
    expect(ind(p, 'venda').valor, 300);
    expect(ind(p, 'venda').cor, CorFaixa.verde);
    expect(p.despesasPorCategoria.first, ('Ração e sal', 9000.0));
    expect(p.nota, ((60 + 100 + 60 + 20 + 100) / 5).round());
  });
}
