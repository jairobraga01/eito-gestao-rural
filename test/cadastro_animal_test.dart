import 'package:eito_gestao_rural/dados/cadastro_animal.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  Future<int> animal(Map<String, Object?> v) =>
      Db.inserir('animais', {'propriedade_id': Db.pid, 'status': 'Ativo', 'sexo': 'F', ...v});

  test('brinco: zeros não contam, troca guarda o antigo e a busca acha', () async {
    final v = await animal({'brinco': '07', 'categoria': 'Vaca'});
    await pumpEventQueue();
    expect(Db.codigoBrinco('7'), Db.codigoBrinco('07'));
    final antigos = trocaDeBrinco(Db.registro('animais', v)!, '120', '2026-12-04')!;
    await Db.atualizar('animais', v, {'brinco': '120', 'brincos_antigos': antigos});
    await pumpEventQueue();
    expect((await Db.buscarPorCodigo('7'))!['id'], v);
    expect((await Db.animais(busca: '07')).single['id'], v);
    expect(brincosAntigos(Db.registro('animais', v)!).single['brinco'], '07');
  });

  test('dentição, categoria sugerida, alertas e descarte pela Embrapa', () async {
    expect(idadePelosDentes('4 dentes'), '30 a 36 meses');
    expect(nascimentoPelosDentes('2 dentes', '2026-12-04'), '2024-09-04');
    final mae = await animal({'brinco': '10', 'categoria': 'Novilha', 'nascimento': '2014-01-10'});
    await animal({'brinco': '11', 'sexo': 'M', 'mae_id': mae, 'nascimento': '2025-09-01', 'categoria': 'Bezerro'});
    await Db.inserir('sanidade', {'animal_id': mae, 'data': '2026-11-20', 'produto': 'Ivermectina', 'carencia': 35, 'proxima': '2026-11-30'});
    await pumpEventQueue();
    final a = Db.registro('animais', mae)!;
    expect(categoriaSugerida(a, '2026-12-04'), 'Vaca'); // já pariu
    final textos = [for (final x in alertasAnimal(a, '2026-12-04')) x.texto];
    expect(textos.any((t) => t.contains('carência de Ivermectina')), isTrue);
    expect(textos.any((t) => t.contains('venceu em 30/11/2026')), isTrue);
    expect(textos.any((t) => t.contains('deveria ser Vaca')), isTrue);
    expect(motivosDescarteSugerido(a, '2026-12-04'), contains('12 anos de idade'));
    await marcarDescarte(mae, 'Idade', '2026-12-04');
    await pumpEventQueue();
    expect(paraDescarte().single['descarte_motivo'], 'Idade');
  });

  test('resumo, avaliação, movimentos, linha do tempo e ficha', () async {
    final l1 = await Db.inserir('lotes', {'propriedade_id': Db.pid, 'nome': 'Recria'});
    final l2 = await Db.inserir('lotes', {'propriedade_id': Db.pid, 'nome': 'Engorda'});
    final v = await animal({'brinco': '30', 'sexo': 'M', 'categoria': 'Garrote', 'lote_id': l1, 'data_entrada': '2026-06-01', 'valor_entrada': 2500});
    await Db.inserir('pesagens', {'animal_id': v, 'data': '2026-06-01', 'peso': 300});
    await Db.inserir('pesagens', {'animal_id': v, 'data': '2026-09-01', 'peso': 360});
    await Db.salvarConfig('abate', {'rendimento': 52, 'arroba': 300});
    await pumpEventQueue();
    await Db.moverAnimais([Db.registro('animais', v)!], {'lote_id': l2}, '2026-09-01');
    await salvarAvaliacao(v, {'data': '2026-09-01', 'estrutura': 4, 'precocidade': 5, 'musculatura': 4, 'temperamento': 2, 'dentes': '2 dentes', 'perimetro_escrotal': 32});
    await salvarOcorrenciaAnimal(Db.registro('animais', v)!, {'tipo': 'Machucado', 'data': '2026-10-01'});
    await pumpEventQueue();
    final a = Db.registro('animais', v)!;
    final r = resumoAnimal(a, '2026-12-04');
    expect((r.peso, r.idade, r.idadeEstimada), (360.0, '24 a 30 meses', true));
    expect(r.valorHoje, closeTo(360 * 0.52 / 15 * 300, 0.01));
    expect(r.custo, 2500);
    expect(epmuras(ultimaAvaliacao(a)!), 'E4 P5 M4');
    expect(a['perimetro_escrotal'], 32);
    final movs = movimentosDo(a, '2026-12-04');
    expect([for (final m in movs) m.lote], ['Engorda', 'Recria']);
    expect(movs.last.ganho, 60);
    final tipos = {for (final e in linhaDoTempo(a, '2026-12-04')) e.tipo};
    expect(tipos.containsAll(['pesagem', 'avaliacao', 'ocorrencia', 'movimento', 'entrada']), isTrue);
    expect(textoFichaAnimal(a, '2026-12-04'), contains('Avaliação: E4 P5 M4'));
    expect(fichaAnimalHtml(a, '2026-12-04'), contains('Último peso'));

    final n = await editarVarios([v], {'raca': 'Nelore', 'categoria': 'Vaca', 'pelagem': 'Branca'});
    await pumpEventQueue();
    expect(n, 1);
    final e = Db.registro('animais', v)!;
    expect((e['raca'], e['categoria'], e['pelagem']), ('Nelore', 'Garrote', 'Branca')); // Vaca não serve para macho
  });
}
