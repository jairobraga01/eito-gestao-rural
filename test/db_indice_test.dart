import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/manejo.dart' show partosDaVaca;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  test('serviços e filhos por vaca acompanham cada mudança', () async {
    final v = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '1', 'sexo': 'F', 'status': 'Ativo'});
    await pumpEventQueue();
    final w = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '2', 'sexo': 'F', 'status': 'Ativo'});
    await pumpEventQueue();
    expect(Db.servicosDaFemea(v), isEmpty);
    final r = await Db.inserir('reproducoes', {'femea_id': v, 'tipo': 'IATF', 'data': '2026-01-10', 'diagnostico': 'Pendente'});
    await pumpEventQueue();
    expect(Db.servicosDaFemea(v).single['diagnostico'], 'Pendente');
    await Db.atualizar('reproducoes', r, {'diagnostico': 'Prenhe'});
    await pumpEventQueue();
    expect(Db.servicosDaFemea(v).single['diagnostico'], 'Prenhe');
    await Db.atualizar('reproducoes', r, {'femea_id': w});
    await pumpEventQueue();
    expect(Db.servicosDaFemea(v), isEmpty);
    expect(Db.servicosDaFemea(w), hasLength(1));
    await Db.excluir('reproducoes', r);
    await pumpEventQueue();
    expect(Db.servicosDaFemea(w), isEmpty);
    await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '3', 'sexo': 'M', 'status': 'Ativo', 'mae_id': v, 'nascimento': '2026-10-01'});
    await pumpEventQueue();
    expect(Db.filhosDe(v), hasLength(1));
    expect(partosDaVaca(v), ['2026-10-01']);
    await pumpEventQueue();
    expect(Db.filhosDe(v), hasLength(1));
  });
}
