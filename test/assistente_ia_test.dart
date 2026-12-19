import 'package:eito_gestao_rural/dados/assistente.dart';
import 'package:eito_gestao_rural/dados/assistente_ia.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const hoje = '2026-06-15';

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  test('pergunta desconhecida fica marcada para ir à IA', () {
    expect(responder('qual a melhor época para vermifugar?', hoje).entendeu, isFalse);
    expect(responder('quantos animais eu tenho?', hoje).entendeu, isTrue);
  });

  test('resumo para a IA traz rebanho, IATF, vacinas e financeiro', () async {
    final pid = Db.pid;
    final v1 = await Db.inserir('animais',
        {'propriedade_id': pid, 'brinco': '101', 'sexo': 'F', 'categoria': 'Vaca', 'status': 'Ativo', 'nascimento': '2020-01-01'});
    await Db.inserir('protocolos', {
      'propriedade_id': pid,
      'nome': 'Lote 1',
      'inicio': '2026-06-10',
      'femeas': [v1],
      'etapas': [
        {'dia': 0, 'nome': 'Implante'},
        {'dia': 8, 'nome': 'Retirada'},
        {'dia': 10, 'nome': 'IATF'},
      ],
    });
    await Db.inserir('sanidade', {'animal_id': v1, 'produto': 'Aftosa', 'data': '2026-01-01', 'proxima': '2026-06-20'});
    await Db.inserir('custos', {'propriedade_id': pid, 'categoria': 'Sanidade', 'valor': 150, 'data': '2026-06-02'});

    final c = contextoParaIa(hoje);
    expect(c, contains('Hoje: 15/06/2026'));
    expect(c, contains('## Quantos animais eu tenho?'));
    expect(c, contains('D8 · Retirada · Lote 1 · 1 vacas'));
    expect(c, contains('20/06/2026: Aftosa (1 animais)'));
    expect(c, contains('## Quanto gastei este mês?'));
  });
}
