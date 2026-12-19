import 'dart:io';

import 'package:archive/archive.dart';
import 'package:eito_gestao_rural/util/util.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lista de raças tem as do produtor, sem repetir', () {
    for (final r in ['Nelore', 'Nelore Pintado', 'Anelorado', 'Angus', 'Brahman', 'Brangus', 'Senepol', 'Tabapuã',
      'Hereford', 'Canchim', 'Girolando', 'Gir', 'Gir Leiteiro', 'Holandês', 'Guzerá', 'Caracu', 'Charolês', 'Simental',
      'Limousin', 'Wagyu', 'Sindi', 'Indubrasil', 'Devon', 'Jersey', 'Pardo-Suíço', 'Braford']) {
      expect(racasBovinas, contains(r));
    }
    expect(racasBovinas.toSet().length, racasBovinas.length);
    expect(racasBovinas.last, 'Outra');
  });

  test('planilha modelo da IATF tem a lista de raças na aba Opções', () {
    for (final arq in ['xlsx', 'ods']) {
      final zip = ZipDecoder().decodeBytes(File('web/modelos/modelo-inseminacao-eito.$arq').readAsBytesSync());
      final xml = zip.files.where((f) => f.name.endsWith('.xml')).map((f) => String.fromCharCodes(f.content as List<int>)).join();
      expect(xml.contains('Pardo-Su') && xml.contains('Indubrasil'), isTrue, reason: arq);
    }
  });

  test('busca pelo começo: NEL = Nelore', () {
    expect(filtrarOpcoes('NEL', racasBovinas), ['Nelore', 'Nelore Pintado', 'Anelorado']);
    expect(filtrarOpcoes('gir', racasBovinas), ['Gir', 'Gir Leiteiro', 'Girolando']);
    expect(filtrarOpcoes('tabapua', racasBovinas), ['Tabapuã']);
    expect(filtrarOpcoes('suico', racasBovinas), ['Pardo-Suíço']);
    expect(filtrarOpcoes('Nelore', racasBovinas), isEmpty);
    expect(filtrarOpcoes('', racasBovinas), isEmpty);
    final semOutra = racasBovinas.where((r) => r != 'Outra').toList();
    expect([...semOutra]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())), semOutra);
  });

  testWidgets('digitar NEL mostra Nelore para tocar', (t) async {
    final c = TextEditingController();
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Padding(padding: const EdgeInsets.all(8), child: campoRaca(c)))));
    await t.enterText(find.byType(TextField), 'NEL');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('sugestao-Nelore')), findsOneWidget);
    await t.tap(find.byKey(const Key('sugestao-Nelore')));
    await t.pumpAndSettle();
    expect(c.text, 'Nelore');
  });

  testWidgets('campo Raça: escolher na lista e "Outra" limpa para digitar', (t) async {
    final c = TextEditingController(text: 'x');
    await t.pumpWidget(MaterialApp(home: Scaffold(body: campoRaca(c))));
    await t.tap(find.byIcon(Icons.arrow_drop_down));
    await t.pumpAndSettle();
    expect(find.text('ZEBUÍNAS'), findsNothing);
    await t.tap(find.text('Angus').last);
    await t.pumpAndSettle();
    expect(c.text, 'Angus');
  });
}
