import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/pnib.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../dispositivos/leitor_teclado.dart';
import '../tema.dart';
import '../util/util.dart';
import 'animais.dart' show FichaAnimalPage;
import 'base.dart';

/// PNIB: cronograma da Portaria SDA/MAPA nº 1.730/2026 (adiou a 1.331/2025), plano de ação da
/// fazenda, quem falta identificar, número oficial e planilha.
class PnibPage extends StatelessWidget {
  const PnibPage({super.key});

  static Future<void> lancarNumero(BuildContext context, Reg a) async {
    final r = await showDialog<(String, String?, String?)>(context: context, builder: (_) => _NumeroOficialDialog(animal: a));
    if (r == null || r.$1.trim().isEmpty) return;
    try {
      await gravarNumeroOficial(a['id'] as int, r.$1, dispositivo: r.$2, data: r.$3);
      if (context.mounted) avisar(context, 'Número oficial gravado em ${rotulo(a)}.');
    } on RegistroDuplicado catch (e) {
      if (context.mounted) avisar(context, e.mensagem);
    }
  }

  Future<void> _usarEletronicos(BuildContext context, SituacaoPnib s) async {
    final ok = await confirmar(
      context,
      'Usar o brinco eletrônico como número oficial',
      '${s.eletronico076.length} animal(is) têm brinco eletrônico com código 076 e nenhum número oficial.\n\n'
          'Só confirme se esses brincos são os oficiais do PNIB (amarelos, com o número impresso). '
          'Brinco eletrônico particular também pode começar com 076.',
      ok: 'Usar como oficial',
    );
    if (!ok) return;
    final n = await usarEletronicoComoOficial(s.eletronico076);
    if (context.mounted) avisar(context, '$n número(s) oficial(is) gravado(s).');
  }

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Brinco oficial (PNIB)',
      fab: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VincularPnibPage())),
        icon: const Icon(Icons.contactless_outlined),
        label: const Text('VINCULAR NO CURRAL'),
      ),
      acoes: [
        IconButton(
          tooltip: 'Baixar a planilha do PNIB',
          icon: const Icon(Icons.download_outlined),
          onPressed: () {
            if (!baixarArquivo('pnib_identificacao_${hojeIso()}.csv', csvIdentificacao(), tipo: 'text/csv')) {
              avisar(context, 'O download só funciona no navegador.');
            }
          },
        ),
      ],
      corpo: AoMudar<(SituacaoPnib, List<ItemPlanoPnib>)>(
        carregar: () async => (situacaoPnib(), planoAcaoPnib()),
        builder: (context, d) {
          final (s, plano) = d;
          final hoje = s.dia;
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: Kpi('Identificados', '${(s.percentual * 100).round()}%', icone: Icons.verified_outlined)),
                Expanded(child: Kpi('Sem número oficial', '${s.semNumero.length}', icone: Icons.warning_amber, cor: s.semNumero.isEmpty ? null : Cores.alerta)),
                Expanded(child: Kpi('Obrigados agora', '${s.obrigatorios.length}', icone: Icons.gavel, cor: s.obrigatorios.isEmpty ? null : Cores.alerta)),
              ]),
            ),
            _Cartao(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Etapa ${s.etapa.numero > 4 ? 'final' : s.etapa.numero} · ${s.etapa.titulo}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Cores.olivaEscuro)),
                const SizedBox(height: 4),
                Text(s.etapa.detalhe, style: const TextStyle(fontSize: 15, height: 1.35)),
                const SizedBox(height: 8),
                Text(
                  '${s.ativos} animais ativos · ${s.identificados} com número oficial'
                  '${s.soEletronico > 0 ? ' · ${s.soEletronico} têm brinco eletrônico, mas falta o número oficial' : ''}.',
                  style: const TextStyle(fontSize: 14, color: Colors.black54),
                ),
              ]),
            ),
            if (s.eletronico076.isNotEmpty)
              _Cartao(
                cor: const Color(0xFFFFF8D6),
                child: Row(children: [
                  const Icon(Icons.contactless_outlined, color: Cores.azul),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${s.eletronico076.length} animal(is) com brinco eletrônico 076 e sem número oficial.')),
                  TextButton(onPressed: () => _usarEletronicos(context, s), child: const Text('USAR')),
                ]),
              ),
            const Secao('Cronograma da Portaria nº 1.730/2026'),
            for (final e in etapasPnib) _LinhaEtapa(e, atual: e.numero == s.etapa.numero, passou: e.fim.compareTo(hoje) < 0),
            Secao('Plano de ação da fazenda (${plano.where((i) => i.feito).length}/${plano.length})'),
            for (final i in plano)
              CheckboxListTile(
                value: i.feito,
                onChanged: i.automatico ? null : (v) => marcarItemPlano(i.chave, v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(i.titulo,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration: i.feito ? TextDecoration.lineThrough : null,
                        color: i.atrasado(hoje) ? Cores.alerta : null)),
                subtitle: Text('${i.detalhe}\nPrazo: ${br(i.prazo)}${i.automatico ? ' · o app marca sozinho' : ''}'),
                isThreeLine: true,
              ),
            const Secao('Ajustes'),
            SwitchListTile(
              value: emProtocoloPrivado,
              onChanged: (v) => salvarConfigPnib({'protocolo_privado': v}),
              title: const Text('A fazenda está em protocolo privado'),
              subtitle: const Text('Frigorífico, certificadora, SISBOV, Cota Hilton: obrigatório desde a etapa 3.'),
            ),
            SwitchListTile(
              value: estadoAntecipou,
              onChanged: (v) => salvarConfigPnib({'estado_antecipou': v}),
              title: Text('O estado antecipou a obrigação (${orgaoDefesa()})'),
              subtitle: const Text('Trata todo o rebanho como obrigado a ter número para sair da fazenda.'),
            ),
            if (s.obrigatorios.isNotEmpty) ...[
              Secao('Obrigados agora (${s.obrigatorios.length})'),
              for (final (a, motivo) in s.obrigatorios.take(300)) _LinhaAnimal(a, motivo: motivo),
            ],
            Secao('Falta identificar (${s.semNumero.length}) · fêmeas primeiro'),
            if (s.semNumero.isEmpty) const Vazio('Todos os animais ativos têm número oficial.', icone: Icons.verified),
            for (final a in () {
              final obrig = {for (final o in s.obrigatorios) o.$1['id']};
              return s.semNumero.where((a) => !obrig.contains(a['id'])).take(300);
            }())
              _LinhaAnimal(a),
            if (s.semNumero.length > 300) const Padding(padding: EdgeInsets.all(16), child: Text('Mostrando os 300 primeiros.')),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                'Fonte: Portaria SDA/MAPA nº 1.331, de 21/07/2025, com o cronograma adiado em um ano pela Portaria SDA/MAPA nº 1.730, de 23/12/2026, e Plano Estratégico PNIB (MAPA). '
                'Confira no órgão de defesa do seu estado as datas locais.',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _Cartao extends StatelessWidget {
  const _Cartao({required this.child, this.cor = Colors.white});
  final Widget child;
  final Color cor;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(12)),
          child: child,
        ),
      );
}

