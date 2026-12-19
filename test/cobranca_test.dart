import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:eito_gestao_rural/dados/cobranca.dart';
import 'package:eito_gestao_rural/dados/planos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final hoje = DateTime(2026, 12, 19, 10);
  Map<String, dynamic> conta(String plano, DateTime? ate) =>
      {'plano': plano, if (ate != null) 'plano_ate': Timestamp.fromDate(ate)};

  group('aviso de vencimento', () {
    test('só com a cobrança ligada', () {
      expect(avisoVencimento(conta('Média', DateTime(2026, 12, 20)), hoje, cobrancaLigada: false), isNull);
      expect(avisoVencimento(conta('Média', DateTime(2026, 12, 20)), hoje, cobrancaLigada: true), contains('vence amanhã'));
    });
    test('a partir de 7 dias antes', () {
      expect(avisoVencimento(conta('Plus', DateTime(2026, 12, 27)), hoje, cobrancaLigada: true), isNull);
      expect(avisoVencimento(conta('Plus', DateTime(2026, 12, 26)), hoje, cobrancaLigada: true), contains('vence em 7 dias'));
      expect(avisoVencimento(conta('Plus', DateTime(2026, 12, 19, 23)), hoje, cobrancaLigada: true), contains('vence hoje'));
      expect(avisoVencimento(conta('Plus', DateTime(2026, 12, 16)), hoje, cobrancaLigada: true), contains('venceu há 3 dia'));
    });
    test('plano pago escolhido sem pagamento', () {
      expect(avisoVencimento(conta('Simples', null), hoje, cobrancaLigada: true), contains('ainda não foi pago'));
      expect(avisoVencimento({'plano': 'Simples', 'plano_concedido_em': 'x'}, hoje, cobrancaLigada: true), isNull);
    });
    test('teste e cortesia não pagam', () {
      expect(avisoVencimento(conta('Teste', null), hoje, cobrancaLigada: true), isNull);
      expect(avisoVencimento(conta('Cortesia', null), hoje, cobrancaLigada: true), isNull);
    });
    test('dias para vencer', () {
      expect(diasParaVencer(conta('Média', DateTime(2026, 12, 29)), hoje), 10);
      expect(diasParaVencer(conta('Média', null), hoje), isNull);
    });
  });

  group('preços da função de Pix batem com os do app', () {
    final js = File('functions/logica.js').readAsStringSync();
    test('tabela', () {
      String n(String v) => double.parse(v.replaceAll(',', '.')).toString();
      for (final p in PlanoEito.todos) {
        expect(js, contains("'${p.nome}': { mensal: ${n(p.mes)}, anual: ${n(p.ano)} }"), reason: p.nome);
      }
    });
  });

  test('regras: troca livre de plano só com a cobrança desligada; cobranças só leitura', () {
    final regras = File('firestore.rules').readAsStringSync();
    expect(regras, contains('&& !cobrancaLigada()'));
    expect(RegExp(r'match /cobrancas/\{id\} \{\s*allow read: [^\n]*\n\s*\}').hasMatch(regras), isTrue);
  });
}
