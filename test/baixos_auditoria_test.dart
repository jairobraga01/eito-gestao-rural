import 'package:eito_gestao_rural/dados/analises_ia.dart';
import 'package:eito_gestao_rural/dados/sanidade_oficial.dart';
import 'package:eito_gestao_rural/dados/voz.dart';
import 'package:flutter_test/flutter_test.dart';

/// Defeitos baixos da auditoria interna nº 2 (PR 9).
void main() {
  test('idade em meses não transborda no fim do mês (3.17)', () {
    expect(completaMeses('2025-06-30', 8), '2026-02-28');
    expect(completaMeses('2025-01-15', 8), '2025-09-15');
  });

  test('data impossível do WhatsApp em inglês fica sem data (4.9)', () {
    final m = lerConversaWhatsApp('12/25/26, 14:20 - Zé: brinco 45 peso 450');
    expect(m.single.data, isNull);
    final ok = lerConversaWhatsApp('25/12/26, 14:20 - Zé: brinco 45 peso 450');
    expect(ok.single.data, '2026-12-25');
  });

  test('simulador sem touro não quebra (8.12)', () {
    final (monta, _) = simularIatfMonta(EntradaSimulador(vacasPorTouro: 0));
    expect(monta.touros, 0);
  });
}
