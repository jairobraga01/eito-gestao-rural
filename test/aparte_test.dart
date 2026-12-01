import 'package:eito_gestao_rural/dados/aparte.dart';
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

  Future<int> animal(String brinco, String sexo, {String? nascimento, int? lote}) => Db.inserir('animais', {
        'propriedade_id': pid,
        'brinco': brinco,
        'sexo': sexo,
        'status': 'Ativo',
        'nascimento': nascimento ?? '2024-01-01',
        'lote_id': lote,
      });

  test('cada animal vai para a primeira regra que atende', () async {
    final engorda = await Db.inserir('lotes', {'propriedade_id': pid, 'nome': 'Engorda'});
    final descarte = await Db.inserir('lotes', {'propriedade_id': pid, 'nome': 'Descarte'});
    final a = await animal('1', 'M');
    final b = await animal('2', 'M');
    final c = await animal('3', 'F');
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-05-01', 'peso': 400});
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-06-01', 'peso': 460});
    await Db.inserir('pesagens', {'animal_id': b, 'data': '2026-06-01', 'peso': 300});
    await Db.inserir('reproducoes', {'femea_id': c, 'data': '2026-01-10', 'diagnostico': 'Vazia'});

    final regras = [
      RegraAparte(criterio: 'peso_min', valor: 450, loteId: engorda),
      RegraAparte(criterio: 'vazia', loteId: descarte, porteira: 'Porteira 3'),
      RegraAparte(criterio: 'todos', porteira: 'Volta'),
    ];
    await salvarRegrasAparte(regras);
    expect(regrasAparte().length, 3);
    expect(regrasAparte()[1].porteira, 'Porteira 3');

    final ra = Db.registro('animais', a)!, rb = Db.registro('animais', b)!, rc = Db.registro('animais', c)!;
    expect(destinoAparte(ra, regras, hoje)!.indice, 0);
    expect(destinoAparte(ra, regras, hoje)!.porteira, 'Engorda');
    expect(destinoAparte(rb, regras, hoje)!.indice, 2);
    expect(destinoAparte(rc, regras, hoje)!.indice, 1);
    // Pesou no curral: passa para a engorda.
    expect(destinoAparte(rb, regras, hoje, pesoAgora: 455)!.indice, 0);

    // GMD do animal A: 60 kg em 31 dias.
    expect(fichaAparte(ra, hoje).gmd, closeTo(60 / 31, 1e-9));

    final previa = previaAparte(regras, hoje);
    expect(previa[0]!.length, 1);
    expect(previa[1]!.length, 1);
    expect(previa[2]!.length, 1);

    await apartar(ra, destinoAparte(ra, regras, hoje), hoje);
    expect(Db.registro('animais', a)!['lote_id'], engorda);
    expect(apartadosHoje(hoje), {a: 0});
    expect(apartadosHoje('2026-06-16'), isEmpty);
    await zerarAparteDoDia(hoje);
    expect(apartadosHoje(hoje), isEmpty);
  });

  test('regras de idade, sexo, categoria e sem pesagem', () async {
    final a = await animal('1', 'F', nascimento: '2025-06-01');
    await Db.atualizar('animais', a, {'categoria': 'Novilha'});
    final r = Db.registro('animais', a)!;
    final f = fichaAparte(r, hoje);
    expect(f.meses, 12);
    expect(atendeRegra(RegraAparte(criterio: 'idade_min', valor: 12), r, f, hoje), isTrue);
    expect(atendeRegra(RegraAparte(criterio: 'idade_max', valor: 12), r, f, hoje), isFalse);
    expect(atendeRegra(RegraAparte(criterio: 'sexo', texto: 'F'), r, f, hoje), isTrue);
    expect(atendeRegra(RegraAparte(criterio: 'categoria', texto: 'novilha'), r, f, hoje), isTrue);
    expect(atendeRegra(RegraAparte(criterio: 'sem_peso', valor: 90), r, f, hoje), isTrue);
    expect(destinoAparte(r, const [], hoje), isNull);
  });
}
