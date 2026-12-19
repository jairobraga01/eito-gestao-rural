import 'package:eito_gestao_rural/dados/preferencias_atalhos.dart';
import 'package:eito_gestao_rural/tema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('modo sol forte: fundo branco e texto preto', () {
    final normal = temaEito();
    final sol = temaEito(solForte: true);
    expect(normal.scaffoldBackgroundColor, Cores.palha);
    expect(sol.scaffoldBackgroundColor, Colors.white);
    expect(sol.textTheme.bodyMedium?.color, Colors.black);
    expect(sol.colorScheme.primary, Cores.olivaEscuro);
  });

  test('letra grande e sol forte ficam guardados no aparelho', () async {
    SharedPreferences.setMockInitialValues({});
    PreferenciasTela.mudarLetraGrande(true);
    PreferenciasTela.mudarSolForte(true);
    await Future<void>.delayed(Duration.zero);
    PreferenciasTela.letraGrande.value = false;
    PreferenciasTela.solForte.value = false;
    await PreferenciasTela.ler();
    expect(PreferenciasTela.letraGrande.value, isTrue);
    expect(PreferenciasTela.solForte.value, isTrue);
  });
}
