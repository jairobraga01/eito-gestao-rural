// Relação total das fêmeas ativas para montar o lote do protocolo de IATF:
// marcar uma por uma, todas, ou por categoria. Prenhes e vacas em outro
// protocolo em andamento aparecem marcadas e ficam fora do "Todas".
import 'package:material_ui/material_ui.dart';

import '../dados/cadastro_animal.dart' show situacaoReprodutiva;
import '../dados/db.dart';
import '../dados/iatf.dart' show diasDeParida;
import '../dados/indicadores.dart' show eccEm;
import '../tema.dart';
import '../util/util.dart';

class EscolherVacasPage extends StatefulWidget {
  const EscolherVacasPage({super.key, this.iniciais = const [], this.emOutroProtocolo});
  final List<int> iniciais;

  /// Nome do outro protocolo em andamento em que a vaca está (ou null).
  final String? Function(int vacaId)? emOutroProtocolo;

  @override
  State<EscolherVacasPage> createState() => _EscolherVacasPageState();
}

/// Dias depois do parto em que a vaca já pode entrar no protocolo (puerpério).
const diasMinimosPosParto = 35;

/// Idade mínima (meses) para a novilha entrar no protocolo.
const idadeMinimaProtocolo = 12;

/// ECC mínimo para entrar no protocolo sem aviso.
const eccMinimoProtocolo = 2.5;

class _Vaca {
  _Vaca(this.animal, this.situacao, this.outro, this.diasParida, this.ecc, this.idade);
  final Reg animal;
  final String? situacao;
  final String? outro;
  final int? diasParida;
  final double? ecc;

  /// Idade em meses (null sem a data de nascimento).
  final int? idade;
  int get id => animal['id'] as int;
  bool get prenhe => (situacao ?? '').startsWith('Prenhe');
  bool get livre => !prenhe && outro == null;

  /// Bezerra: abaixo da idade mínima, ou nessa categoria sem a data de nascimento.
  bool get novaDemais => idade == null ? txt(animal['categoria']) == 'Bezerra' : idade! < idadeMinimaProtocolo;

  /// Entra no "Selecionar todas". A bezerra só entra marcada uma a uma.
  bool get entraNoTodas => livre && !novaDemais;

  /// Pronta para o protocolo: livre, sem DG pendente, fora do descarte, com
  /// $diasMinimosPosParto dias ou mais de parida e ECC de 2,5 para cima (quando medido).
  bool get pronta =>
      entraNoTodas &&
      animal['descarte'] != true &&
      !(situacao ?? '').startsWith('Aguardando') &&
      (diasParida == null || diasParida! >= diasMinimosPosParto) &&
      (ecc == null || ecc! >= eccMinimoProtocolo);

  /// Por que não está pronta (para mostrar na lista).
  String? get motivoNaoPronta {
    if (!livre || pronta) return null;
    if (novaDemais) return 'nova demais';
    if (animal['descarte'] == true) return 'marcada para descarte';
    if ((situacao ?? '').startsWith('Aguardando')) return 'esperando DG';
    if (diasParida != null && diasParida! < diasMinimosPosParto) return 'parida há só $diasParida dias';
    if (ecc != null && ecc! < eccMinimoProtocolo) return 'ECC baixo';
    return null;
  }
}

class _EscolherVacasPageState extends State<EscolherVacasPage> {
  List<_Vaca>? _vacas;
  late final Set<int> _sel = {...widget.iniciais};
  String _busca = '';
  String? _categoria;
  bool _soProntas = false;

  @override
  void initState() {
    super.initState();
    final hoje = hojeIso();
    Db.animais(sexo: 'F', soAtivos: true).then((l) {
      if (!mounted) return;
      l.sort((x, y) => Db.compararBrinco(x['brinco'], y['brinco']));
      setState(() => _vacas = [
            for (final a in l)
              _Vaca(a, situacaoReprodutiva(a, hoje), widget.emOutroProtocolo?.call(a['id'] as int),
                  diasDeParida(a['id'] as int, hoje), eccEm(a['id'] as int, hoje),
                  mesesDeIdade(a['nascimento'])),
          ]);
    });
  }

  List<_Vaca> get _visiveis {
    final b = _busca.trim().toLowerCase();
    return [
      for (final v in _vacas ?? const <_Vaca>[])
        if ((_categoria == null || txt(v.animal['categoria']) == _categoria) &&
            (!_soProntas || v.pronta) &&
            (b.isEmpty ||
                '${v.animal['brinco']} ${txt(v.animal['nome'])} ${txt(v.animal['lote_nome'])}'.toLowerCase().contains(b)))
          v,
    ];
  }

