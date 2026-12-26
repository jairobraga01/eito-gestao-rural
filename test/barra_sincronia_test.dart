import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/widgets/barra_sincronia.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late int vaca, pesagem, chuva;
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  Future<void> lancar() async {
    vaca = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '23', 'sexo': 'F', 'status': 'Ativo'});
    pesagem = await Db.inserir('pesagens', {'animal_id': vaca, 'data': '2026-12-26', 'peso': 380.0});
    chuva = await Db.inserir('chuvas', {'propriedade_id': Db.pid, 'data': '2026-12-26', 'mm': 12});
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }

  void rede(String estado) {
    for (final (canal, resposta) in [('connectivity', [estado]), ('connectivity_status', null)]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel('dev.fluttercommunity.plus/$canal'), (_) async => resposta);
    }
  }

  test('o animal que mudou junto com a pesagem não conta duas vezes', () async {
    await lancar();
    Db.marcarEsperando({'animais': {'$vaca'}, 'pesagens': {'$pesagem'}, 'chuvas': {'$chuva'}});
    expect(Db.pendentes.value, 2);
    expect(Db.esperando().map((e) => e.$1), ['pesagens', 'chuvas']);
    Db.marcarEsperando({'animais': {'$vaca'}});
    expect(Db.pendentes.value, 1);
  });

  testWidgets('sem sinal: avisa quantos esperam, mostra quais e some quando saem', (t) async {
    rede('none');
    await t.runAsync(lancar);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: comBarraSincronia(const SizedBox()))));
    await t.pumpAndSettle();
    expect(find.textContaining('Sem sinal. Pode trabalhar'), findsOneWidget);

    Db.marcarEsperando({'pesagens': {'$pesagem'}});
    await t.pumpAndSettle();
    expect(find.text('1 lançamento esperando para sair'), findsOneWidget);
    await t.tap(find.text('1 lançamento esperando para sair'));
    await t.pumpAndSettle();
    expect(find.text('Esperando para sair (1)'), findsOneWidget);
    expect(find.text('Pesagem · Brinco 23 · 380 kg'), findsOneWidget);

    Db.marcarEsperando({});
    await t.pumpAndSettle();
    expect(find.text('Tudo enviado'), findsOneWidget);
    await t.tap(find.text('Entendi'));
    await t.pumpAndSettle();
    expect(find.textContaining('esperando para sair'), findsNothing);
  });

  testWidgets('com rede que não funciona: troca "Enviando" por "esperando" e volta quando algo sai', (t) async {
    rede('wifi');
    await t.runAsync(lancar);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: comBarraSincronia(const SizedBox()))));
    await t.pumpAndSettle();
    Db.marcarEsperando({'pesagens': {'$pesagem'}});
    await t.pump();
    expect(find.textContaining('Enviando 1 lançamento'), findsOneWidget);
    await t.pump(const Duration(seconds: 16));
    expect(find.text('1 lançamento esperando para sair'), findsOneWidget);

    Db.marcarEsperando({'pesagens': {'$pesagem'}, 'chuvas': {'$chuva'}});
    await t.pump();
    expect(find.text('2 lançamentos esperando para sair'), findsOneWidget);

    Db.marcarEsperando({'chuvas': {'$chuva'}});
    await t.pump();
    expect(find.textContaining('Enviando 1 lançamento'), findsOneWidget);
    Db.marcarEsperando({});
    await t.pump();
    expect(find.textContaining('Tudo enviado'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    expect(find.textContaining('Tudo enviado'), findsNothing);
  });
}
