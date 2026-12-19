import 'package:eito_gestao_rural/widgets/teclado_grande.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('tecla SN começa o número provisório', (t) async {
    final v = ValueNotifier('');
    await t.pumpWidget(MaterialApp(home: Scaffold(body: TecladoGrande(valor: v, decimal: false, sn: true))));
    await t.tap(find.byKey(const Key('tecla-sn')));
    expect(v.value, 'SN-');
    await t.tap(find.text('3'));
    expect(v.value, 'SN-3');
    // SN só no começo.
    await t.tap(find.byKey(const Key('tecla-sn')));
    expect(v.value, 'SN-3');
    await t.tap(find.byIcon(Icons.backspace_outlined));
    await t.tap(find.byIcon(Icons.backspace_outlined));
    expect(v.value, '');
    // Sem a opção, não aparece.
    await t.pumpWidget(MaterialApp(home: Scaffold(body: TecladoGrande(valor: ValueNotifier(''), decimal: false))));
    expect(find.byKey(const Key('tecla-sn')), findsNothing);
  });
}
