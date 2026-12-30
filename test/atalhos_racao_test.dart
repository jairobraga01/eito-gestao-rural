import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/formular_racao.dart' show TipoRacao;
import 'package:eito_gestao_rural/dados/proteinado.dart';
import 'package:eito_gestao_rural/dados/racoes_mercado.dart';
import 'package:eito_gestao_rural/dados/tipo_da_formula.dart';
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

  testWidgets('cada fórmula da fazenda aparece dentro do tipo dela', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        await carregarPlanilhaProteinado();
        await esperar(t);
        final tipos = {for (final f in formulas()) '${tipoFormula(f)}: ${f['nome']}': racaoDaFormula(f)};
        expect(tipos, {
          'Alto consumo: Agrocria': 'Proteico-energético das águas',
          'Alto consumo: Nutroeste': 'Proteico-energético da seca',
          'Alto consumo: Nutroeste 2': 'Recria intensiva a pasto (RIP)',
          'Médio consumo: Médio consumo': 'Proteico-energético da seca',
          'Baixo consumo: Agrocria': 'Proteinado da seca',
          'Baixo consumo: Nutroeste': 'Proteinado das águas',
          'Ração creep: Nutroeste': 'Creep 18%',
          'Ração leite: Concentrado leite': 'Lactação 24%',
        });
        // Só a creep da lista pronta sai do usual: pouca proteína e muita ração.
        final fora = {
          for (final l in racoesMercado.values)
            for (final m in l)
              for (final f in formulasDaRacao(m))
                if (foraDoTipo(f, m).isNotEmpty) '${m.nome}: ${f['nome']}': foraDoTipo(f, m).length,
        };
        expect(fora, {'Creep 18%: Nutroeste': 2});
        abrirFormular(t.element(find.byType(Scaffold).first), TipoRacao.corte);
        await esperar(t);
        final nutroeste = find.text('Nutroeste (baixo consumo)');
        await t.scrollUntilVisible(nutroeste, 200,
            scrollable: find.descendant(of: find.byType(TiposRacaoPage), matching: find.byType(Scrollable)).first);
        await t.ensureVisible(nutroeste);
        await esperar(t);
        await t.tap(nutroeste);
        await esperar(t);
        expect(find.byType(FormulaPage), findsOneWidget);
        expect(find.text('Automático: proteinado das águas'), findsOneWidget);
        // A escolha do usuário vale mais que a dedução.
        final f = formulas().firstWhere((f) => f['nome'] == 'Nutroeste' && tipoFormula(f) == 'Baixo consumo');
        await Db.atualizar('formulas', f['id'] as int, {'racao': semTipoDeRacao});
        expect(racaoDaFormula(formulas().firstWhere((f) => f['nome'] == 'Nutroeste' && tipoFormula(f) == 'Baixo consumo')), isNull);
        await Db.atualizar('formulas', f['id'] as int, {'racao': 'Proteinado da seca'});
        expect(racaoDaFormula(formulas().firstWhere((f) => f['nome'] == 'Nutroeste' && tipoFormula(f) == 'Baixo consumo')), 'Proteinado da seca');
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));

  testWidgets('fórmula sem tipo aparece no fim, com o motivo, e nomes curtos são entendidos', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        Future<int> insumo(String nome) => Db.inserir('insumos', {'propriedade_id': Db.pid, 'nome': nome, 'preco_saco': 50, 'kg_saco': 25});
        final sal = await insumo('Sal'), soja = await insumo('Soja'), milho = await insumo('Milho moído'), torta = await insumo('Torta de dendê');
        Future<void> formula(String nome, Map<int, num> kg) => Db.inserir('formulas', {
              'propriedade_id': Db.pid, 'nome': nome, 'tipo': 'Alto consumo', 'consumo_g': 1000, 'cabecas': 1, 'meses': 4,
              'itens': [for (final e in kg.entries) {'insumo_id': e.key, 'kg': e.value}],
            });
        await formula('Curta', {sal: 80, soja: 220, milho: 100});
        await formula('Dendê', {torta: 200, milho: 200});
        await formula('Fraca', {milho: 400});
        await esperar(t);
        expect(racaoDaFormula(formulas().firstWhere((f) => f['nome'] == 'Curta')), 'Proteico-energético da seca');
        expect({for (final (f, m) in formulasSemTipo(TipoRacao.recria)) f['nome']: m}, {
          'Dendê': 'o app não conhece Torta de dendê',
          'Fraca': 'proteína e consumo diferentes dos tipos',
        });
        expect(formulasSemTipo(TipoRacao.leite), isEmpty);
        abrirFormular(t.element(find.byType(Scaffold).first), TipoRacao.corte);
        await esperar(t);
        await t.scrollUntilVisible(find.text('Dendê (alto consumo)'), 300,
            scrollable: find.descendant(of: find.byType(TiposRacaoPage), matching: find.byType(Scrollable)).first);
        expect(find.text('Sem tipo: o app não conhece Torta de dendê'), findsOneWidget);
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
        expect(racaoDaFormula(formulas().firstWhere((f) => f['nome'] == 'Creep 18% · 120 kg')), 'Creep 18%');
        expect(Db.registros('insumos').where((i) => i['nome'] == 'Milho').length, 1);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));
}
