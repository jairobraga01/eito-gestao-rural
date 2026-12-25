import 'package:eito_gestao_rural/telas/lancar_documento.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Lançar por foto oferece escolher e colar, e volta a liberar depois', (t) async {
    await t.pumpWidget(const MaterialApp(home: LancarDocumentoPage()));
    expect(find.text('Escolher foto ou PDF'), findsOneWidget);
    await t.tap(find.text('Colar foto ou print'));
    await t.pumpAndSettle();
    final botao = t.widget<ButtonStyleButton>(
        find.ancestor(of: find.text('Colar foto ou print'), matching: find.bySubtype<ButtonStyleButton>()));
    expect(botao.enabled, isTrue);
  });
}
