import 'package:eito_gestao_rural/dados/planos.dart';
import 'package:eito_gestao_rural/dados/plataforma.dart';
import 'package:flutter_test/flutter_test.dart';

/// Painel do criador na auditoria interna nº 2 (PR 8).
void main() {
  test('pagante só com pagamento ou plano dado (6.2)', () {
    expect(contaPagante({'plano': 'Plus'}), isFalse);
    expect(planoSemPagamento({'plano': 'Plus'}), isTrue);
    expect(contaPagante({'plano': 'Plus', 'plano_ate': '2027-01-01'}), isTrue);
    expect(contaPagante({'plano': 'Média', 'plano_concedido_em': '2026-12-01'}), isTrue);
    expect(contaPagante({'plano': 'Teste', 'plano_ate': '2027-01-01'}), isFalse);
  });

  test('fim do teste: a data mais tarde entre teste_ate e cadastro + 30 dias (6.4)', () {
    final c = {'teste_ate': '2026-11-25', 'criado_em': '2026-11-01'};
    expect(fimDoTeste(c), DateTime(2026, 12, 1));
    expect(testeVencido(c, DateTime(2026, 11, 28)), isFalse);
    expect(testeVencido(c, DateTime(2026, 12, 2)), isTrue);
  });
}
