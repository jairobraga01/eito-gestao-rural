import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/pastejo.dart';
import 'package:eito_gestao_rural/dados/volumoso.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// Desempenho, sincronização e telas da auditoria interna nº 2 (PR 7).
/// A nuvem de teste entrega as escutas depois: espera antes de conferir.
Future<void> esperar() => Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(() async {
    Db.papel.value = 'dono';
    await Db.encerrar();
  });

  test('saída de parte do gado não libera o piquete (3.12)', () async {
    final q = await Db.inserir('piquetes', {'nome': 'P5', 'propriedade_id': Db.pid});
    await Db.inserir('pastagens', {'piquete_id': q, 'data': '2026-03-01', 'tipo': 'Entrada de animais', 'quantidade': '80 cab.'});
    await Db.inserir('pastagens', {'piquete_id': q, 'data': '2026-03-10', 'tipo': 'Saída de animais', 'quantidade': '15 cab.'});
    expect(ocupacoes(q, '2026-03-31'), [('2026-03-01', '2026-03-31')]);
    await Db.inserir('pastagens', {'piquete_id': q, 'data': '2026-03-20', 'tipo': 'Saída de animais', 'quantidade': '65 cab.'});
    expect(ocupacoes(q, '2026-03-31'), [('2026-03-01', '2026-03-20')]);
  });

  test('trocar de lote fica no histórico do animal (7.3)', () async {
    final l1 = await Db.inserir('lotes', {'nome': 'Recria', 'propriedade_id': Db.pid});
    final a = await Db.inserir('animais', {'brinco': '120', 'sexo': 'M', 'status': 'Ativo', 'lote_id': l1, 'propriedade_id': Db.pid, 'data_entrada': '2026-03-01'});
    final l2 = await Db.salvarLote({'nome': 'Engorda', 'data_inicial': '2026-08-01'}, animais: [a]);
    final mov = Db.registro('animais', a)!['movimentos'] as List;
    expect(mov.length, 2);
    expect((mov.last as Map)['lote_id'], l2);
    expect((mov.last as Map)['data'], '2026-08-01');
  });

  test('retiradas de volumoso vão item a item (3.11)', () async {
    final id = await salvarVolumoso({'nome': 'Silagem', 'tipo': 'Silagem de milho', 'toneladas': 100});
    Volumoso v() => volumosos().firstWhere((x) => x.reg['id'] == id);
    await esperar();
    await retirarVolumoso(v(), '2026-07-01', 8);
    await esperar();
    await retirarVolumoso(v(), '2026-07-01', 8);
    await esperar();
    expect(v().retirado, 16);
    await desfazerRetirada(v(), 0);
    await esperar();
    expect(v().retirado, 8);
    final nuvem = await Db.banco.collection('usuarios').doc(Db.dono).collection('volumosos').doc('$id').get();
    expect((nuvem.data()!['retiradas'] as List).length, 1);
  });

  test('excluir a propriedade leva máquinas, funcionários e romaneios (1.15)', () async {
    final p = await Db.inserir('propriedades', {'nome': 'Velha'});
    final m = await Db.inserir('maquinas', {'nome': 'Trator', 'propriedade_id': p});
    await Db.inserir('manutencoes', {'maquina_id': m, 'tipo': 'Óleo'});
    await Db.inserir('funcionarios', {'nome': 'Zé', 'propriedade_id': p});
    await Db.inserir('abates', {'propriedade_id': p});
    await esperar();
    await Db.excluir('propriedades', p);
    await esperar();
    for (final t in ['maquinas', 'manutencoes', 'funcionarios', 'abates']) {
      expect(Db.registros(t), isEmpty, reason: t);
    }
  });
}
