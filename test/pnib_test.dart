import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/pnib.dart';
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

  Future<int> animal(String brinco, String sexo, {String? rfid, String? nascimento}) => Db.inserir('animais', {
        'propriedade_id': pid,
        'brinco': brinco,
        'sexo': sexo,
        'status': 'Ativo',
        'rfid': rfid,
        'nascimento': nascimento,
      });

  test('número PNIB: 076 + 12 dígitos, manejo e avisos', () {
    expect(ehNumeroPnib('076 123456 789012'), isTrue);
    expect(ehNumeroPnib('105000000000001'), isFalse);
    expect(formatarPnib('076123456789012'), '076 123456 789012');
    expect(numeroManejo('076123456789012'), '789012');
    expect(avisoNumero('076123456789012'), isNull);
    expect(avisoNumero('07612345'), contains('15 dígitos'));
    expect(avisoNumero('105000000000001'), contains('SISBOV'));
  });

  test('cronograma da Portaria 1.730/2026 (adiado em um ano)', () {
    expect(etapaPnib('2025-06-01').numero, 1);
    expect(etapaPnib('2027-12-31').numero, 2);
    expect(etapaPnib('2028-01-01').numero, 3);
    expect(etapaPnib('2030-12-31').numero, 3);
    expect(etapaPnib('2031-01-01').numero, 4);
    expect(etapaPnib('2033-12-31').numero, 4);
    expect(etapaPnib('2034-01-01').numero, 5);
  });

  test('etapa 3: fêmea vacinada contra brucelose fica obrigada; etapa 4: todos', () async {
    final bezerra = await animal('10', 'F', nascimento: '2026-08-01');
    await animal('11', 'F', nascimento: '2026-08-01');
    final boi = await animal('12', 'M', nascimento: '2024-01-01');
    await Db.inserir('sanidade', {'animal_id': bezerra, 'data': '2026-12-01', 'tipo': 'Vacinação', 'produto': 'Brucelose B19'});
    await pumpEventQueue();

    expect(situacaoPnib(hoje: '2027-12-01').obrigatorios, isEmpty);
    final s3 = situacaoPnib(hoje: '2028-03-01');
    expect([for (final o in s3.obrigatorios) o.$1['brinco']], ['10']);
    expect(s3.semNumero.first['brinco'], '10');
    expect(s3.femeasVacinadasSemNumero, 1);
    expect(situacaoPnib(hoje: '2031-02-01').obrigatorios.length, 3);

    // Venda: avisa só quem movimenta; morte não.
    expect(avisoSaidaPnib([bezerra, boi], '2028-03-01', 'Venda'), contains('10 (Fêmea vacinada'));
    expect(avisoSaidaPnib([bezerra], '2028-03-01', 'Morte'), isNull);
    expect(avisoSaidaPnib([boi], '2028-03-01', 'Venda'), isNull);
    expect(avisoSaidaPnib([boi], '2034-02-01', 'Transferência'), contains('proibido'));

    // Protocolo privado: na etapa 3 todos ficam obrigados.
    await salvarConfigPnib({'protocolo_privado': true});
    await pumpEventQueue();
    expect(situacaoPnib(hoje: '2028-03-01').obrigatorios.length, 3);
  });

  test('gravar número com dispositivo eletrônico e usar o eletrônico 076', () async {
    final a = await animal('1', 'F');
    final b = await animal('2', 'M', rfid: '076000111222333');
    await gravarNumeroOficial(a, '076 999888 000001', dispositivo: 'Brinco bandeira eletrônico', data: '2026-11-30');
    await pumpEventQueue();
    final ra = Db.registro('animais', a)!;
    expect(ra['sisbov'], '076999888000001');
    expect(ra['rfid'], '076999888000001');
    expect(ra['pnib_data'], '2026-11-30');
    expect(ra['pnib_dispositivo'], 'Brinco bandeira eletrônico');

    final s = situacaoPnib(hoje: '2026-12-01');
    expect([for (final x in s.eletronico076) x['brinco']], ['2']);
    expect(await usarEletronicoComoOficial(s.eletronico076, data: '2026-12-01'), 1);
    await pumpEventQueue();
    expect(Db.registro('animais', b)!['sisbov'], '076000111222333');
    expect(situacaoPnib(hoje: '2026-12-01').semNumero, isEmpty);
  });

  test('plano de ação, avisos da fila e planilha com os dados obrigatórios', () async {
    final f = await animal('5', 'F', nascimento: '2026-07-10');
    await Db.inserir('sanidade', {'animal_id': f, 'data': '2026-11-10', 'tipo': 'Vacinação', 'produto': 'RB51'});
    await pumpEventQueue();

    final plano = planoAcaoPnib(hoje: '2026-12-01');
    expect(plano.map((i) => i.chave), containsAll(['cadastro', 'estado', 'protocolos', 'car', 'brincos', 'bezerras', 'rebanho', 'pleno']));
    expect(plano.firstWhere((i) => i.chave == 'bezerras').feito, isFalse);
    await marcarItemPlano('cadastro', true);
    await pumpEventQueue();
    expect(planoAcaoPnib(hoje: '2026-12-01').firstWhere((i) => i.chave == 'cadastro').feito, isTrue);

    expect(avisosPnib('2027-12-01').single.$2, contains('etapa 3'));
    expect(avisosPnib('2028-02-01').single.$2, contains('obrigados'));

    await gravarNumeroOficial(f, '076123456789012', dispositivo: 'Botton eletrônico', data: '2026-12-01');
    await pumpEventQueue();
    final linhas = csvIdentificacao().trim().split('\n');
    expect(linhas.first, startsWith('numero_oficial;brinco;brinco_eletronico;numero_manejo;dispositivo;data_identificacao'));
    expect(linhas[1], startsWith('076123456789012;5;076123456789012;789012;Botton eletrônico;2026-12-01;'));
    expect(linhas[1], contains(';Bovino;F;07/2026;'));
  });

  test('chip antigo continua: o animal é achado pelos dois números e o PNIB não repete o chip de outro', () async {
    final a = await animal('7', 'F', rfid: '982000123456789');
    final b = await animal('8', 'M', rfid: '076555444333222');
    await gravarNumeroOficial(a, '076111222333444', dispositivo: 'Bandeira + botton (um eletrônico)', data: '2026-12-01');
    await pumpEventQueue();
    expect(Db.registro('animais', a)!['rfid'], '982000123456789');
    expect((await Db.buscarPorCodigo('076111222333444'))!['id'], a);
    expect((await Db.buscarPorCodigo('982000123456789'))!['id'], a);
    await expectLater(gravarNumeroOficial(a, '076555444333222'), throwsA(isA<RegistroDuplicado>()));
    expect(b, isNotNull);
  });
}
