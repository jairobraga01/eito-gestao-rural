import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/genetica.dart';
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

  Future<int> bezerro(String brinco, double desmama, String pai, {double? nascer}) async {
    final id = await Db.inserir('animais', {
      'propriedade_id': pid,
      'brinco': brinco,
      'sexo': 'M',
      'status': 'Ativo',
      'nascimento': '2025-01-01',
      'pai': pai,
    });
    if (nascer != null) await Db.inserir('pesagens', {'animal_id': id, 'data': '2025-01-01', 'peso': nascer, 'evento': 'Nascimento'});
    await Db.inserir('pesagens', {'animal_id': id, 'data': '2025-07-20', 'peso': desmama, 'evento': 'Desmama'}); // 200 dias
    return id;
  }

  test('P205, índice no grupo, reposição, descarte e touros', () async {
    final a = await bezerro('1', 180, 'Lento', nascer: 30);
    await bezerro('2', 200, 'Lento', nascer: 30);
    await bezerro('3', 220, 'Bravo', nascer: 30);
    final d = await bezerro('4', 240, 'Bravo', nascer: 30);

    final l = avaliarRebanho();
    expect(l.length, 4);
    final ava = l.firstWhere((x) => x.animal['id'] == a);
    expect(ava.p205, closeTo((180 - 30) / 200 * 205 + 30, 1e-9));
    expect(ava.gmdPre, closeTo(150 / 200, 1e-9));
    expect(ava.classe, 'Descarte');
    expect(l.first.animal['id'], d);
    expect(l.first.classe, 'Reposição');
    final media = l.fold(0.0, (s, x) => s + x.indice!) / l.length;
    expect(media, closeTo(100, 1e-9));

    final touros = mediaPorTouro();
    expect(touros.first.touro, 'Bravo');
    expect(touros.first.filhos, 2);
    expect(touros.first.media, greaterThan(100));
  });

  test('sem peso ao nascer usa a média do rebanho; P365 com pesagem ao ano', () async {
    final a = await bezerro('1', 200, '', nascer: 34);
    final b = await bezerro('2', 210, '');
    await Db.inserir('pesagens', {'animal_id': b, 'data': '2026-01-01', 'peso': 300}); // 365 dias
    final l = avaliarRebanho();
    final ab = l.firstWhere((x) => x.animal['id'] == b);
    expect(ab.pnEstimado, isTrue);
    expect(ab.pn, 34);
    // 90 kg em 165 dias depois da desmama.
    expect(ab.p365, closeTo(90 / 165 * 160 + ab.p205!, 1e-9));
    expect(l.firstWhere((x) => x.animal['id'] == a).p365, isNull);
    // Grupo com 2 animais: sem classificação.
    expect(ab.classe, 'Sem comparação');
  });
}
