import 'dart:io';

import 'package:eito_gestao_rural/dados/cadastro_animal.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/plataforma.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// Correções de segurança da auditoria interna nº 2 (1.1, 1.5, 2.1, 3.2).
void main() {
  final regras = File('firestore.rules').readAsStringSync();

  Set<String> listaDaRegra(String funcao) {
    final m = RegExp('function $funcao\\(t\\) \\{\\s*return t in \\[([^\\]]*)\\]').firstMatch(regras)!;
    return {for (final x in RegExp(r"'([a-z_]+)'").allMatches(m.group(1)!)) x.group(1)!};
  }

  group('regras espelham o app', () {
    test('financeiro que o peão não lê', () {
      expect(listaDaRegra('semFinanceiro'), Db.tabelasSemPeao);
      expect(Db.tabelasSemPeao, contains('config_fin'));
    });
    test('o que o contador grava', () => expect(listaDaRegra('contadorGrava'), tabelasContador));
    test('e-mail de boas-vindas é exatamente o do app', () {
      expect(regras, contains('m.subject == ${textoParaRegras(assuntoBoasVindas)}'));
      expect(regras, contains('m.text == ${textoParaRegras(textoEmailBoasVindas)}'));
      expect(regras, contains('m.html == ${textoParaRegras(htmlEmailBoasVindas)}'));
    });
    test('avisos por e-mail só com e-mail confirmado', () {
      expect(regras, contains('request.auth.token.email_verified == true'));
    });
  });

  group('ficha do animal impressa', () {
    final a = <String, Object?>{'id': 1, 'brinco': '7"><script>x()</script>', 'nome': "Mimosa'"};

    test('foto adulterada não entra no HTML', () {
      final h = fichaAnimalHtml(a, '2026-12-06', foto: 'x" onerror="alert(1)');
      expect(h, isNot(contains('onerror')));
      expect(h, isNot(contains('<img')));
    });
    test('foto base64 de verdade entra', () {
      expect(fichaAnimalHtml(a, '2026-12-06', foto: 'iVBORw0KGgo+/='), contains('base64,iVBORw0KGgo+/='));
      expect(fotoBase64Valida(null), isFalse);
      expect(fotoBase64Valida(''), isFalse);
    });
    test('texto do cadastro é escapado, aspas também', () {
      final h = fichaAnimalHtml(a, '2026-12-06');
      expect(h, isNot(contains('<script>')));
      expect(h, contains('&quot;&gt;&lt;script&gt;'));
      expect(h, contains('Mimosa&#39;'));
    });
  });

  group('LCDPR, patrimônio e negócio em config_fin', () {
    late FakeFirebaseFirestore banco;
    setUp(() => banco = FakeFirebaseFirestore());
    tearDown(Db.encerrar);

    Future<void> antigo() => banco.collection('usuarios').doc('dono').collection('config').doc('lcdpr').set({'cpf': '123'});

    test('o dono leva o config antigo para config_fin', () async {
      await antigo();
      Db.bancoTeste = banco;
      await Db.iniciar('dono');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(dadosLcdpr()['cpf'], '123');
      expect(Db.registro('config', 'lcdpr'), isNull);
      final fin = await banco.collection('usuarios').doc('dono').collection('config_fin').doc('lcdpr').get();
      expect(fin.data()?['cpf'], '123');
    });

    test('salvar grava em config_fin', () async {
      Db.bancoTeste = banco;
      await Db.iniciar('dono');
      await salvarDadosLcdpr({'cpf': '999'});
      expect(Db.registro('config_fin', 'lcdpr')?['cpf'], '999');
      expect(Db.registro('config', 'lcdpr'), isNull);
    });

    test('backup antigo com o LCDPR no config vai para config_fin', () async {
      Db.bancoTeste = banco;
      await Db.iniciar('dono');
      await Db.importarJson('{"app":"eito_gestao_rural","versao":2,"tabelas":{"config":[{"id":"lcdpr","cpf":"555"},{"id":"abate","x":1}]}}');
      await pumpEventQueue();
      expect(Db.registro('config_fin', 'lcdpr')?['cpf'], '555');
      expect(Db.registro('config', 'lcdpr'), isNull);
      expect(Db.registro('config', 'abate')?['x'], 1);
    });

    test('o peão não baixa config_fin', () async {
      await banco.collection('usuarios').doc('dono').collection('config_fin').doc('lcdpr').set({'cpf': '123'});
      Db.bancoTeste = banco;
      await Db.iniciar('peao1', dono: 'dono', papel: 'peao');
      expect(Db.registro('config_fin', 'lcdpr'), isNull);
      expect(dadosLcdpr(), isEmpty);
    });
  });
}
