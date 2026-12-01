import 'package:eito_gestao_rural/dados/barimetria.dart';
import 'package:eito_gestao_rural/dados/db.dart';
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

  test('fórmula de Schaeffer e falta de comprimento sem ajuste', () {
    expect(pesoSchaeffer(180, 150), closeTo(180 * 180 * 150 / 10840, 1e-9));
    final semAjuste = AjusteFita(fator: 1, pares: 0);
    expect(pesoPorFita(180, 150, semAjuste), closeTo(448.3, 0.1));
    expect(pesoPorFita(180, null, semAjuste), isNull);
  });

  test('ajusta pela balança da fazenda', () async {
    for (var i = 0; i < 5; i++) {
      final id = await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '$i', 'sexo': 'M', 'status': 'Ativo'});
      final pt = 160.0 + i * 10, cc = 140.0 + i * 5;
      final estimado = pesoSchaeffer(pt, cc);
      await lancarPesoFita(id, '2026-06-01', estimado, pt, cc);
      // A balança deu 10% a mais, 3 dias depois.
      await Db.inserir('pesagens', {'animal_id': id, 'data': '2026-06-04', 'peso': estimado * 1.1});
    }
    final pares = paresCalibracao();
    expect(pares.length, 5);
    final aj = ajusteFita(pares);
    expect(aj.fator, closeTo(1.1, 0.01));
    expect(aj.soPerimetro, isTrue);
    expect(pesoPorFita(180, 150, aj), closeTo(pesoSchaeffer(180, 150) * 1.1, 1));
    expect(pesoPorFita(180, null, aj), isNotNull);
  });
}