class _LinhaEtapa extends StatelessWidget {
  const _LinhaEtapa(this.e, {required this.atual, required this.passou});
  final EtapaPnib e;
  final bool atual, passou;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: CircleAvatar(
          backgroundColor: atual ? Cores.oliva : (passou ? Colors.black12 : Cores.laranja),
          foregroundColor: atual ? Colors.white : Cores.azul,
          child: passou ? const Icon(Icons.check, size: 18) : Text(e.numero > 4 ? '!' : '${e.numero}'),
        ),
        title: Text('${e.titulo} · ${e.periodo}', style: TextStyle(fontWeight: atual ? FontWeight.w800 : FontWeight.w600)),
        subtitle: Text(e.detalhe),
        tileColor: atual ? const Color(0xFFE8F5E9) : null,
      );
}

class _LinhaAnimal extends StatelessWidget {
  const _LinhaAnimal(this.a, {this.motivo});
  final Reg a;
  final String? motivo;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(a['sexo'] == 'F' ? Icons.female : Icons.male, color: a['sexo'] == 'F' ? Colors.pink : Cores.azul),
        title: Text(rotulo(a), style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text([
          if (motivo != null) motivo!,
          txt(a['categoria']),
          if (txt(a['nascimento']).isNotEmpty) 'nasceu ${br(a['nascimento'])}',
          if (txt(a['rfid']).isNotEmpty) 'eletrônico ${a['rfid']}',
        ].where((x) => x.isNotEmpty).join(' · ')),
        trailing: FilledButton.tonal(onPressed: () => PnibPage.lancarNumero(context, a), child: const Text('Nº OFICIAL')),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(a['id'] as int))),
      );
}