  void _confirmar() {
    final porId = {for (final v in _vacas ?? const <_Vaca>[]) v.id: v.animal};
    Navigator.pop(context, [
      for (final id in Db.ordenarPorBrinco(_sel))
        if (porId[id] case final a?) a,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final vacas = _vacas;
    final visiveis = _visiveis;
    final livres = [for (final v in visiveis) if (v.entraNoTodas) v.id];
    final todasMarcadas = livres.isNotEmpty && livres.every(_sel.contains);
    final categorias = {for (final v in vacas ?? const <_Vaca>[]) txt(v.animal['categoria'])}..remove('');
    return Scaffold(
      appBar: AppBar(title: const Text('Vacas do protocolo')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            key: const Key('vacas-confirmar'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
            onPressed: _sel.isEmpty ? null : _confirmar,
            icon: const Icon(Icons.check, size: 28),
            label: Text('USAR ${_sel.length} ${_sel.length == 1 ? 'VACA' : 'VACAS'}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ),
        ),
      ),
      body: vacas == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 24), children: [
              TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Brinco, nome ou lote'),
                onChanged: (v) => setState(() => _busca = v),
              ),
              if (categorias.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  ChoiceChip(
                      label: const Text('Todas as categorias'),
                      selected: _categoria == null,
                      onSelected: (_) => setState(() => _categoria = null)),
                  for (final c in categorias.toList()..sort())
                    ChoiceChip(label: Text(c), selected: _categoria == c, onSelected: (_) => setState(() => _categoria = c)),
                ]),
              ],
              const SizedBox(height: 8),
              SwitchListTile(
                key: const Key('vacas-prontas'),
                contentPadding: EdgeInsets.zero,
                value: _soProntas,
                onChanged: (v) => setState(() => _soProntas = v),
                title: Text('Só as prontas (${vacas.where((v) => v.pronta).length})',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('Vazias ou novilhas de $idadeMinimaProtocolo meses ou mais, com $diasMinimosPosParto dias ou mais de parida, ECC 2,5 ou mais '
                    '(quando medido), sem DG pendente e fora do descarte.'),
              ),
              Material(
                color: Cores.olivaEscuro,
                borderRadius: BorderRadius.circular(14),
                child: CheckboxListTile(
                  key: const Key('vacas-todas'),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  checkColor: Cores.azul,
                  activeColor: Cores.laranja,
                  side: const BorderSide(color: Colors.white, width: 2),
                  value: todasMarcadas,
                  onChanged: livres.isEmpty
                      ? null
                      : (v) => setState(() => v == true ? _sel.addAll(livres) : _sel.removeAll(livres)),
                  title: Text('SELECIONAR TODAS (${livres.length})',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                  subtitle: Text(
                      '${_sel.length} de ${vacas.length} marcadas'
                      '${livres.length < visiveis.length ? ' · prenhes, bezerras e em outro protocolo ficam de fora' : ''}',
                      style: const TextStyle(color: Colors.white70)),
                ),
              ),
              const SizedBox(height: 6),
              for (final v in visiveis)
                CheckboxListTile(
                  key: Key('vaca-${v.animal['brinco']}'),
                  dense: true,
                  value: _sel.contains(v.id),
                  onChanged: (m) => setState(() => m == true ? _sel.add(v.id) : _sel.remove(v.id)),
                  title: Text('Brinco ${v.animal['brinco']}${txt(v.animal['nome']).isEmpty ? '' : ' – ${v.animal['nome']}'}',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  subtitle: Text(
                    [
                      txt(v.animal['categoria']),
                      txt(v.animal['lote_nome']),
                      if (v.outro != null) 'em outro protocolo: ${v.outro}' else if (v.situacao != null) v.situacao!,
                      if (v.ecc != null) 'ECC ${v.ecc!.toString().replaceAll('.', ',')}',
                      if (v.motivoNaoPronta case final m?) 'ainda não: $m',
                    ].where((x) => x.isNotEmpty).join(' · '),
                    style: TextStyle(color: v.livre ? Colors.black54 : Cores.alerta, fontWeight: v.livre ? null : FontWeight.w700),
                  ),
                ),
              if (visiveis.isEmpty)
                const Padding(padding: EdgeInsets.all(24), child: Text('Nenhuma fêmea ativa encontrada.')),
            ]),
    );
  }
}
