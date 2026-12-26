// Conferência de uma despesa ou receita lida do WhatsApp ou de uma foto:
// a linha da lista, a escolha Geral ou Gado e a tela de corrigir.
import 'package:material_ui/material_ui.dart';

import '../dados/cadastro_participante.dart';
import '../dados/contas_extras.dart' show categoriasDe;
import '../dados/db.dart';
import '../dados/ficha_conta.dart';
import '../dados/funcionarios.dart' show servicosPrestador, vinculosFuncionario;
import '../dados/lista_contas.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart' show grupoDespesas, grupoReceitas;
import 'financeiro.dart' show ContaFormPage;

/// Geral (da fazenda) ou Gado (entra também no custo do rebanho).
class EscolhaGeralGado extends StatelessWidget {
  const EscolhaGeralGado({super.key, required this.gado, required this.onChanged});
  final bool gado;

  /// Null: só mostra a escolha.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, children: [
        for (final (g, nome, cor) in const [(false, 'Geral', Color(0xFF1565C0)), (true, 'Gado', Color(0xFF8D4B1F))])
          ChoiceChip(
            label: Text(nome),
            selected: gado == g,
            selectedColor: cor,
            checkmarkColor: Colors.white,
            labelStyle: TextStyle(color: gado == g ? Colors.white : cor),
            side: BorderSide(color: cor),
            onSelected: onChanged == null ? null : (_) => onChanged!(g),
          ),
      ]);
}

/// O pagamento quitou uma conta em aberto: dar baixa nela ou lançar outra.
class EscolhaBaixa extends StatelessWidget {
  const EscolhaBaixa({super.key, required this.conta, required this.onChanged});
  final ContaColada conta;

  /// Null: só mostra a escolha.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    const roxo = Color(0xFF6A1B9A), cinza = Color(0xFF616161);
    final a = conta.aberta!;
    final nome = [txt(a['participante']), txt(a['descricao'])].where((x) => x.isNotEmpty).join(' · ');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('Conta em aberto: ${nome.isEmpty ? txt(a['categoria']) : nome}, vence ${br(a['vencimento'])}',
            style: const TextStyle(color: roxo, fontWeight: FontWeight.w600)),
      ),
      Wrap(spacing: 8, children: [
        for (final (baixa, nome, cor) in const [(true, 'Dar baixa nela', roxo), (false, 'Lançar como nova', cinza)])
          ChoiceChip(
            label: Text(nome),
            selected: conta.darBaixa == baixa,
            selectedColor: cor,
            checkmarkColor: Colors.white,
            labelStyle: TextStyle(color: conta.darBaixa == baixa ? Colors.white : cor),
            side: BorderSide(color: cor),
            onSelected: onChanged == null
                ? null
                : (_) {
                    conta.darBaixa = baixa;
                    onChanged!();
                  },
          ),
      ]),
    ]);
  }
}

/// Diz se o nome já está no cadastro ou deixa escolher como incluir.
class EscolhaCadastro extends StatelessWidget {
  const EscolhaCadastro({super.key, required this.cadastrado, required this.novo, required this.onChanged, this.compacta = false});

  /// Uma linha só, com as opções num menu (lista do extrato).
  final bool compacta;
  final Cadastrado? cadastrado;
  final NovoCadastro? novo;