class _NumeroOficialDialog extends StatefulWidget {
  const _NumeroOficialDialog({required this.animal});
  final Reg animal;

  @override
  State<_NumeroOficialDialog> createState() => _NumeroOficialDialogState();
}

class _NumeroOficialDialogState extends State<_NumeroOficialDialog> {
  final c = TextEditingController();
  late String? dispositivo = txt(widget.animal['pnib_dispositivo']).isEmpty ? dispositivosPnib.first : txt(widget.animal['pnib_dispositivo']);
  String? data = hojeIso();
  VoidCallback? _cancelar;

  @override
  void initState() {
    super.initState();
    _cancelar = LeitorTeclado.instancia.assinar((t) {
      if (!parecePeso(t)) setState(() => c.text = soDigitos(t));
    });
  }

  @override
  void dispose() {
    _cancelar?.call();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aviso = avisoNumero(c.text);
    return AlertDialog(
      title: Text('Número oficial · ${rotulo(widget.animal)}'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Digite os 15 dígitos do brinco oficial (076…) ou encoste o bastão no brinco eletrônico oficial.'),
          gap,
          TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Número oficial (PNIB / SISBOV)',
              prefixIcon: const Icon(Icons.verified_outlined),
              helperText: aviso ?? (ehNumeroPnib(c.text) ? 'Manejo: ${numeroManejo(c.text)}' : null),
              helperMaxLines: 3,
              helperStyle: TextStyle(color: aviso == null ? Cores.sucesso : Cores.alerta),
            ),
          ),
          gap,
          escolha('Dispositivo', dispositivo, dispositivosPnib, (v) => setState(() => dispositivo = v)),
          gap,
          DateField(label: 'Identificado em', value: data, permitirFuturo: false, onChanged: (v) => setState(() => data = v)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(context, (c.text, dispositivo, data)), child: const Text('Gravar')),
      ],
    );
  }
}

/// Vincular no curral, em série: 1) identifica o animal (bastão no brinco
/// antigo ou o número do brinco visual); 2) encosta o bastão no brinco
/// homologado do PNIB (o número 076… vem gravado de fábrica no chip);
/// 3) grava e já espera o próximo. O chip antigo continua no animal: o
/// Eito acha o animal pelos dois números.
class VincularPnibPage extends StatefulWidget {
  const VincularPnibPage({super.key});

  @override
  State<VincularPnibPage> createState() => _VincularPnibPageState();
}

class _VincularPnibPageState extends State<VincularPnibPage> {
  final busca = TextEditingController();
  Reg? animal;
  String? aviso;
  bool avisoRuim = false;
  String? naoPnib; // leitura que não segue o padrão 076, aguardando confirmação
  String dispositivo = 'Bandeira + botton (um eletrônico)';
  final feitos = <String>[];
  VoidCallback? _cancelar;

  @override
  void initState() {
    super.initState();
    _cancelar = LeitorTeclado.instancia.assinar((t) {
      if (!parecePeso(t)) _ler(t.trim());
    });
  }

  @override
  void dispose() {
    _cancelar?.call();
    busca.dispose();
    super.dispose();
  }

  void _avisar(String msg, {bool ruim = false}) => setState(() {
        aviso = msg;
        avisoRuim = ruim;
      });

  Future<void> _ler(String codigo) async {
    if (codigo.isEmpty) return;
    if (animal == null) return _identificar(codigo);
    final n = soDigitos(codigo);
    if (n == soDigitos(txt(animal!['rfid']))) {
      // Mesmo chip já lançado no animal: só vale se ele for o homologado do PNIB.
      setState(() => naoPnib = ehNumeroPnib(n) ? n : null);
      _avisar(ehNumeroPnib(n)
          ? 'Esse chip já está lançado em ${rotulo(animal!)}. Só grave como oficial se for o brinco homologado do PNIB.'
          : 'Esse é o brinco antigo de ${rotulo(animal!)}. Agora leia o brinco do PNIB.', ruim: ehNumeroPnib(n));
      return;
    }
    if (!ehNumeroPnib(n)) {
      setState(() => naoPnib = n);
      _avisar('O código $n não segue o padrão PNIB (076 + 12 dígitos). Confira se é o brinco homologado.', ruim: true);
      return;
    }
    await _gravar(n);
  }

