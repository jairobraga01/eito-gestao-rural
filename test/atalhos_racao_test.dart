import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/formular_racao.dart' show TipoRacao;
import 'package:eito_gestao_rural/dados/proteinado.dart';
import 'package:eito_gestao_rural/dados/racoes_mercado.dart';
import 'package:eito_gestao_rural/dados/tipo_da_formula.dart';
import 'package:eito_gestao_rural/telas/batidas.dart' show GerarBatidaPage;
import 'package:eito_gestao_rural/telas/formular_racao.dart';
import 'package:eito_gestao_rural/telas/partes_racao.dart';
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
        final automatico = find.text('Automático: proteinado das águas');
        await t.scrollUntilVisible(automatico, 400,
            scrollable: find.descendant(of: find.byType(FormulaPage), matching: find.byType(Scrollable)).first);
        expect(automatico, findsOneWidget);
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

  testWidgets('ração calculada e fórmula salva usam o mesmo modelo de tela', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        t.view.physicalSize = const Size(800, 9000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await carregarPlanilhaProteinado();
        await esperar(t);
        Reg nutroeste() => formulas().firstWhere((f) => f['nome'] == 'Nutroeste 2');
        final salva = nutroeste();
        for (final tela in [
          FormularRacaoPage(tipo: TipoRacao.corte, mercado: racoesMercado[TipoRacao.corte]!.first),
          FormulaPage(formula: salva),
        ]) {
          Navigator.push(t.element(find.byType(Scaffold).first), MaterialPageRoute(builder: (_) => tela));
          await esperar(t);
          for (final s in ['O gado', 'A ração', 'Ingredientes', 'A batida', 'Quanto dar e quanto custa', 'Onde ela aparece', 'Fazer ou comprar pronta?', 'A receita e a conta', 'Registrar batida', 'Cuidados', 'Preço por quilo', 'SALVAR EM FÓRMULAS']) {
            expect(find.text(s), findsOneWidget, reason: '$s em ${tela.runtimeType}');
          }
          for (final c in ['Peso médio', 'Cabeças', 'Dias de trato', 'Nome da ração', 'Quanto dar por dia', 'Sacos vazios', r'Mão de obra da batida (R$)', r'Preço do saco (R$)']) {
            expect(find.widgetWithText(TextField, c), findsOneWidget, reason: '$c em ${tela.runtimeType}');
          }
          expect(find.text('Proteína'), findsOneWidget);
          for (final i in ['Milho', 'Farelo de soja', 'Sorgo']) {
            expect(find.widgetWithText(LinhaIngrediente, i), findsOneWidget, reason: '$i em ${tela.runtimeType}');
          }
          await t.enterText(find.widgetWithText(TextField, r'Mão de obra da batida (R$)'), '50');
          await esperar(t);
          expect(find.text('Batida de 500 kg'), findsOneWidget);
          expect(find.textContaining('batida(s) de 500 kg'), findsOneWidget);
          await t.tap(find.text('Batida de 1.000 kg'));
          await esperar(t);
          expect(find.textContaining('batida(s) de 1.000 kg'), findsOneWidget);
          expect(find.widgetWithText(TextField, '100'), findsWidgets); // a mão de obra acompanha
          if (tela is FormularRacaoPage) {
            t.state<NavigatorState>(find.byType(Navigator)).pop();
            await esperar(t);
          }
        }
        // Mexeu num ingrediente: o app avisa e guarda ajustado.
        final milho = find.descendant(of: find.widgetWithText(LinhaIngrediente, 'Milho'), matching: find.byType(TextField));
        await t.enterText(milho, '10');
        await esperar(t);
        expect(find.textContaining('O app ajusta para 1.000 kg'), findsOneWidget);
        await t.tap(find.descendant(of: find.byType(FormulaPage), matching: find.text('SALVAR EM FÓRMULAS')));
        await esperar(t);
        expect(CalculoFormula(Db.registro('formulas', salva['id'])!).kgBatida, closeTo(1000, 0.001));
        expect(nutroeste()['meses'], salva['meses']);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));

  testWidgets('na fórmula salva, desmarcar tira da receita e marcar põe', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        t.view.physicalSize = const Size(800, 9000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await carregarPlanilhaProteinado();
        await esperar(t);
        final f = formulas().firstWhere((f) => f['nome'] == 'Nutroeste' && tipoFormula(f) == 'Baixo consumo');
        Navigator.push(t.element(find.byType(Scaffold).first), MaterialPageRoute(builder: (_) => FormulaPage(formula: f)));
        await esperar(t);
        Finder linha(String n) => find.widgetWithText(LinhaIngrediente, n);
        Finder dentro(String n, Type w) => find.descendant(of: linha(n), matching: find.byType(w));
        await t.tap(dentro('Ureia', Checkbox));
        await esperar(t);
        // Sorgo não está no cadastro: pede o preço e entra nos insumos.
        await t.tap(dentro('Sorgo', Checkbox));
        await esperar(t);
        await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)).first, '70');
        await t.tap(find.text('OK'));
        await esperar(t);
        await t.enterText(dentro('Sorgo', TextField), '25');
        await esperar(t);
        await t.tap(find.text('SALVAR EM FÓRMULAS'));
        await esperar(t);
        final salva = CalculoFormula(Db.registro('formulas', f['id'])!);
        expect({for (final l in salva.linhas) l.nome: l.kg},
            {'Núcleo': 75, 'Sal branco': 200, 'Farelo de soja': 50, 'Milho': 150, 'Sorgo': 25});
        expect(salva.semPreco, isEmpty);
        expect(insumos().where((i) => i['nome'] == 'Sorgo').length, 1);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));

  testWidgets('dá para pôr o preço do insumo dentro da fórmula', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        t.view.physicalSize = const Size(800, 9000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await carregarPlanilhaProteinado();
        await esperar(t);
        final f = formulas().firstWhere((f) => f['nome'] == 'Agrocria' && tipoFormula(f) == 'Baixo consumo');
        Navigator.push(t.element(find.byType(Scaffold).first), MaterialPageRoute(builder: (_) => FormulaPage(formula: f)));
        await esperar(t);
        final calcario = find.descendant(of: find.widgetWithText(LinhaIngrediente, 'Calcário calcítico'), matching: find.byType(TextButton));
        expect(find.descendant(of: calcario, matching: find.text('Pôr preço')), findsOneWidget);
        await t.tap(calcario);
        await esperar(t);
        final dialogo = find.byType(AlertDialog);
        await t.enterText(find.descendant(of: dialogo, matching: find.byType(TextField)).first, '20');
        await t.tap(find.text('OK'));
        await esperar(t);
        expect(find.descendant(of: calcario, matching: find.text('Pôr preço')), findsNothing);
        expect(CalculoFormula(f).semPreco.length, 1);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));

  testWidgets('registrar batida na ração calculada salva e abre a batida', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        t.view.physicalSize = const Size(800, 9000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await carregarPlanilhaProteinado();
        await esperar(t);
        final antes = formulas().length;
        Navigator.push(
            t.element(find.byType(Scaffold).first),
            MaterialPageRoute(
                builder: (_) => FormularRacaoPage(tipo: TipoRacao.corte, mercado: racoesMercado[TipoRacao.corte]!.first)));
        await esperar(t);
        await t.tap(find.text('Registrar batida'));
        await esperar(t);
        await esperar(t);
        expect(find.byType(GerarBatidaPage), findsOneWidget);
        expect(formulas().length, antes + 1);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));

  testWidgets('em Fórmulas só ficam os ícones, e nenhuma fórmula se perde', (t) => semContarCorte(() async {
        await abrirPainel(t, 'zootecnista');
        t.view.physicalSize = const Size(800, 9000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await carregarPlanilhaProteinado();
        for (final (nome, tipo, racao) in [
          ('Vazia', 'Alto consumo', null),
          ('Mineral', 'Sal mineral', null),
          ('Escondida', 'Ração leite', semTipoDeRacao),
          ('Antiga', 'Creep', 'Tipo que não existe mais'),
          ('Leite no corte', 'Ração leite', racoesMercado[TipoRacao.corte]!.first.nome),
        ]) {
          await Db.inserir('formulas', {'propriedade_id': Db.pid, 'nome': nome, 'tipo': tipo, 'racao': racao});
        }
        await esperar(t);
        final achadas = {
          for (final a in TipoRacao.values) ...[
            for (final m in racoesMercado[a]!) for (final f in formulasDaRacao(m)) f['id'],
            for (final (f, _) in formulasSemTipo(a)) f['id'],
          ],
        };
        expect(achadas, {for (final f in formulas()) f['id']});
        Navigator.push(t.element(find.byType(Scaffold).first), MaterialPageRoute(builder: (_) => const ProteinadoPage()));
        await esperar(t);
        final tela = find.byType(ProteinadoPage);
        for (final some in ['Alto consumo', 'Agrocria', 'Nutroeste']) {
          expect(find.descendant(of: tela, matching: find.text(some)), findsNothing);
        }
        expect(find.descendant(of: tela, matching: find.textContaining('suas')), findsWidgets);
        await t.tap(find.descendant(of: tela, matching: find.text('Leite')));
        await esperar(t);
        expect(find.text('Concentrado leite (ração leite)'), findsOneWidget);
        expect(find.text('Escondida (ração leite)'), findsOneWidget);
        await t.tap(find.descendant(of: find.byType(TiposRacaoPage), matching: find.text('Nova fórmula')));
        await esperar(t);
        expect(t.widget<FormulaPage>(find.byType(FormulaPage)).tipoInicial, 'Ração leite');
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
        expect(find.byType(FormulaPage), findsOneWidget);
        expect(formulas().length, antes + 1);
        expect(formulas().where((f) => f['nome'] == 'Creep 18% · 120 kg').single['tipo'], 'Ração creep');
        expect(racaoDaFormula(formulas().firstWhere((f) => f['nome'] == 'Creep 18% · 120 kg')), 'Creep 18%');
        expect(Db.registros('insumos').where((i) => i['nome'] == 'Milho').length, 1);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 20));
      }));
}
