import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dossie_credito.dart';
import 'package:eito_gestao_rural/dados/rastreio.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int pid;
  late FakeFirebaseFirestore banco;

  setUp(() async {
    banco = FakeFirebaseFirestore();
    Db.bancoTeste = banco;
    await Db.iniciar('teste');
    pid = Db.pid;
  });

  tearDown(Db.encerrar);

  test('ficha pública: histórico sem valores e publicação com código', () async {
    final id = await Db.inserir('animais', {
      'propriedade_id': pid,
      'brinco': '55',
      'sexo': 'M',
      'status': 'Ativo',
      'nascimento': '2025-02-01',
      'sisbov': '105000000000001',
      'valor_compra': 3000,
    });
    await Db.inserir('pesagens', {'animal_id': id, 'data': '2026-02-01', 'peso': 300});
    await Db.inserir('pesagens', {'animal_id': id, 'data': '2025-08-01', 'peso': 180, 'evento': 'Desmama'});
    await Db.inserir('sanidade', {'animal_id': id, 'data': '2026-03-01', 'produto': 'Ivermectina', 'tipo': 'Antiparasitário', 'carencia': 35});

    final f = fichaPublica(Db.registro('animais', id)!);
    expect(f['brinco'], '55');
    expect(f['sisbov'], '105000000000001');
    expect(f.containsKey('valor_compra'), isFalse);
    expect([for (final p in f['pesagens'] as List) (p as Map)['peso']], [180, 300]);
    expect(((f['sanidade'] as List).single as Map)['carencia'], 35);

    final codigo = await publicarRastreio(id);
    expect(codigo.length, 24);
    expect(Db.registro('animais', id)!['rastreio'], codigo);
    await pumpEventQueue();
    final doc = await banco.collection('rastreio').doc(codigo).get();
    expect(doc.data()!['dono'], 'teste');
    expect(await publicarRastreio(id), codigo); // publicar de novo mantém o link
    expect(htmlEtiquetas([(Db.registro('animais', id)!, codigo)]), contains(linkRastreio(codigo)));

    await removerRastreio(id);
    await pumpEventQueue();
    expect((await banco.collection('rastreio').doc(codigo).get()).exists, isFalse);
    expect(Db.registro('animais', id)!['rastreio'], isNull);
  });

  test('dossiê para crédito: resumo e página', () async {
    await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '1', 'sexo': 'F', 'categoria': 'Vaca', 'status': 'Ativo'});
    await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '2', 'sexo': 'F', 'categoria': 'Vaca', 'status': 'Ativo'});
    await Db.salvarConfig('patrimonio', {
      'precos': {'Vaca': 4000},
      'terra': <String, double>{},
      'bens': [
        {'nome': 'Trator', 'tipo': 'Máquinas e implementos', 'valor': 92000},
      ],
    });
    await Db.inserir('dividas', {
      'credor': 'Banco X',
      'tipo': 'Custeio',
      'parcelas': [
        {'vencimento': '2026-09-01', 'valor': 10000, 'pago': false},
        {'vencimento': '2027-09-01', 'valor': 10000, 'pago': false},
      ],
    });
    final r = resumoCredito('2026-06-15');
    expect(r.valorRebanho, 8000);
    expect(r.patrimonioBruto, 100000);
    expect(r.dividas, 20000);
    expect(r.liquido, 80000);
    expect(r.endividamento, 0.2);
    expect(r.faltando, isNotEmpty);
    final html = htmlDossieCredito('2026-06-15', finalidade: 'Custeio', valorPedido: 50000);
    expect(html, contains('Dossiê para crédito rural'));
    expect(html, contains('Banco X'));
    expect(html, contains('R\$ 50.000,00'));
  });
}