  /// Null: só mostra a escolha.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    if (cadastrado case final c?) {
      return Row(children: [
        const Icon(Icons.how_to_reg, size: 16, color: Cores.sucesso),
        const SizedBox(width: 4),
        Flexible(child: Text('${c.tipo} do cadastro', style: const TextStyle(fontSize: 13, color: Cores.sucesso))),
      ]);
    }
    final n = novo;
    if (n == null) return const SizedBox.shrink();
    Widget chip(String nome, bool marcado, Color cor, VoidCallback aoTocar) => ChoiceChip(
          label: Text(nome),
          selected: marcado,
          selectedColor: cor,
          checkmarkColor: Colors.white,
          labelStyle: TextStyle(color: marcado ? Colors.white : cor),
          side: BorderSide(color: cor),
          onSelected: onChanged == null
              ? null
              : (_) {
                  aoTocar();
                  onChanged!();
                },
        );
    const verde = Color(0xFF2E7D32), roxo = Color(0xFF6A1B9A), ciano = Color(0xFF00838F), cinza = Color(0xFF616161), laranja = Color(0xFFBF5B00);
    final cor = switch (n.tipo) { cadFuncionario => roxo, cadPrestador => ciano, _ => verde };
    if (compacta) return _menu(n, n.incluir ? cor : cinza);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text('Não está no cadastro. Incluir como:', style: TextStyle(fontSize: 13, color: Colors.black54)),
      ),
      Wrap(spacing: 8, children: [
        for (final (tipo, corTipo) in n.tipo == cadComprador
            ? const [(cadComprador, verde)]
            : const [(cadFornecedor, verde), (cadFuncionario, roxo), (cadPrestador, ciano)])
          chip(tipo, n.incluir && n.tipo == tipo, corTipo, () => n
            ..incluir = true
            ..tipo = tipo),
        chip('Não incluir', !n.incluir, cinza, () => n.incluir = false),
      ]),
      if (n.incluir && n.tipo == cadFuncionario)
        Wrap(spacing: 8, children: [
          for (final v in vinculosFuncionario) chip(v, n.vinculo == v, laranja, () => n.vinculo = v),
        ]),
      if (n.incluir && n.tipo == cadPrestador)
        PopupMenuButton<String>(
          tooltip: 'Trocar o serviço',
          enabled: onChanged != null,
          initialValue: n.funcao ?? '',
          onSelected: (x) {
            n.funcao = x.isEmpty ? null : x;
            onChanged!();
          },
          itemBuilder: (_) => [
            for (final x in servicosPrestador) PopupMenuItem(value: x, child: Text(x)),
            const PopupMenuItem(value: '', child: Text('Outro serviço')),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.handyman_outlined, size: 16, color: laranja),
              const SizedBox(width: 4),
              Flexible(child: Text(n.funcao ?? 'Qual serviço?', style: const TextStyle(color: laranja))),
              const Icon(Icons.arrow_drop_down, size: 18, color: laranja),
            ]),
          ),
        ),
    ]);
  }

  Widget _menu(NovoCadastro n, Color cor) {
    final opcoes = <(String, void Function())>[
      (n.tipo == cadComprador ? cadComprador : cadFornecedor, () => n
        ..incluir = true
        ..tipo = n.tipo == cadComprador ? cadComprador : cadFornecedor),
      if (n.tipo != cadComprador) ...[
        for (final v in vinculosFuncionario)
          ('Funcionário: $v', () => n
            ..incluir = true
            ..tipo = cadFuncionario
            ..vinculo = v),
        for (final s in [...servicosPrestador, null])
          ('$cadPrestador: ${s ?? 'outro serviço'}', () => n
            ..incluir = true
            ..tipo = cadPrestador
            ..funcao = s),
      ],
      ('Não incluir', () => n.incluir = false),
    ];
    final atual = !n.incluir
        ? 'Não incluir no cadastro'
        : 'Incluir no cadastro: ${[n.tipo, if (n.tipo == cadFuncionario) n.vinculo, if (n.tipo == cadPrestador) ?n.funcao].join(', ').toLowerCase()}';
    return PopupMenuButton<int>(
      tooltip: 'Trocar o cadastro',
      enabled: onChanged != null,
      onSelected: (i) {
        opcoes[i].$2();
        onChanged!();
      },
      itemBuilder: (_) => [for (final (i, o) in opcoes.indexed) PopupMenuItem(value: i, child: Text(o.$1))],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.person_add_alt, size: 16, color: cor),
          const SizedBox(width: 4),
          Flexible(child: Text(atual, style: TextStyle(color: cor))),
          Icon(Icons.arrow_drop_down, size: 18, color: cor),
        ]),
      ),
    );
  }
}

class LinhaContaColada extends StatelessWidget {
  const LinhaContaColada({
    super.key,
    required this.conta,
    required this.dataTela,
    required this.marcada,
    required this.repetida,
    required this.resultado,
    required this.ocupado,
    required this.aoMarcar,
    required this.aoMudar,
    required this.aoCorrigir,
  });

  final ContaColada conta;

  /// Vale quando a conta não traz a data.
  final String dataTela;
  final bool marcada, repetida, ocupado;

  /// "ok: ..." depois de lançada, ou o erro.
  final String? resultado;
  final ValueChanged<bool> aoMarcar;

  /// Categoria ou Geral/Gado trocados na própria conta.
  final VoidCallback aoMudar, aoCorrigir;

