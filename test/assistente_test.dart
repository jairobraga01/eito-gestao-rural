import 'package:eito_gestao_rural/dados/assistente.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int pid;
  const hoje = '2026-06-15';

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });

  tearDown(Db.encerrar);

  Future<int> animal(String brinco, String sexo, String categoria, {int? lote}) => Db.inserir('animais', {
        'propriedade_id': pid,
        'brinco': brinco,
        'sexo': sexo,
        'categoria': categoria,
        'status': 'Ativo',
        'nascimento': '2022-01-01',
        'lote_id': lote,
      });

  test('normaliza acentos', () {
    expect(normalizar('  Quantas  VACAS estão prenhes? Ação '), 'quantas vacas estao prenhes? acao');
  });

  test('responde contagem, vazias, prenhes, partos, animal e custos', () async {
    final recria = await Db.inserir('lotes', {'propriedade_id': pid, 'nome': 'Recria'});
    final v1 = await animal('101', 'F', 'Vaca');
    final v2 = await animal('102', 'F', 'Vaca');
    final b1 = await animal('201', 'M', 'Garrote', lote: recria);
    await animal('202', 'M', 'Garrote', lote: recria);
    await Db.inserir('reproducoes', {'femea_id': v1, 'data': '2026-01-01', 'diagnostico': 'Vazia', 'data_diagnostico': '2026-02-01'});
    await Db.inserir('reproducoes',
        {'femea_id': v2, 'data': '2025-09-01', 'diagnostico': 'Prenhe', 'parto_previsto': '2026-06-25'});
    await Db.inserir('pesagens', {'animal_id': b1, 'data': '2026-05-01', 'peso': 300});
    await Db.inserir('pesagens', {'animal_id': b1, 'data': '2026-06-01', 'peso': 331});
    await Db.inserir('custos', {'propriedade_id': pid, 'categoria': 'Sanidade', 'valor': 150, 'data': '2026-06-02'});
    await Db.inserir('custos', {'propriedade_id': pid, 'categoria': 'Ração e sal', 'valor': 350, 'data': '2026-06-10'});
    await Db.inserir('custos', {'propriedade_id': pid, 'categoria': 'Ração e sal', 'valor': 999, 'data': '2026-05-10'});

    expect(responder('Quantos animais eu tenho?', hoje).texto, startsWith('4 cabeças'));
    expect(responder('quantos garrotes no lote recria', hoje).texto, startsWith('2 cabeças (garrotes) no lote Recria'));

    final vazias = responder('Quantas vacas estão vazias?', hoje);
    expect(vazias.animais.single['id'], v1);
    expect(vazias.detalhes.single, contains('vazia há 134 dias'));

    expect(responder('vacas prenhes', hoje).animais.single['id'], v2);
    final partos = responder('Partos dos próximos 30 dias', hoje);
    expect(partos.animais.single['id'], v2);
    expect(responder('partos dos próximos 5 dias', hoje).animais, isEmpty);

    final ficha = responder('brinco 201', hoje);
    expect(ficha.ficha, isTrue);
    expect(ficha.detalhes.join(' '), contains('GMD 1,000 kg/dia'));
    expect(ficha.detalhes, contains('Lote Recria'));

    final custos = responder('Quanto gastei este mês?', hoje);
    expect(custos.texto, 'Custos neste mês: R\$ 500,00.');
    expect(custos.detalhes.first, 'Ração e sal: R\$ 350,00');
    expect(responder('custos do mês passado', hoje).texto, 'Custos no mês passado: R\$ 999,00.');

    expect(responder('peso médio do lote recria', hoje).texto, contains('331,0 kg'));
    expect(responder('animais sem pesar há 90 dias', hoje).animais.length, 3);
    expect(responder('xyz abc', hoje).detalhes, exemplosPergunta);
  });
}