  Future<void> _identificar(String codigo) async {
    final a = await Db.buscarPorCodigo(codigo, soDestaFazenda: true);
    if (a == null) {
      _avisar(ehNumeroPnib(codigo)
          ? 'Brinco PNIB lido, mas falta dizer de qual animal: leia o brinco antigo ou digite o brinco visual primeiro.'
          : 'Nenhum animal ativo com "$codigo" nesta fazenda.', ruim: true);
      return;
    }
    if (a['status'] != 'Ativo') {
      _avisar('${rotulo(a)} não está ativo.', ruim: true);
      return;
    }
    if (temNumeroOficial(a)) {
      _avisar('${rotulo(a)} já tem número oficial ${formatarPnib(a['sisbov'])}.', ruim: true);
      return;
    }
    busca.clear();
    setState(() {
      animal = a;
      naoPnib = null;
    });
    _avisar('${rotulo(a)} identificado. Encoste o bastão no brinco do PNIB.');
  }

  Future<void> _gravar(String numero) async {
    final a = animal!;
    try {
      await gravarNumeroOficial(a['id'] as int, numero, dispositivo: dispositivo, data: hojeIso());
      setState(() {
        feitos.insert(0, '${rotulo(a)} → ${formatarPnib(numero)}');
        animal = null;
        naoPnib = null;
      });
      _avisar('Vinculado: ${rotulo(a)} → ${formatarPnib(numero)}. Próximo animal.');
    } on RegistroDuplicado catch (e) {
      _avisar(e.mensagem, ruim: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final etapa = animal == null ? '1. Leia o brinco antigo ou digite o brinco visual' : '2. Encoste o bastão no brinco do PNIB';
    return Scaffold(
      appBar: AppBar(title: Text('Vincular PNIB (${feitos.length} hoje)')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(etapa, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Cores.olivaEscuro)),
        gap,
        if (animal == null)
          Row(children: [
            Expanded(
              child: TextField(
                controller: busca,
                autofocus: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 22),
                decoration: const InputDecoration(labelText: 'Brinco visual ou eletrônico antigo'),
                onSubmitted: (v) => _identificar(v.trim()),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => _identificar(busca.text.trim()), child: const Text('ACHAR')),
          ])
        else
          Card(
            color: const Color(0xFFE8F5E9),
            child: ListTile(
              leading: Icon(animal!['sexo'] == 'F' ? Icons.female : Icons.male, size: 36),
              title: Text(rotulo(animal!), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              subtitle: Text([
                txt(animal!['categoria']),
                if (txt(animal!['rfid']).isNotEmpty) 'chip antigo ${animal!['rfid']} (continua valendo)',
              ].where((x) => x.isNotEmpty).join(' · ')),
              trailing: IconButton(
                tooltip: 'Trocar o animal',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() {
                  animal = null;
                  naoPnib = null;
                  aviso = null;
                }),
              ),
            ),
          ),
        if (aviso != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(aviso!,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: avisoRuim ? Cores.alerta : Cores.sucesso)),
          ),
        if (animal != null && naoPnib != null)
          OutlinedButton(onPressed: () => _gravar(naoPnib!), child: Text('GRAVAR $naoPnib MESMO ASSIM')),
        if (animal != null) ...[
          gap,
          const Text('Sem bastão? Digite os 15 dígitos impressos no brinco:'),
          TextField(
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Número do PNIB (076…)'),
            onSubmitted: (v) => _ler(v),
          ),
        ],
        gap,
        escolha('Brinco aplicado', dispositivo, dispositivosPnib, (v) => setState(() => dispositivo = v ?? dispositivo)),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Use só brinco homologado: o número oficial vem gravado de fábrica no chip, e o chip antigo não pode ser regravado. '
            'Depois baixe a planilha na tela do PNIB e envie ao órgão de defesa do estado, que leva à base nacional.',
            style: TextStyle(color: Colors.black54),
          ),
        ),
        if (feitos.isNotEmpty) ...[
          const Secao('Vinculados agora'),
          for (final f in feitos) ListTile(dense: true, leading: const Icon(Icons.check_circle, color: Cores.sucesso), title: Text(f)),
        ],
      ]),
    );
  }
}
