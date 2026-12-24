import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../dados/planos.dart';
import '../dados/indicacoes.dart';
import '../tema.dart';

/// Seções de venda da tela inicial: 3 passos, Planilha × Eito, calculadora do plano e faixa de confiança.

const _fundoCartao = Color(0xFFFAFBFA);

BoxDecoration _cartao() => BoxDecoration(color: _fundoCartao, borderRadius: BorderRadius.circular(20));

/// Plano indicado para o tamanho do rebanho (na versão completa).
PlanoEito planoSugerido(int cabecas) {
  if (cabecas <= 100) return PlanoEito.simplesPro;
  if (cabecas <= 300) return PlanoEito.media;
  return PlanoEito.plus;
}

double _reais(String v) => double.parse(v.replaceAll(',', '.'));

String _brl(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

/// "Como funciona em 3 passos".
class TresPassos extends StatelessWidget {
  const TresPassos({super.key});

  static const _passos = [
    (Icons.person_add_alt_1, 'Crie a conta', 'Em 1 minuto, só com e-mail e senha. 30 dias grátis.', Color(0xFF1565C0)),
    (Icons.pets, 'Cadastre o gado', 'Um a um, por planilha ou importando de outro app.', Color(0xFF6A1B9A)),
    (Icons.fence, 'Lance no curral', 'Pesagem, vacina e inseminação, mesmo sem sinal.', Color(0xFFD84315)),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: _cartao(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Como funciona em 3 passos',
            textAlign: TextAlign.center,
            style: TextStyle(color: Cores.olivaEscuro, fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        for (final (i, p) in _passos.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Stack(clipBehavior: Clip.none, children: [
                CircleAvatar(radius: 26, backgroundColor: p.$4, child: Icon(p.$1, color: Colors.white, size: 26)),
                Positioned(
                  right: -4,
                  top: -4,
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: Cores.laranja,
                    child: Text('${i + 1}',
                        style: const TextStyle(color: Cores.azul, fontSize: 13, fontWeight: FontWeight.w900)),
                  ),
                ),
              ]),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.$2, style: const TextStyle(color: Cores.tinta, fontSize: 17, fontWeight: FontWeight.w900)),
                  Text(p.$3, style: const TextStyle(color: Cores.tinta, fontSize: 14.5, height: 1.3)),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// Tabela curta "Planilha × Eito".
class PlanilhaXEito extends StatelessWidget {
  const PlanilhaXEito({super.key});

  static const _linhas = [
    ('Pesagem', 'Anota no papel e passa depois', 'Lança no curral, até sem sinal'),
    ('Ganho de peso', 'Conta na calculadora', 'Sai sozinho por animal e lote'),
    ('Vacina e carência', 'Depende da memória', 'Avisa antes de vencer'),
    ('IATF', 'Uma planilha por lote', 'Protocolo com todas as fases'),
    ('Custo por cabeça', 'Só no fim do ano', 'Todo mês, no painel'),
  ];

  @override
  Widget build(BuildContext context) {
    const cab = TextStyle(fontSize: 15, fontWeight: FontWeight.w900);
    Widget celula(String t, {TextStyle? estilo, IconData? icone, Color? corIcone}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (icone != null) ...[Icon(icone, size: 17, color: corIcone), const SizedBox(width: 4)],
            Expanded(child: Text(t, style: estilo ?? const TextStyle(color: Cores.tinta, fontSize: 13.5, height: 1.25))),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cartao(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Planilha × Eito',
            textAlign: TextAlign.center,
            style: TextStyle(color: Cores.olivaEscuro, fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Table(
            columnWidths: const {0: FlexColumnWidth(2.2), 1: FlexColumnWidth(3), 2: FlexColumnWidth(3)},
            border: const TableBorder.symmetric(inside: BorderSide(color: Color(0xFFE0E6DD))),
            defaultVerticalAlignment: TableCellVerticalAlignment.top,
            children: [
              TableRow(decoration: const BoxDecoration(color: Color(0xFFEAF2E6)), children: [
                celula(''),
                celula('Planilha', estilo: cab.copyWith(color: const Color(0xFFB3261E))),
                celula('Eito', estilo: cab.copyWith(color: Cores.olivaEscuro)),
              ]),
              for (final (i, l) in _linhas.indexed)
                TableRow(decoration: BoxDecoration(color: i.isEven ? Colors.white : const Color(0xFFF5F8F4)), children: [
                  celula(l.$1, estilo: const TextStyle(color: Cores.tinta, fontSize: 13.5, fontWeight: FontWeight.w800)),
                  celula(l.$2, icone: Icons.close, corIcone: const Color(0xFFD93A2B)),
                  celula(l.$3, icone: Icons.check_circle, corIcone: const Color(0xFF2E9D48)),
                ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Calculadora rápida: número de cabeças → plano certo e preço.
class CalculadoraPlano extends StatefulWidget {
  const CalculadoraPlano({super.key, required this.onPlano, this.inicial = 150});
  final ValueChanged<PlanoEito> onPlano;
  final int inicial;

  @override
  State<CalculadoraPlano> createState() => _CalculadoraPlanoState();
}

class _CalculadoraPlanoState extends State<CalculadoraPlano> {
  late final _cabecas = TextEditingController(text: '${widget.inicial}');

  @override
  void dispose() {
    _cabecas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(_cabecas.text) ?? 0;
    final p = planoSugerido(n);
    final mes = _reais(p.mes), ano = _reais(p.ano);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cartao(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Qual plano é o seu?',
            textAlign: TextAlign.center,
            style: TextStyle(color: Cores.olivaEscuro, fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        TextField(
          controller: _cabecas,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          decoration: const InputDecoration(
            labelText: 'Quantas cabeças você tem?',
            prefixIcon: Icon(Icons.pets),
            suffixText: 'cabeças',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
          for (final v in [50, 150, 300, 800])
            ActionChip(
              backgroundColor: Colors.white,
              side: const BorderSide(color: Cores.olivaEscuro),
              label: Text('$v', style: const TextStyle(color: Cores.olivaEscuro, fontWeight: FontWeight.w800)),
              onPressed: () => setState(() => _cabecas.text = '$v'),
            ),
        ]),
        const SizedBox(height: 12),
        if (n > 0)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8D6),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Cores.laranja, width: 2),
            ),
            child: Column(children: [
              Text(p.titulo, style: const TextStyle(color: Cores.olivaEscuro, fontSize: 22, fontWeight: FontWeight.w900)),
              Text(p.maxAnimais == null ? 'acima de 300 animais · ${p.versao}' : 'até ${p.maxAnimais} animais · ${p.versao}',
                  style: const TextStyle(color: Cores.tinta, fontSize: 14)),
              const SizedBox(height: 8),
              Text('R\$ ${p.mes} por mês',
                  style: const TextStyle(color: Cores.tinta, fontSize: 26, fontWeight: FontWeight.w900)),
              Text('ou R\$ ${p.ano} por ano', style: const TextStyle(color: Cores.tinta, fontSize: 15)),
              const SizedBox(height: 6),
              Text('Sai por R\$ ${_brl(mes / n)} por cabeça no mês (no anual, R\$ ${_brl(ano / 12 / n)}).',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFBF360C), fontSize: 14, fontWeight: FontWeight.w800)),
              if (n <= 100) ...[
                const SizedBox(height: 6),
                const Text('Quer só o básico? A Fazenda Simples, versão simples, custa R\$ 9,90.',
                    textAlign: TextAlign.center, style: TextStyle(color: Cores.tinta, fontSize: 13)),
              ],
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Cores.olivaEscuro,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: () => widget.onPlano(p),
                icon: const Icon(Icons.rocket_launch_outlined),
                label: const Text('COMEÇAR GRÁTIS', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// Faixa de confiança: onde ficam os dados, sem sinal e cancelamento.
class FaixaConfianca extends StatelessWidget {
  const FaixaConfianca({super.key});

  static const _itens = [
    (Icons.cloud_done, 'Dados guardados nos servidores do Google'),
    (Icons.signal_cellular_off, 'Funciona sem sinal no curral'),
    (Icons.event_busy, 'Sem fidelidade: cancela quando quiser'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, v) in _itens.indexed) ...[
            if (i > 0) const VerticalDivider(color: Colors.white24, width: 10),
            Expanded(
              child: Column(children: [
                Icon(v.$1, color: Cores.laranja, size: 28),
                const SizedBox(height: 4),
                Text(v.$2,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.2)),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Cupom de quem chegou pelo link de indicação de um amigo.
class CartaoCupom extends StatelessWidget {
  const CartaoCupom({super.key, required this.codigo, required this.onUsar});
  final String codigo;
  final VoidCallback onUsar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFD84315), Color(0xFFF57C00)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Cores.laranja, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.card_giftcard, color: Colors.white, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Você ganhou $descontoIndicacao% de desconto!',
                  style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
              Text('Indicação de um amigo · cupom ${codigo.toUpperCase()}',
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
        const SizedBox(height: 6),
        const Text('Teste 30 dias grátis. O cupom fica guardado na sua conta para o desconto na assinatura.',
            style: TextStyle(color: Colors.white, fontSize: 14, height: 1.3)),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFFBF360C),
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: onUsar,
          icon: const Icon(Icons.redeem),
          label: const Text('USAR MEU CUPOM', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ]),
    );
  }
}

/// Selo de origem: feito em Goiás, para o pecuarista.
class SeloGoias extends StatelessWidget {
  const SeloGoias({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2E6),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Cores.olivaEscuro.withValues(alpha: .35)),
      ),
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.location_on, color: Color(0xFF1565C0), size: 20),
        SizedBox(width: 4),
        Flexible(
          child: Text('Feito em Goiás, para o pecuarista',
              style: TextStyle(color: Cores.olivaEscuro, fontSize: 14.5, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

/// Cartões por perfil: o que o Eito faz para o produtor, o veterinário e o contador.
class CartoesPerfil extends StatefulWidget {
  const CartoesPerfil({super.key});

  @override
  State<CartoesPerfil> createState() => _CartoesPerfilState();
}

class _CartoesPerfilState extends State<CartoesPerfil> {
  int _sel = 0;

  static const _perfis = [
    (
      'Sou produtor',
      Icons.agriculture,
      Color(0xFF2E7D32),
      [
        'Pesagem e ganho de peso lançados no curral, mesmo sem sinal',
        'Inseminação com todas as fases da IATF',
        'Custo por cabeça e painel de indicadores',
        'Equipe com acesso do gerente e do peão',
      ],
    ),
    (
      'Sou veterinário',
      Icons.medical_services,
      Color(0xFF1565C0),
      [
        'Protocolos de IATF com D0, D8, inseminação e diagnóstico',
        'Ficha de cada vaca com o histórico reprodutivo',
        'Vacinas, carência e sanidade obrigatória',
        'Relatórios em PDF para entregar ao cliente',
      ],
    ),
    (
      'Sou contador',
      Icons.calculate,
      Color(0xFF6A1B9A),
      [
        'Lança contas, custos e dívidas da fazenda',
        'LCDPR e Imposto de Renda da atividade rural',
        'Funrural e agenda fiscal',
        'Relatórios financeiros prontos para exportar',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = _perfis[_sel];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cartao(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (final (i, v) in _perfis.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Material(
                color: i == _sel ? v.$3 : Colors.white,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() => _sel = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: v.$3, width: 2),
                    ),
                    child: Column(children: [
                      Icon(v.$2, color: i == _sel ? Colors.white : v.$3, size: 28),
                      const SizedBox(height: 4),
                      Text(v.$1,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: i == _sel ? Colors.white : v.$3, fontSize: 13.5, fontWeight: FontWeight.w900)),
                    ]),
                  ),
                ),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 12),
        for (final t in p.$4)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.check_circle, color: p.$3, size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(t, style: const TextStyle(color: Cores.tinta, fontSize: 15.5, height: 1.3))),
            ]),
          ),
      ]),
    );
  }
}
