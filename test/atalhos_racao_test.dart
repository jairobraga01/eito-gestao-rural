import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/formular_racao.dart' show TipoRacao;
import 'package:eito_gestao_rural/dados/proteinado.dart';
import 'package:eito_gestao_rural/telas/formular_racao.dart';
import 'package:eito_gestao_rural/telas/proteinado.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'topo_painel_test.dart' show abrirPainel, semContarCorte;

Future<void> esperar(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('os quatro atalhos do Painel abrem a ração certa', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        for (final tipo in TipoRacao.values) {
          await t.scrollUntilVisible(find.text(tipo.titulo), 300, scrollable: find.byType(Scrollable).first);
          await t.ensureVisible(find.text(tipo.titulo));
          await esperar(t);
          await t.tap(find.text(tipo.titulo));
          await esperar(t);
          expect(t.widget<FormularRacaoPage>(find.byType(FormularRacaoPage)).tipo, tipo);
          t.state<NavigatorState>(find.byType(Navigator)).pop();
          await esperar(t);
        }
      }));

  testWidgets('quem não vê a nutrição não tem os atalhos', (t) => semContarCorte(() async {
        await abrirPainel(t, 'peao');
        expect(find.byType(BotoesRacao, skipOffstage: false), findsNothing);
      }));

  testWidgets('salvar leva a ração para Fórmulas', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        await carregarPlanilhaProteinado();
        await esperar(t);
        final antes = formulas().length;
        abrirFormular(t.element(find.byType(Scaffold).first), TipoRacao.creep);
        await esperar(t);
        expect(find.text('Ureia', skipOffstage: false), findsNothing);
        await t.tap(find.text('SALVAR EM FÓRMULAS'));
        await esperar(t);
        await t.tap(find.widgetWithText(FilledButton, 'Salvar'));
        await esperar(t);
        expect(find.byType(FormulaPage), findsOneWidget);
        expect(formulas().length, antes + 1);
        expect(formulas().where((f) => f['nome'] == 'Creep 120 kg').single['tipo'], 'Ração creep');
        expect(Db.registros('insumos').where((i) => i['nome'] == 'Milho').length, 1);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));
}
