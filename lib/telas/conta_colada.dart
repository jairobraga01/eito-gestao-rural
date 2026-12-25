// Conferência de uma despesa ou receita lida do WhatsApp ou de uma foto:
// a linha da lista, a escolha Geral ou Gado e a tela de corrigir.
import 'package:material_ui/material_ui.dart';

import '../dados/contas_extras.dart' show categoriasDe;
import '../dados/lista_contas.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart' show grupoDespesas, grupoReceitas;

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
    final v = c.paraConta(dataTela);
    final quando = v['pago'] == true
        ? '${c.receita ? 'Recebido' : 'Pago'} em ${br(v['pago_em'])}'
        : '${c.receita ? 'A receber' : 'Em aberto'}, vence ${br(v['vencimento'])}';
    final (texto, cor) = switch (r) {
      null when repetida => ('$quando · parece já lançada', Cores.alerta),
      null => (quando, null),
      _ when feito => ('Lançado em ${c.receita ? grupoReceitas : grupoDespesas}', Cores.sucesso),
      _ => (r, Cores.alerta),
    };
    return CheckboxListTile(
      value: feito || marcada,
      onChanged: travada ? null : (v) => aoMarcar(v!),
      title: Text(c.titulo),
      secondary: travada
          ? null
          : IconButton(
              tooltip: 'Corrigir',
              icon: const Icon(Icons.edit, color: Color(0xFF1565C0)),
              onPressed: aoCorrigir,
            ),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${c.receita ? 'Receita' : 'Despesa'} ${moeda(c.valor)}',
            style: TextStyle(fontWeight: FontWeight.w600, color: c.receita ? Cores.sucesso : null)),
        Text(texto, style: TextStyle(color: cor)),
        PopupMenuButton<String>(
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
        if (!c.receita)
          EscolhaGeralGado(
            gado: c.gado,
            onChanged: travada
                ? null
                : (g) {
                    c.gado = g;
                    aoMudar();
                  },
          ),
        if (!feito && c.lembrada)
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

/// Abre a correção da conta. Null quando a pessoa desiste.
Future<ContaColada?> corrigirContaColada(BuildContext context, ContaColada conta, String dataTela) =>
    showModalBottomSheet<ContaColada>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CorrigirConta(conta, dataTela),
    );

/// Corrige valor, data, fornecedor e descrição de uma despesa antes de lançar.
class _CorrigirConta extends StatefulWidget {
  const _CorrigirConta(this.conta, this.dataTela);
  final ContaColada conta;
  final String dataTela;

  @override
  State<_CorrigirConta> createState() => _CorrigirContaState();
}

class _CorrigirContaState extends State<_CorrigirConta> {
  late final c = widget.conta;
  late final antes = c.paraConta(widget.dataTela);
  late final participante = TextEditingController(text: txt(c.participante));
  late final descricao = TextEditingController(text: c.descricao);
  late final valor = TextEditingController(text: numeroBr(c.valor, casas: 2));
  late bool paga = antes['pago'] == true;
  late String data = txt(antes['pago_em'] ?? antes['vencimento']);
  String? erro;

  @override
  void dispose() {
    participante.dispose();
    descricao.dispose();
    valor.dispose();
    super.dispose();
  }

  void _salvar() {
    final v = lerNumero(valor.text);
    final falta = v == null || v <= 0
        ? 'Informe o valor.'
        : descricao.text.trim().isEmpty
            ? 'Informe a descrição.'
            : paga && data.compareTo(hojeIso()) > 0
                ? 'Essa data ainda não chegou. Corrija a data ou desligue o botão "Já foi".'
                : null;
    if (falta != null) {
      setState(() => erro = falta);
      return;
    }
    Navigator.pop(
      context,
      c.corrigida(
        participante: nulo(participante.text),
        descricao: descricao.text.trim(),
        valor: v!,
        data: data,
        paga: paga,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(c.receita ? 'Corrigir receita' : 'Corrigir despesa', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          campoTexto(valor, 'Valor (R\$)', numero: true),
          const SizedBox(height: 12),
          campoTexto(participante, c.receita ? 'Comprador' : 'Fornecedor'),
          const SizedBox(height: 12),
          campoTexto(descricao, 'Descrição'),
          const SizedBox(height: 12),
          DateField(
            label: !paga ? 'Vencimento' : (c.receita ? 'Data do recebimento' : 'Data do pagamento'),
            value: data,
            obrigatorio: true,
            onChanged: (v) => setState(() => data = v!),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(c.receita ? 'Já foi recebido' : 'Já foi pago'),
            value: paga,
            onChanged: (v) => setState(() => paga = v),
          ),
          if (erro != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(erro!, style: const TextStyle(color: Cores.alerta)),
            ),
          FilledButton.icon(icon: const Icon(Icons.check), label: const Text('Pronto'), onPressed: _salvar),
        ]),
      );
}
