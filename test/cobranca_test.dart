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

  group('rebaixar quem não paga', () {
    final ligou = DateTime(2026, 11, 1);
    String? vale(Map<String, dynamic> c, DateTime agora, {DateTime? desde}) =>
        planoEfetivo(c, agora, cobrancaDesde: desde ?? ligou);
    final plus = conta('Plus', DateTime(2026, 12, 10, 9));

    test('só 7 dias depois de vencer', () {
      expect(vale(plus, DateTime(2026, 12, 16, 23, 59)), 'Plus');
      expect(vale(plus, DateTime(2026, 12, 17)), 'Simples');
      expect(plus['plano'], 'Plus'); // o plano contratado fica guardado
    });
    test('pagou, volta na hora', () {
      expect(vale({...plus, 'plano_ate': Timestamp.fromDate(DateTime(2027, 1, 17))}, DateTime(2026, 12, 17)), 'Plus');
    });
    test('cobrança desligada não rebaixa', () {
      expect(planoEfetivo(plus, DateTime(2027, 6, 1)), 'Plus');
    });
    test('já vencido quando a chave liga: 7 dias a partir desse dia', () {
      final desde = DateTime(2026, 12, 19, 15);
      expect(vale(plus, DateTime(2026, 12, 25, 23), desde: desde), 'Plus');
      expect(vale(plus, DateTime(2026, 12, 26), desde: desde), 'Simples');
      expect(vale(conta('Média', null), DateTime(2026, 12, 25), desde: desde), 'Média');
      expect(vale(conta('Média', null), DateTime(2026, 12, 26), desde: desde), 'Simples');
    });
    test('teste, cortesia e plano dado sem fim não mudam', () {
      final longe = DateTime(2028);
      expect(vale(conta('Teste', null), longe), 'Teste');
      expect(vale(conta('Cortesia', null), longe), 'Cortesia');
      expect(vale({'plano': 'Plus', 'plano_concedido_em': 'x'}, longe), 'Plus');
      expect(dataRebaixamento(conta('Simples', DateTime(2026, 12, 1)), ligou), isNull);
    });
    test('o aviso diz a data e, depois, o que aconteceu', () {
      String? aviso(DateTime d) => avisoVencimento(plus, d, cobrancaLigada: true, cobrancaDesde: ligou);
      expect(aviso(DateTime(2026, 12, 12)), allOf(contains('venceu há 2 dia'), contains('Fazenda Simples em 17/12')));
      expect(aviso(DateTime(2026, 12, 17)), allOf(contains('passou para o Fazenda Simples'), contains('dados continuam')));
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
