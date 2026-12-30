import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/formular_racao.dart' show TipoRacao;
import 'package:eito_gestao_rural/dados/proteinado.dart';
import 'package:eito_gestao_rural/dados/racoes_mercado.dart';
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
          expect(t.widget<TiposRacaoPage>(find.byType(TiposRacaoPage)).tipo, tipo);
          expect(find.text('O app calcula pela meta'), tipo == TipoRacao.creep ? findsNothing : findsOneWidget);
          t.state<NavigatorState>(find.byType(Navigator)).pop();
          await esperar(t);
        }
      }));

  testWidgets('quem não vê a nutrição não tem os atalhos', (t) => semContarCorte(() async {
        await abrirPainel(t, 'peao');
        expect(find.byType(BotoesRacao, skipOffstage: false), findsNothing);
      }));

  testWidgets('compara com a ração pronta e valida o que foi digitado', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        await carregarPlanilhaProteinado();
        await esperar(t);
        Navigator.push(
            t.element(find.byType(Scaffold).first),
            MaterialPageRoute(
                builder: (_) => FormularRacaoPage(tipo: TipoRacao.leite, mercado: racoesMercado[TipoRacao.leite]!.first)));
        await esperar(t);
        final rolagem = find.descendant(of: find.byType(FormularRacaoPage), matching: find.byType(Scrollable)).first;
        final preco = find.widgetWithText(TextField, r'Preço do saco (R$)');
        await t.scrollUntilVisible(preco, 300, scrollable: rolagem);
        await t.enterText(preco, '900');
        await esperar(t);
        expect(find.textContaining('Fazer sai', skipOffstage: false), findsOneWidget);
        await t.enterText(preco, '3');
        await esperar(t);
        expect(find.textContaining('Comprar pronta sai', skipOffstage: false), findsOneWidget);
        final litros = find.widgetWithText(TextField, 'Leite por vaca');
        await t.scrollUntilVisible(litros, -300, scrollable: rolagem);
        await t.enterText(litros, '99');
        await esperar(t);
        expect(find.textContaining('leite de 1 a 45 litros'), findsWidgets);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));

  testWidgets('confinamento abre a conta da meta já com silagem', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        await carregarPlanilhaProteinado();
        await esperar(t);
        abrirFormular(t.element(find.byType(Scaffold).first), TipoRacao.corte);
        await esperar(t);
        final cartao = find.text('Confinamento (dieta total)');
        await t.scrollUntilVisible(cartao, 300,
            scrollable: find.descendant(of: find.byType(TiposRacaoPage), matching: find.byType(Scrollable)).first);
        await t.ensureVisible(cartao);
        await esperar(t);
        await t.tap(cartao);
        await esperar(t);
        expect(find.text('Silagem de milho', skipOffstage: false), findsWidgets);
        expect(find.textContaining('Dar ', skipOffstage: false), findsWidgets);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));

  testWidgets('salvar leva a ração para Fórmulas', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        await carregarPlanilhaProteinado();
        await esperar(t);
        final antes = formulas().length;
        abrirFormular(t.element(find.byType(Scaffold).first), TipoRacao.creep);
        await esperar(t);
        await t.tap(find.text('Creep 18%'));
        await esperar(t);
        expect(find.text('Ureia', skipOffstage: false), findsNothing);
        await t.tap(find.text('SALVAR EM FÓRMULAS'));
        await esperar(t);
        await t.tap(find.widgetWithText(FilledButton, 'Salvar'));
        await esperar(t);
        expect(find.byType(FormulaPage), findsOneWidget);
        expect(formulas().length, antes + 1);
        expect(formulas().where((f) => f['nome'] == 'Creep 18% · 120 kg').single['tipo'], 'Ração creep');
        expect(Db.registros('insumos').where((i) => i['nome'] == 'Milho').length, 1);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));
}