  @override
  Widget build(BuildContext context) {
    final c = conta, r = resultado;
    final feito = r != null && r.startsWith('ok');
    final travada = feito || ocupado;
    // Baixa: a conta já existe, então não tem o que escolher aqui.
    final baixa = c.darBaixa;
    final v = c.paraConta(dataTela);
    final quando = v['pago'] == true
        ? '${c.receita ? 'Recebido' : 'Pago'} em ${br(v['pago_em'])}'
        : '${c.receita ? 'A receber' : 'Em aberto'}, vence ${br(v['vencimento'])}';
    final (texto, cor) = switch (r) {
      null when baixa => (quando, null),
      null when repetida => ('$quando · parece já lançada', Cores.alerta),
      null => (quando, null),
      _ when feito && baixa => ('Baixa dada na conta', Cores.sucesso),
      _ when feito => ('Lançado em ${c.receita ? grupoReceitas : grupoDespesas}', Cores.sucesso),
      _ => (r, Cores.alerta),
    };
    return CheckboxListTile(
      value: feito || marcada,
      onChanged: travada ? null : (v) => aoMarcar(v!),
      title: Text(c.titulo),
      secondary: ocupado || (feito ? c.idLancada == null : baixa)
          ? null
          : IconButton(
              tooltip: feito ? 'Alterar' : 'Corrigir',
              icon: const Icon(Icons.edit, color: Color(0xFF1565C0)),
              onPressed: feito ? () => abrirContaLancada(context, c.idLancada!) : aoCorrigir,
            ),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${c.receita ? 'Receita' : 'Despesa'} ${moeda(c.valor)}',
            style: TextStyle(fontWeight: FontWeight.w600, color: c.receita ? Cores.sucesso : null)),
        Text(texto, style: TextStyle(color: cor)),
        if (!feito && c.aberta != null) EscolhaBaixa(conta: c, onChanged: ocupado ? null : aoMudar),
        if (!baixa) PopupMenuButton<String>(
          tooltip: 'Trocar a categoria',
          enabled: !travada,
          initialValue: c.categoriaFinal,
          onSelected: (x) {
            c.categoria = x;
            aoMudar();
          },
          itemBuilder: (_) => [for (final x in categoriasDe(c.receita)) PopupMenuItem(value: x, child: Text(x))],
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.sell_outlined, size: 16, color: Cores.sucesso),
              const SizedBox(width: 4),
              Flexible(child: Text(c.categoriaFinal, style: const TextStyle(color: Cores.sucesso))),
              if (!feito) const Icon(Icons.arrow_drop_down, size: 18, color: Cores.sucesso),
            ]),
          ),
        ),
        if (!c.receita && !baixa)
          EscolhaGeralGado(
            gado: c.gado,
            onChanged: travada
                ? null
                : (g) {
                    c.gado = g;
                    aoMudar();
                  },
          ),
        if (!feito && !baixa)
          EscolhaCadastro(cadastrado: c.cadastrado, novo: c.novoCadastro, onChanged: ocupado ? null : aoMudar, compacta: true),
        if (!feito && !baixa && c.lembrada)
          Row(children: [
            const Icon(Icons.history, size: 16, color: Color(0xFF6A1B9A)),
            const SizedBox(width: 4),
            Flexible(
              child: Text('Como na última vez com ${c.participante}',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF6A1B9A))),
            ),
          ]),
      ]),
      controlAffinity: ListTileControlAffinity.leading,
    );
  }
}

/// Abre a ficha completa para corrigir antes de lançar. Null quando a pessoa desiste.
Future<ContaColada?> corrigirContaColada(BuildContext context, ContaColada conta, String dataTela,
    {String botao = 'Pronto'}) async {
  final f = await Navigator.push<FichaConta>(
      context, MaterialPageRoute(builder: (_) => ContaFormPage(rascunho: conta.paraFicha(dataTela), textoSalvar: botao)));
  return f == null ? null : conta.comFicha(f);
}

/// Abre a ficha da conta que já foi lançada, para alterar ou excluir.
Future<void> abrirContaLancada(BuildContext context, int id) async {
  final c = Db.registro('contas', id);
  if (c == null) return avisar(context, 'Este lançamento foi excluído.');
  await Navigator.push(context, MaterialPageRoute(builder: (_) => ContaFormPage(conta: c)));
}
