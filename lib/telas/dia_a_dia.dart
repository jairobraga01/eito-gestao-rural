// Telas do "Dia a dia da fazenda": caderno, recados, ponto, manutenção,
// fotos do pasto, conferência no pasto, sal e proteinado, bezerros
// enjeitados, animais esquecidos, ano x ano, valor do gado, quantos cabem,
// seguros e fazenda de exemplo. A lógica fica em lib/dados/dia_a_dia.dart.
import 'dart:convert';

import 'package:flutter/services.dart' show FilteringTextInputFormatter, LengthLimitingTextInputFormatter;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../dados/dia_a_dia.dart';
import '../dados/funcionarios.dart' show ehPrestador;
import '../dados/mercado.dart' show buscarCotacaoB3;
import '../dados/proteinado.dart' show cotacoes;
import '../tema.dart';
import '../util/util.dart';
import 'animais.dart' show FichaAnimalPage;
import 'mapa.dart' show tirarFoto;
import '../dados/horas_extras.dart';
import '../widgets/formulario.dart';
import 'agua_pasto.dart' show AguaPastoPage;
import 'cadernos.dart';
import 'dose_peso.dart' show DosePesoPage;
import 'enfermaria.dart' show EnfermariaPage;
import 'epi.dart' show EpiPage;
import 'gado_furtado.dart' show GadoFurtadoPage;
import 'ganho_pasto.dart' show GanhoPastoPage;
import 'herbicida.dart' show PastoHerbicidaPage;
import 'passagem_servico.dart' show PassagemServicoPage;
import 'socorro.dart' show SocorroPage;
import 'vermifugo.dart' show VermifugoPage;
import 'retrospectiva.dart' show RetrospectivaPage;
import 'ronda.dart' show RondaPage;
import 'tanque_diesel.dart' show TanqueDieselPage;
import 'tropa.dart' show TropaPage;
import 'vendedores_gado.dart' show VendedoresGadoPage;
import 'visita_vet.dart' show VisitaVetPage;
import '../widgets/microfone.dart';
import '../widgets/tela_escura.dart';

String _quemSou() => Db.autor?.nome ?? 'Dono';
String _meuUid() => Db.autor?.uid ?? Db.dono ?? '';

List<Reg> _piquetes() => [
      for (final q in Db.registros('piquetes'))
        if ((q['propriedade_id'] as num?)?.toInt() == Db.pid) q,
    ]..sort((a, b) => txt(a['nome']).toLowerCase().compareTo(txt(b['nome']).toLowerCase()));

Future<void> _whats(String texto) =>
    launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'), mode: LaunchMode.externalApplication);

void _abrir(BuildContext context, Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));

/// Ícone redondo colorido, como os atalhos do painel.
Widget _icone(IconData i, Color cor) => CircleAvatar(
      backgroundColor: cor.withValues(alpha: 0.14),
      child: Icon(i, color: cor),
    );

// ---------- Tela que junta tudo ----------

/// O que há no Dia a dia da fazenda, por parte: ícone, cor, nome, explicação e tela.
/// A busca do menu também usa esta lista.
List<(String, List<(IconData, Color, String, String, Widget)>)> itensDiaADia() {
  final financeiro = !Db.ehCampo;
  return [
    ('Anotar', [
      (Icons.menu_book_outlined, const Color(0xFF6D4C41), 'Caderno da fazenda', 'O que aconteceu no dia, com foto', const CadernoPage()),
      (Icons.campaign_outlined, const Color(0xFFE65100), 'Recados para a equipe', 'Aviso que todos veem ao abrir o app', const RecadosPage()),
      (Icons.access_time, const Color(0xFF1565C0), 'Ponto dos funcionários', 'Chegada e saída, e o mês pronto', const PontoPage()),
      (Icons.handyman_outlined, const Color(0xFF00838F), 'Manutenção da fazenda', 'Cercas, bebedouros, porteiras', const ManutencaoPage()),
      (Icons.water_drop_outlined, const Color(0xFF0277BD), 'Ronda da água e do cocho', 'O que está há dias sem visita', const RondaPage()),
      (Icons.local_gas_station, const Color(0xFF37474F), 'Tanque de diesel', 'Quanto tem e quem gastou', const TanqueDieselPage()),
      (Icons.photo_library_outlined, const Color(0xFF558B2F), 'Fotos do pasto', 'Comparar o antes e o depois', const FotosPastoPage()),
      (Icons.shopping_basket_outlined, const Color(0xFFAD1457), 'Lista da cidade', 'O que falta comprar, para quem vai', const ListaCidadePage()),
      (Icons.construction, const Color(0xFF4E342E), 'Ferramentas emprestadas', 'Com quem está e desde quando', const FerramentasPage()),
      (Icons.assignment_ind_outlined, const Color(0xFF283593), 'Passagem de serviço', 'O que está em andamento, para quem fica', const PassagemServicoPage()),
    ]),
    ('Gado', [
      (Icons.healing, const Color(0xFFD81B60), 'Enfermaria do gado', 'Quem está em tratamento e a dose de hoje', const EnfermariaPage()),
      (Icons.fact_check_outlined, const Color(0xFF2E7D32), 'Conferir o rebanho no pasto', 'Quem faltou e quem sobrou', const ConferirRebanhoPage()),
      (Icons.medical_services_outlined, const Color(0xFF6A1B9A), 'Visita do veterinário', 'Data marcada e o que há para ele fazer', const VisitaVetPage()),
      (Icons.vaccines, const Color(0xFF00796B), 'Dose pelo peso', 'Quantos ml para cada um e quantos frascos', const DosePesoPage()),
      (Icons.medication_liquid_outlined, const Color(0xFF558B2F), 'Rodízio do vermífugo', 'Não repetir o mesmo e exame de fezes', const VermifugoPage()),
      (Icons.kitchen_outlined, const Color(0xFF1565C0), 'Geladeira das vacinas', 'Temperatura entre 2 e 8 °C', const GeladeiraPage()),
      (Icons.grain, const Color(0xFF8D6E00), 'Sal e proteinado por cabeça', 'Gramas por cabeça por dia', const SalCochoPage()),
      (Icons.child_care, const Color(0xFFAD1457), 'Bezerros enjeitados', 'Órfão ou rejeitado, e o peso', const EnjeitadosPage()),
      (Icons.bedroom_baby_outlined, const Color(0xFF795548), 'Cavalos e burros', 'Ferradura, vacina e exames', const TropaPage()),
      (Icons.manage_search, const Color(0xFFC62828), 'Animais esquecidos', 'Sem pesar, sem pasto, sem vacina', const EsquecidosPage()),
      (Icons.gpp_maybe_outlined, const Color(0xFFB3261E), 'Gado furtado', 'A relação pronta para a polícia', const GadoFurtadoPage()),
    ]),
    ('Pasto e água', [
      (Icons.water_drop, const Color(0xFF01579B), 'Água por pasto', 'Quanto bebem e se o bebedouro dá', const AguaPastoPage()),
      (Icons.trending_up, const Color(0xFF2E7D32), 'Qual pasto engorda mais', 'Ganho de peso em cada pasto', const GanhoPastoPage()),
      (Icons.sanitizer_outlined, const Color(0xFF6A1B9A), 'Pasto com herbicida', 'Quando o gado pode voltar', const PastoHerbicidaPage()),
      (Icons.local_fire_department_outlined, const Color(0xFFE65100), 'Aceiro e fogo', 'O que preparar antes da seca', const AceiroPage()),
    ]),
    ('Segurança', [
      (Icons.emergency_outlined, const Color(0xFFB3261E), 'Socorro', 'Telefones, localização e picada de cobra', const SocorroPage()),
      if (financeiro)
        (Icons.health_and_safety_outlined, const Color(0xFFBF5B00), 'EPI e treinamento', 'Entrega assinada e cursos que vencem', const EpiPage()),
      (Icons.recycling, const Color(0xFF00695C), 'Embalagens de veneno', 'Prazo para devolver e o comprovante', const EmbalagensPage()),
    ]),
    ('Números', [
      (Icons.compare_arrows, const Color(0xFF283593), 'Este ano x ano passado', 'Nascimentos, mortes, vendas, chuva', const AnoAnoPage()),
      (Icons.auto_awesome, const Color(0xFF00602A), 'Retrospectiva do ano', 'Imagem para mandar no WhatsApp', const RetrospectivaPage()),
      if (financeiro)
        (Icons.handshake_outlined, const Color(0xFFBF5B00), 'De quem comprar gado', 'Ganho de peso, mortes e lucro', const VendedoresGadoPage()),
      if (financeiro)
        (Icons.payments_outlined, const Color(0xFF00695C), 'Quanto o gado vale hoje', 'Peso × preço do boi', const ValorGadoPage()),
      (Icons.add_business_outlined, const Color(0xFF4527A0), 'Quantos cabem para comprar', 'Folga dos pastos', const QuantosCabemPage()),
    ]),
    if (financeiro || Db.ehDono)
      ('Fazenda', [
        if (financeiro) (Icons.verified_user_outlined, const Color(0xFF5D4037), 'Seguros', 'Apólices e aviso de vencimento', const SegurosPage()),
        if (financeiro) (Icons.bolt, const Color(0xFF8A6D00), 'Conta de luz', 'Consumo do mês e aviso quando dispara', const LuzPage()),
        if (Db.ehDono) (Icons.science_outlined, const Color(0xFF5E35B1), 'Fazenda de exemplo', 'Testar o app sem mexer na sua', const FazendaExemploPage()),
      ]),
  ];
}

class DiaADiaPage extends StatelessWidget {
  const DiaADiaPage({super.key});

  @override
  Widget build(BuildContext context) {
    final itens = itensDiaADia();
    return Scaffold(
      appBar: AppBar(title: const Text('Dia a dia da fazenda')),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: botaoCor(Icons.emergency_outlined, 'SOCORRO: SAMU, bombeiros, localização', Cores.alerta, () => _abrir(context, const SocorroPage())),
        ),
        for (final (titulo, l) in itens) ...[
          Secao(titulo),
          _GradeDiaADia([
            for (final (i, cor, nome, sub, tela) in l) (i, cor, nome, sub, () => _abrir(context, tela)),
          ]),
        ],
      ]),
    );
  }
}

/// Botões coloridos com ícone grande, dois por linha no celular
/// (três ou quatro em telas largas), no mesmo jeito da tela Relatórios.
class _GradeDiaADia extends StatelessWidget {
  const _GradeDiaADia(this.itens);
  final List<(IconData, Color, String, String, VoidCallback)> itens;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: LayoutBuilder(builder: (context, c) {
        final colunas = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 560 ? 3 : 2);
        final w = (c.maxWidth - (colunas - 1) * 10) / colunas;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (icone, cor, nome, sub, acao) in itens)
            SizedBox(
              width: w,
              height: MediaQuery.textScalerOf(context).scale(140),
              child: Material(
                color: cor,
                elevation: 1.5,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: acao,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icone, color: Colors.white, size: 28),
                      ),
                      const Spacer(),
                      Text(nome,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, height: 1.1)),
                      const SizedBox(height: 2),
                      Text(sub,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 12, height: 1.15)),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      }),
    );
  }
}

// ---------- Foto guardada fora das tabelas ----------

class _FotoGuardada extends StatelessWidget {
  const _FotoGuardada(this.id, {this.altura = 180});
  final int id;
  final double altura;

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: Db.foto(id),
        builder: (c, s) => s.data == null
            ? SizedBox(height: altura, child: const Center(child: Icon(Icons.image_outlined, color: Colors.black26)))
            : ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SemEscurecer(child: Image.memory(base64Decode(s.data!), height: altura, width: double.infinity, fit: BoxFit.cover)),
              ),
      );
}

// ---------- 16. Caderno da fazenda ----------

class CadernoPage extends StatelessWidget {
  const CadernoPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Caderno da fazenda')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.edit_note),
        label: const Text('Anotar'),
        onPressed: () => _abrir(context, const _NotaPage(tipo: 'caderno')),
      ),
      body: AoMudar<List<Reg>>(
        carregar: () async => doDiario('caderno'),
        builder: (c, l) => l.isEmpty
            ? Vazio('Anote o que acontece na fazenda: chuva, cerca caída, visita, gado doente. Fica tudo numa linha do tempo.',
                icone: Icons.menu_book_outlined, botao: 'Fazer a primeira anotação', onBotao: () => _abrir(context, const _NotaPage(tipo: 'caderno')))
            : ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 96), children: [
                for (final r in l)
                  Card(
                    child: InkWell(
                      onTap: () => _abrir(context, _NotaPage(tipo: 'caderno', nota: r)),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${br(r['data'])} · ${txt(r['criado_nome']).isEmpty ? 'Eu' : txt(r['criado_nome'])}',
                              style: const TextStyle(fontWeight: FontWeight.w700, color: Cores.olivaEscuro)),
                          const SizedBox(height: 4),
                          Text(txt(r['texto']), style: const TextStyle(fontSize: 17)),
                          if (r['tem_foto'] == true) ...[const SizedBox(height: 8), _FotoGuardada(r['id'] as int)],
                        ]),
                      ),
                    ),
                  ),
              ]),
      ),
    );
  }
}

/// Anotação do caderno ou recado para a equipe (texto, data e foto opcional).
class _NotaPage extends StatefulWidget {
  const _NotaPage({required this.tipo, this.nota});
  final String tipo;
  final Reg? nota;

  @override
  State<_NotaPage> createState() => _NotaPageState();
}

class _NotaPageState extends State<_NotaPage> {
  late final texto = TextEditingController(text: txt(widget.nota?['texto']));
  late String? data = (widget.nota?['data'] as String?) ?? hojeIso();
  String? foto;
  bool fotoMudou = false;
  bool get recado => widget.tipo == 'recado';

  @override
  void initState() {
    super.initState();
    if (widget.nota?['tem_foto'] == true) {
      Db.foto(widget.nota!['id'] as int).then((f) {
        if (mounted && !fotoMudou) setState(() => foto = f);
      });
    }
  }

  @override
  void dispose() {
    texto.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (texto.text.trim().isEmpty) {
      avisar(context, recado ? 'Escreva o recado.' : 'Escreva a anotação.');
      return;
    }
    final id = await salvarNoDiario(widget.tipo, {
      'data': data ?? hojeIso(),
      'texto': texto.text.trim(),
      if (!recado) 'tem_foto': foto != null,
    }, id: widget.nota?['id'] as int?);
    if (fotoMudou) await Db.salvarFoto(id, foto);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(
      child: Scaffold(
        appBar: AppBar(title: Text(recado ? 'Recado para a equipe' : 'Anotação'), actions: [
          if (widget.nota != null)
            IconButton(
              tooltip: 'Apagar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmar(context, 'Apagar?', '', ok: 'Apagar', lixeira: true) || !context.mounted) return;
                await apagarDoDiario(widget.nota!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ]),
        bottomNavigationBar: BotaoSalvar(onPressed: _salvar, texto: recado ? 'Mandar recado' : 'Salvar'),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          DateField(label: 'Data', value: data, onChanged: (v) => setState(() => data = v), obrigatorio: true),
          gap,
          TextField(
            controller: texto,
            minLines: 4,
            maxLines: 10,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: recado ? 'Recado' : 'O que aconteceu',
              hintText: recado ? 'Ex.: amanhã cedo vacinar o lote da recria' : 'Ex.: choveu 20 mm, a cerca do pasto 3 caiu',
              suffixIcon: BotaoMicrofone(texto),
            ),
          ),
          if (recado)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Aparece no início do app para toda a equipe até cada um tocar em "Li".'),
            ),
          if (!recado) ...[
            gap,
            if (foto != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SemEscurecer(child: Image.memory(base64Decode(foto!), height: 220, fit: BoxFit.cover)),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(foto == null ? 'Pôr foto' : 'Trocar foto'),
              onPressed: () async {
                final f = await tirarFoto(context);
                if (f != null) setState(() => (foto = f, fotoMudou = true));
              },
            ),
            if (foto != null)
              TextButton(onPressed: () => setState(() => (foto = null, fotoMudou = true)), child: const Text('Tirar a foto')),
          ],
        ]),
      ),
    );
  }
}

// ---------- 18. Recados ----------

class RecadosPage extends StatelessWidget {
  const RecadosPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = _meuUid();
    return Scaffold(
      appBar: AppBar(title: const Text('Recados para a equipe')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.campaign_outlined),
        label: const Text('Novo recado'),
        onPressed: () => _abrir(context, const _NotaPage(tipo: 'recado')),
      ),
      body: AoMudar<List<Reg>>(
        carregar: () async => doDiario('recado'),
        builder: (c, l) => l.isEmpty
            ? Vazio('Escreva um aviso para os peões e a equipe. Ele aparece no início do app de cada um até tocarem em "Li".',
                icone: Icons.campaign_outlined, botao: 'Escrever um recado', onBotao: () => _abrir(context, const _NotaPage(tipo: 'recado')))
            : ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 96), children: [
                for (final r in l)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${br(r['data'])} · de ${txt(r['criado_nome']).isEmpty ? 'Dono' : txt(r['criado_nome'])}',
                            style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFE65100))),
                        const SizedBox(height: 4),
                        Text(txt(r['texto']), style: const TextStyle(fontSize: 17)),
                        const SizedBox(height: 6),
                        Text(
                          ((r['lidos'] as List?) ?? const []).isEmpty
                              ? 'Ninguém marcou que leu ainda.'
                              : 'Leram: ${[for (final x in (r['lidos'] as List)) if (x is Map) txt(x['nome'])].join(', ')}',
                          style: const TextStyle(color: Colors.black54),
                        ),
                        Row(children: [
                          if (!recadoLido(r, uid))
                            TextButton.icon(
                              icon: const Icon(Icons.done),
                              label: const Text('Li'),
                              onPressed: () => marcarRecadoLido(r, uid, _quemSou()),
                            ),
                          const Spacer(),
                          if (r['criado_por'] == uid || Db.ehDono)
                            TextButton(onPressed: () => _abrir(context, _NotaPage(tipo: 'recado', nota: r)), child: const Text('Editar')),
                        ]),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }
}

/// Faixa no início do app com os recados que a pessoa ainda não leu.
class FaixaRecados extends StatelessWidget {
  const FaixaRecados({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Db.changes,
      builder: (c, _, __) {
        final l = recadosNaoLidos(_meuUid());
        if (l.isEmpty) return const SizedBox.shrink();
        final r = l.first;
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Card(
            color: const Color(0xFFFFF3E0),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.campaign, color: Color(0xFFE65100)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Recado de ${txt(r['criado_nome']).isEmpty ? 'Dono' : txt(r['criado_nome'])} · ${br(r['data'])}',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFE65100))),
                  ),
                ]),
                const SizedBox(height: 4),
                Text(txt(r['texto']), style: const TextStyle(fontSize: 17)),
                Row(children: [
                  if (l.length > 1)
                    TextButton(onPressed: () => _abrir(context, const RecadosPage()), child: Text('Ver os ${l.length} recados')),
                  const Spacer(),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
                    icon: const Icon(Icons.done),
                    label: const Text('Li'),
                    onPressed: () => marcarRecadoLido(r, _meuUid(), _quemSou()),
                  ),
                ]),
              ]),
            ),
          ),
        );
      },
    );
  }
}

// ---------- 12. Ponto ----------

class PontoPage extends StatefulWidget {
  const PontoPage({super.key});

  @override
  State<PontoPage> createState() => _PontoPageState();
}

class _PontoPageState extends State<PontoPage> {
  late String pessoa = _quemSou();
  late String mes = hojeIso().substring(0, 7);

  List<String> get _pessoas => {
        _quemSou(),
        if (!Db.ehCampo)
          for (final f in Db.registros('funcionarios'))
            if ((f['propriedade_id'] as num?)?.toInt() == Db.pid && txt(f['nome']).isNotEmpty && !ehPrestador(f)) txt(f['nome']),
        for (final r in doDiario('ponto')) txt(r['pessoa']),
      }.where((x) => x.isNotEmpty).toList();

  Future<void> _outraPessoa() async {
    final c = TextEditingController();
    final nome = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Marcar o ponto de quem?'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Usar')),
        ],
      ),
    );
    if (nome != null && nome.isNotEmpty) setState(() => pessoa = nome);
  }

  void _mudarMes(int delta) {
    final d = DateTime.parse('$mes-01');
    setState(() => mes = isoDe(DateTime(d.year, d.month + delta, 1)).substring(0, 7));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ponto dos funcionários'), actions: [
        IconButton(
          tooltip: 'Mandar o mês pelo WhatsApp',
          icon: const Icon(Icons.send),
          onPressed: () => _whats(textoPonto(mes) + (Db.ehCampo ? '' : resumoExtras(mes))),
        ),
        if (!Db.ehCampo && Db.podeGravar('config'))
          IconButton(tooltip: 'Jornada', icon: const Icon(Icons.more_time), onPressed: () => _abrir(context, formJornada())),
      ]),
      body: AoMudar<(Reg?, List<ResumoPonto>, List<Reg>)>(
        carregar: () async => (
          pontoAbertoAgora(pessoa),
          resumoPonto(mes),
          [for (final r in doDiario('ponto')) if (txt(r['data']).startsWith(mes)) r],
        ),
        builder: (c, d) {
          final (aberto, resumo, lista) = d;
          final extras = Db.ehCampo ? const <String, HorasDaPessoa>{} : horasExtras(mes);
          return ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              Expanded(child: escolha('Quem', pessoa, _pessoas, (v) => setState(() => pessoa = v ?? pessoa))),
              if (!Db.ehCampo) IconButton(tooltip: 'Outra pessoa', icon: const Icon(Icons.person_add_alt), onPressed: _outraPessoa),
            ]),
            gap,
            FilledButton.icon(
              key: const Key('bater-ponto'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(72),
                backgroundColor: aberto == null ? Cores.oliva : const Color(0xFF1565C0),
              ),
              icon: Icon(aberto == null ? Icons.login : Icons.logout, size: 30),
              label: Text(aberto == null ? 'CHEGUEI' : 'SAÍ (chegou às ${txt(aberto['entrada'])})'),
              onPressed: () async {
                final r = await baterPonto(pessoa, uid: pessoa == _quemSou() ? _meuUid() : null);
                if (context.mounted) avisar(context, r == 'entrada' ? 'Chegada de $pessoa marcada.' : 'Saída de $pessoa marcada.');
              },
            ),
            const SizedBox(height: 20),
            Row(children: [
              IconButton(onPressed: () => _mudarMes(-1), icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: Text('Mês ${mes.substring(5)}/${mes.substring(0, 4)}',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              IconButton(onPressed: () => _mudarMes(1), icon: const Icon(Icons.chevron_right)),
            ]),
            if (resumo.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nenhum ponto neste mês.')),
            for (final p in resumo)
              ListTile(
                leading: _icone(Icons.person_outline, const Color(0xFF1565C0)),
                title: Text(p.pessoa, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${p.dias.length} dia(s) · ${horasEMinutos(p.minutos)}${p.abertos > 0 ? ' · ${p.abertos} sem saída' : ''}'
                    '${textoExtras(extras[p.pessoa]).isEmpty ? '' : '\n${textoExtras(extras[p.pessoa])}'}'),
                onTap: textoExtras(extras[p.pessoa]).isEmpty
                    ? null
                    : () => showDialog<void>(
                          context: context,
                          builder: (d) => AlertDialog(
                            title: Text('Horas a mais de ${p.pessoa}'),
                            content: SingleChildScrollView(
                              child: Text([for (final e in (extras[p.pessoa]!.dias.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) '${br(e.key)}: ${horasEMinutos(e.value)}'].join('\n')),
                            ),
                            actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Fechar'))],
                          ),
                        ),
              ),
            if (extras.values.any((h) => h.extras > 0 || h.domingo > 0))
              nota('Conta o que passou de ${horasEMinutos(jornada().semana)} de segunda a sexta e de ${horasEMinutos(jornada().sabado)} no sábado. Não vê feriado nem folga combinada: confira com o contador antes de pagar.'),
            if (lista.isNotEmpty) const Secao('Marcações'),
            for (final r in lista)
              ListTile(
                dense: true,
                title: Text('${br(r['data'])} · ${txt(r['pessoa'])}'),
                subtitle: Text('Chegou ${txt(r['entrada'])}${txt(r['saida']).isEmpty ? ' · ainda não saiu' : ' · saiu ${txt(r['saida'])} (${horasEMinutos(minutosDoPonto(r))})'}'),
                trailing: Db.ehCampo && r['criado_por'] != _meuUid()
                    ? null
                    : IconButton(
                        tooltip: 'Apagar',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          if (await confirmar(context, 'Apagar esta marcação?', '', ok: 'Apagar', lixeira: true)) await apagarDoDiario(r);
                        },
                      ),
              ),
          ]);
        },
      ),
    );
  }
}

// ---------- 5. Manutenção ----------

class ManutencaoPage extends StatefulWidget {
  const ManutencaoPage({super.key});

  @override
  State<ManutencaoPage> createState() => _ManutencaoPageState();
}

class _ManutencaoPageState extends State<ManutencaoPage> {
  bool feitas = false;

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    return Scaffold(
      appBar: AppBar(title: const Text('Manutenção da fazenda')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('O que consertar'),
        onPressed: () => _abrir(context, const _ManutencaoForm()),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Para fazer')),
              ButtonSegment(value: true, label: Text('Feitas')),
            ],
            selected: {feitas},
            onSelectionChanged: (x) => setState(() => feitas = x.first),
          ),
        ),
        Expanded(
          child: AoMudar<List<Reg>>(
            carregar: () async => manutencoes(feitas: feitas),
            builder: (c, l) => l.isEmpty
                ? Vazio(feitas ? 'Nada feito ainda.' : 'Nada para consertar. Anote cerca caída, bebedouro vazando, porteira quebrada.',
                    icone: Icons.handyman_outlined)
                : ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 96), children: [
                    for (final r in l)
                      Card(
                        child: ListTile(
                          leading: _icone(Icons.handyman_outlined, manutencaoAtrasada(r, hoje) ? Cores.alerta : const Color(0xFF00838F)),
                          title: Text('${txt(r['item'])}${nomePiquete(r['piquete_id']).isEmpty ? '' : ' · ${nomePiquete(r['piquete_id'])}'}',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text([
                            txt(r['descricao']),
                            if (r['feito'] == true) 'Feito em ${br(r['feito_em'])}'
                            else if (txt(r['prazo']).isNotEmpty) '${manutencaoAtrasada(r, hoje) ? 'ATRASADO · ' : ''}Prazo ${br(r['prazo'])}',
                          ].where((x) => x.isNotEmpty).join('\n')),
                          trailing: Checkbox(
                            value: r['feito'] == true,
                            onChanged: (v) => marcarManutencao(r, v ?? false, data: hoje),
                          ),
                          onTap: () => _abrir(context, _ManutencaoForm(item: r)),
                        ),
                      ),
                  ]),
          ),
        ),
      ]),
    );
  }
}

class _ManutencaoForm extends StatefulWidget {
  const _ManutencaoForm({this.item});
  final Reg? item;

  @override
  State<_ManutencaoForm> createState() => _ManutencaoFormState();
}

class _ManutencaoFormState extends State<_ManutencaoForm> {
  late String? item = (widget.item?['item'] as String?) ?? 'Cerca';
  late int? piquete = (widget.item?['piquete_id'] as num?)?.toInt();
  late final descricao = TextEditingController(text: txt(widget.item?['descricao']));
  late String? data = (widget.item?['data'] as String?) ?? hojeIso();
  late String? prazo = widget.item?['prazo'] as String?;
  String? foto;
  bool fotoMudou = false;

  @override
  void initState() {
    super.initState();
    if (widget.item?['tem_foto'] == true) {
      Db.foto(widget.item!['id'] as int).then((f) {
        if (mounted && !fotoMudou) setState(() => foto = f);
      });
    }
  }

  @override
  void dispose() {
    descricao.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final id = await salvarNoDiario('manutencao', {
      'data': data ?? hojeIso(),
      'item': item,
      'piquete_id': piquete,
      'descricao': descricao.text.trim(),
      'prazo': prazo,
      'feito': widget.item?['feito'] == true,
      'tem_foto': foto != null,
    }, id: widget.item?['id'] as int?);
    if (fotoMudou) await Db.salvarFoto(id, foto);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(
      child: Scaffold(
        appBar: AppBar(title: const Text('Manutenção'), actions: [
          if (widget.item != null)
            IconButton(
              tooltip: 'Apagar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmar(context, 'Apagar?', '', ok: 'Apagar', lixeira: true) || !context.mounted) return;
                await apagarDoDiario(widget.item!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ]),
        bottomNavigationBar: BotaoSalvar(onPressed: _salvar),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          escolha('O que', item, itensManutencao, (v) => setState(() => item = v)),
          gap,
          escolhaId('Onde (pasto)', piquete, _piquetes(), (v) => setState(() => piquete = v), vazio: 'Fora dos pastos'),
          gap,
          TextField(
            controller: descricao,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'O que precisa fazer', suffixIcon: BotaoMicrofone(descricao)),
          ),
          gap,
          DateField(label: 'Visto em', value: data, onChanged: (v) => setState(() => data = v), obrigatorio: true),
          gap,
          DateField(label: 'Consertar até (lembrete)', value: prazo, onChanged: (v) => setState(() => prazo = v)),
          gap,
          if (foto != null)
            ClipRRect(borderRadius: BorderRadius.circular(10), child: SemEscurecer(child: Image.memory(base64Decode(foto!), height: 220, fit: BoxFit.cover))),
          OutlinedButton.icon(
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(foto == null ? 'Pôr foto' : 'Trocar foto'),
            onPressed: () async {
              final f = await tirarFoto(context);
              if (f != null) setState(() => (foto = f, fotoMudou = true));
            },
          ),
        ]),
      ),
    );
  }
}

// ---------- 7. Fotos do pasto ----------

class FotosPastoPage extends StatefulWidget {
  const FotosPastoPage({super.key});

  @override
  State<FotosPastoPage> createState() => _FotosPastoPageState();
}

class _FotosPastoPageState extends State<FotosPastoPage> {
  int? piquete;

  Future<void> _nova() async {
    if (piquete == null) {
      avisar(context, 'Escolha o pasto primeiro.');
      return;
    }
    final f = await tirarFoto(context);
    if (f == null || !mounted) return;
    final obs = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Foto do pasto'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: SemEscurecer(child: Image.memory(base64Decode(f), height: 160, fit: BoxFit.cover))),
          gap,
          TextField(controller: obs, decoration: const InputDecoration(labelText: 'Observação (opcional)', hintText: 'Ex.: capim com 30 cm')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Guardar')),
        ],
      ),
    );
    if (ok != true) return;
    final id = await salvarNoDiario('foto_pasto', {'data': hojeIso(), 'piquete_id': piquete, 'obs': nulo(obs.text), 'tem_foto': true});
    await Db.salvarFoto(id, f);
  }

  @override
  Widget build(BuildContext context) {
    final pastos = _piquetes();
    piquete ??= pastos.isEmpty ? null : pastos.first['id'] as int;
    return Scaffold(
      appBar: AppBar(title: const Text('Fotos do pasto')),
      floatingActionButton: piquete == null
          ? null
          : FloatingActionButton.extended(heroTag: null, icon: const Icon(Icons.photo_camera), label: const Text('Tirar foto'), onPressed: _nova),
      body: pastos.isEmpty
          ? const Vazio('Cadastre os pastos para guardar as fotos de cada um.', icone: Icons.grass)
          : AoMudar<List<Reg>>(
              carregar: () async => fotosDoPasto(piquete!),
              builder: (c, l) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
                escolhaId('Pasto', piquete, pastos, (v) => setState(() => piquete = v ?? piquete), vazio: 'Escolha'),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('Dica: tire sempre do mesmo lugar (a porteira, um mourão) para comparar o capim com o tempo.'),
                ),
                if (l.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Nenhuma foto deste pasto ainda.')),
                if (l.length >= 2) ...[
                  const Secao('Antes e agora'),
                  Row(children: [
                    for (final (r, rotulo) in [(l.last, 'Antes'), (l.first, 'Agora')])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(children: [
                            _FotoGuardada(r['id'] as int, altura: 150),
                            Text('$rotulo · ${br(r['data'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                  ]),
                  const Secao('Todas'),
                ],
                for (final r in l)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _FotoGuardada(r['id'] as int),
                        Row(children: [
                          Expanded(child: Text('${br(r['data'])}${txt(r['obs']).isEmpty ? '' : ' · ${txt(r['obs'])}'}')),
                          IconButton(
                            tooltip: 'Apagar',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              if (await confirmar(context, 'Apagar a foto?', '', ok: 'Apagar')) await apagarDoDiario(r);
                            },
                          ),
                        ]),
                      ]),
                    ),
                  ),
              ]),
            ),
    );
  }
}

// ---------- 3. Conferir o rebanho no pasto ----------

class ConferirRebanhoPage extends StatefulWidget {
  const ConferirRebanhoPage({super.key});

  @override
  State<ConferirRebanhoPage> createState() => _ConferirRebanhoPageState();
}

class _ConferirRebanhoPageState extends State<ConferirRebanhoPage> {
  int? piquete;
  final lidos = <Reg>[];
  final brinco = TextEditingController();
  final foco = FocusNode();
  String? aviso;

  @override
  void dispose() {
    brinco.dispose();
    foco.dispose();
    super.dispose();
  }

  void _ler(String t) {
    final texto = t.trim();
    if (texto.isEmpty) return;
    final a = Db.registros('animais').where((x) =>
        x['status'] == 'Ativo' &&
        (x['propriedade_id'] as num?)?.toInt() == Db.pid &&
        {Db.codigoBrinco(txt(x['brinco'])), if (txt(x['rfid']).isNotEmpty) Db.codigoBrinco(txt(x['rfid']))}.contains(Db.codigoBrinco(texto)));
    setState(() {
      if (a.isEmpty) {
        aviso = 'Brinco $texto não está no rebanho desta fazenda.';
      } else if (lidos.any((x) => x['id'] == a.first['id'])) {
        aviso = 'O $texto já foi contado.';
      } else {
        aviso = null;
        lidos.insert(0, a.first);
      }
      brinco.clear();
    });
    foco.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final pastos = _piquetes();
    final c = piquete == null ? null : Conferencia(esperadosNoPiquete(piquete!), lidos);
    return Scaffold(
      appBar: AppBar(title: const Text('Conferir o rebanho no pasto')),
      bottomNavigationBar: c == null || lidos.isEmpty
          ? null
          : BotaoSalvar(
              texto: 'Guardar a conferência',
              onPressed: () async {
                await salvarConferencia(piquete!, c);
                if (!context.mounted) return;
                avisar(context, 'Conferência guardada no Caderno.');
                Navigator.pop(context);
              },
            ),
      body: pastos.isEmpty
          ? const Vazio('Cadastre os pastos e ponha os animais neles para conferir.', icone: Icons.grass)
          : ListView(padding: const EdgeInsets.all(16), children: [
              escolhaId('Pasto', piquete, pastos, (v) => setState(() {
                    piquete = v;
                    lidos.clear();
                  }), vazio: 'Escolha o pasto'),
              if (c != null) ...[
                gap,
                TextField(
                  key: const Key('conferir-brinco'),
                  controller: brinco,
                  focusNode: foco,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: _ler,
                  decoration: InputDecoration(
                    labelText: 'Brinco ou chip (passe o bastão ou digite)',
                    suffixIcon: IconButton(icon: const Icon(Icons.check), onPressed: () => _ler(brinco.text)),
                  ),
                ),
                if (aviso != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(aviso!, style: const TextStyle(color: Cores.alerta))),
                gap,
                Row(children: [
                  Expanded(child: _numero('Deviam estar', c.esperados.length, Cores.azul)),
                  Expanded(child: _numero('Conferidos', c.conferidos, Cores.oliva)),
                  Expanded(child: _numero('Faltam', c.faltaram.length, Cores.alerta)),
                  Expanded(child: _numero('A mais', c.aMais.length, const Color(0xFFE65100))),
                ]),
                if (c.aMais.isNotEmpty) ...[
                  const Secao('Estão aqui, mas o app diz que são de outro pasto'),
                  for (final a in c.aMais)
                    ListTile(
                      dense: true,
                      title: Text('Brinco ${txt(a['brinco'])}'),
                      subtitle: Text(nomePiquete(a['piquete_id']).isEmpty ? 'Sem pasto no app' : 'No app: ${nomePiquete(a['piquete_id'])}'),
                      trailing: TextButton(
                        child: const Text('Pôr neste pasto'),
                        onPressed: () async {
                          await Db.moverParaPiquete([a], piquete!, hojeIso());
                          setState(() {});
                        },
                      ),
                    ),
                ],
                if (c.faltaram.isNotEmpty) ...[
                  Secao('Faltam (${c.faltaram.length})'),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final a in c.faltaram)
                      ActionChip(label: Text(txt(a['brinco'])), onPressed: () => _abrir(context, FichaAnimalPage(a['id'] as int))),
                  ]),
                ],
              ],
            ]),
    );
  }

  Widget _numero(String t, int n, Color cor) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(children: [
            Text('$n', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: cor)),
            Text(t, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
          ]),
        ),
      );
}

// ---------- 4. Sal e proteinado ----------

class SalCochoPage extends StatelessWidget {
  const SalCochoPage({super.key});

  Color _cor(String? s) => switch (s) { 'baixo' => const Color(0xFFE65100), 'alto' => Cores.alerta, 'ok' => Cores.sucesso, _ => Colors.black54 };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sal e proteinado por cabeça')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Pus no cocho'),
        onPressed: () => _abrir(context, const _SalForm()),
      ),
      body: AoMudar<(List<ConsumoCocho>, List<Reg>)>(
        carregar: () async => (ultimosConsumos(), doDiario('sal')),
        builder: (c, d) {
          final (consumos, lanc) = d;
          return ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 96), children: [
            const Padding(
              padding: EdgeInsets.all(4),
              child: Text('Anote cada vez que encher o cocho. Da segunda vez em diante o app mostra quantos gramas cada cabeça comeu por dia.'),
            ),
            if (consumos.isNotEmpty) const Secao('Último consumo de cada pasto'),
            for (final k in consumos)
              Card(
                child: ListTile(
                  leading: _icone(Icons.grain, _cor(k.situacao)),
                  title: Text('${nomePiquete(k.piqueteId)} · ${k.produto}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${k.gramas == null ? 'Sem gado no pasto' : '${k.gramas!.round()} g por cabeça por dia'}'
                      ' · ${k.cabecas} cab. · ${k.dias} dias'
                      '${faixasCocho[k.produto] == null ? '' : '\nFaixa comum: ${faixasCocho[k.produto]!.$1} a ${faixasCocho[k.produto]!.$2} g'}'),
                  trailing: Text(switch (k.situacao) { 'baixo' => 'BAIXO', 'alto' => 'ALTO', 'ok' => 'OK', _ => '' },
                      style: TextStyle(fontWeight: FontWeight.w900, color: _cor(k.situacao))),
                ),
              ),
            if (consumos.isNotEmpty)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('A faixa é uma referência geral. Siga o que diz a embalagem do produto ou o técnico.',
                    style: TextStyle(color: Colors.black54)),
              ),
            if (lanc.isNotEmpty) const Secao('Lançamentos'),
            for (final r in lanc)
              ListTile(
                dense: true,
                title: Text('${br(r['data'])} · ${nomePiquete(r['piquete_id'])} · ${txt(r['produto'])}'),
                subtitle: Text('${num1((r['kg'] as num?) ?? 0)} kg'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirmar(context, 'Apagar?', '', ok: 'Apagar', lixeira: true)) await apagarDoDiario(r);
                  },
                ),
              ),
          ]);
        },
      ),
    );
  }
}

class _SalForm extends StatefulWidget {
  const _SalForm();

  @override
  State<_SalForm> createState() => _SalFormState();
}

class _SalFormState extends State<_SalForm> {
  int? piquete;
  String? produto = faixasCocho.keys.first;
  String? data = hojeIso();
  final kg = TextEditingController();

  @override
  void dispose() {
    kg.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(
      child: Scaffold(
        appBar: AppBar(title: const Text('Pus no cocho')),
        bottomNavigationBar: BotaoSalvar(onPressed: () async {
          final v = lerNumero(kg.text);
          if (piquete == null || v == null || v <= 0) {
            avisar(context, 'Escolha o pasto e informe os quilos.');
            return;
          }
          await salvarNoDiario('sal', {'data': data ?? hojeIso(), 'piquete_id': piquete, 'produto': produto, 'kg': v});
          if (context.mounted) Navigator.pop(context);
        }),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          escolhaId('Pasto', piquete, _piquetes(), (v) => setState(() => piquete = v), vazio: 'Escolha'),
          gap,
          escolha('Produto', produto, faixasCocho.keys.toList(), (v) => setState(() => produto = v)),
          gap,
          TextField(
            controller: kg,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Quanto pôs', suffixText: 'kg', hintText: 'Ex.: 25 (um saco)'),
          ),
          gap,
          DateField(label: 'Data', value: data, onChanged: (v) => setState(() => data = v), obrigatorio: true, permitirFuturo: false),
        ]),
      ),
    );
  }
}

// ---------- 13. Bezerros enjeitados ----------

class EnjeitadosPage extends StatelessWidget {
  const EnjeitadosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bezerros enjeitados')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Marcar bezerro'),
        onPressed: () => _abrir(context, const _EnjeitadoForm()),
      ),
      body: AoMudar<List<Reg>>(
        carregar: () async => enjeitados(),
        builder: (c, l) => l.isEmpty
            ? Vazio('Bezerro órfão ou rejeitado pela mãe? Marque aqui quem está criando (vaca ama ou mamadeira) e acompanhe o peso.',
                icone: Icons.child_care, botao: 'Marcar bezerro', onBotao: () => _abrir(context, const _EnjeitadoForm()))
            : ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 96), children: [
                for (final a in l)
                  Builder(builder: (c) {
                    final p = pesoDoEnjeitado(a);
                    final ama = Db.registro('animais', a['ama_id']);
                    return Card(
                      child: ListTile(
                        leading: _icone(Icons.child_care, const Color(0xFFAD1457)),
                        title: Text('Brinco ${txt(a['brinco'])} · ${txt(a['criacao'])}${ama == null ? '' : ' (vaca ${txt(ama['brinco'])})'}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([
                          'Desde ${br(a['enjeitado_desde'])}',
                          if (p.atual != null) 'Peso: ${kg(p.atual)}',
                          if (p.gmd != null) 'Ganho: ${gmd(p.gmd!)}',
                          if (p.atual == null) 'Sem pesagem ainda',
                          if (txt(a['enjeitado_obs']).isNotEmpty) txt(a['enjeitado_obs']),
                        ].join(' · ')),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'ficha') _abrir(context, FichaAnimalPage(a['id'] as int));
                            if (v == 'editar') _abrir(context, _EnjeitadoForm(animal: a));
                            if (v == 'tirar') await desmarcarEnjeitado(a['id'] as int);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'ficha', child: Text('Abrir a ficha')),
                            PopupMenuItem(value: 'editar', child: Text('Mudar')),
                            PopupMenuItem(value: 'tirar', child: Text('Já está criado (tirar da lista)')),
                          ],
                        ),
                      ),
                    );
                  }),
              ]),
      ),
    );
  }
}

class _EnjeitadoForm extends StatefulWidget {
  const _EnjeitadoForm({this.animal});
  final Reg? animal;

  @override
  State<_EnjeitadoForm> createState() => _EnjeitadoFormState();
}

class _EnjeitadoFormState extends State<_EnjeitadoForm> {
  late Reg? bezerro = widget.animal;
  late Reg? ama = Db.registro('animais', widget.animal?['ama_id']);
  late String? criacao = (widget.animal?['criacao'] as String?) ?? criacoesEnjeitado.first;
  late String? desde = (widget.animal?['enjeitado_desde'] as String?) ?? hojeIso();
  late final obs = TextEditingController(text: txt(widget.animal?['enjeitado_obs']));

  @override
  void dispose() {
    obs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(
      child: Scaffold(
        appBar: AppBar(title: const Text('Bezerro enjeitado')),
        bottomNavigationBar: BotaoSalvar(onPressed: () async {
          if (bezerro == null) {
            avisar(context, 'Escolha o bezerro.');
            return;
          }
          await marcarEnjeitado(bezerro!['id'] as int,
              desde: desde ?? hojeIso(), criacao: criacao ?? 'Outra', amaId: ama?['id'] as int?, obs: nulo(obs.text));
          if (context.mounted) Navigator.pop(context);
        }),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          AnimalField(label: 'Bezerro', animal: bezerro, onChanged: (v) => setState(() => bezerro = v), enabled: widget.animal == null),
          gap,
          escolha('Quem está criando', criacao, criacoesEnjeitado, (v) => setState(() => criacao = v)),
          if (criacao == 'Vaca ama') ...[
            gap,
            AnimalField(label: 'Vaca ama', animal: ama, sexo: 'F', onChanged: (v) => setState(() => ama = v)),
          ],
          gap,
          DateField(label: 'Desde', value: desde, onChanged: (v) => setState(() => desde = v), obrigatorio: true, permitirFuturo: false),
          gap,
          TextField(controller: obs, textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Observação', hintText: 'Ex.: mãe morreu no parto; 2 litros de leite 3x ao dia')),
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('Pese o bezerro pela ficha ou pela pesagem: o ganho aparece na lista.'),
          ),
        ]),
      ),
    );
  }
}

// ---------- 10. Animais esquecidos ----------

class EsquecidosPage extends StatelessWidget {
  const EsquecidosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Animais esquecidos')),
      body: AoMudar<Esquecidos>(
        carregar: () async => animaisEsquecidos(),
        builder: (c, e) {
          if (e.total == 0) return const Vazio('Nenhum animal esquecido. Todos pesados, vacinados e com os dados em dia.', icone: Icons.verified);
          Widget grupo(String titulo, String explica, List<Reg> l, String Function(Reg) detalhe) => l.isEmpty
              ? const SizedBox.shrink()
              : Card(
                  child: ExpansionTile(
                    leading: CircleAvatar(backgroundColor: Cores.alerta, child: Text('${l.length}', style: const TextStyle(color: Colors.white))),
                    title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(explica),
                    children: [
                      for (final a in l.take(200))
                        ListTile(
                          dense: true,
                          title: Text('Brinco ${txt(a['brinco'])} · ${txt(a['categoria'])}'),
                          subtitle: Text(detalhe(a)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _abrir(context, FichaAnimalPage(a['id'] as int)),
                        ),
                    ],
                  ),
                );
          return ListView(padding: const EdgeInsets.all(12), children: [
            grupo('Sem pesar há 6 meses', 'Ou nunca pesados', e.semPesar,
                (a) => ultimaPesagemDe(a['id']) == null ? 'Nunca pesado' : 'Última pesagem: ${br(ultimaPesagemDe(a['id']))}'),
            grupo('Sem pasto', 'O app não sabe onde estão', e.semPasto, (a) => 'Ponha num pasto pela ficha ou em Mover'),
            grupo('Sem vacina ou remédio em 12 meses', 'Nenhum manejo de sanidade lançado', e.semVacina, (a) => 'Confira a ficha'),
            grupo('Com dados faltando', 'Sexo, nascimento, raça ou categoria', [for (final x in e.semDados) x.$1],
                (a) => 'Falta: ${e.semDados.firstWhere((x) => x.$1['id'] == a['id']).$2.join(', ')}'),
          ]);
        },
      ),
    );
  }
}

// ---------- 9. Este ano x ano passado ----------

class AnoAnoPage extends StatefulWidget {
  const AnoAnoPage({super.key});

  @override
  State<AnoAnoPage> createState() => _AnoAnoPageState();
}

class _AnoAnoPageState extends State<AnoAnoPage> {
  int ano = DateTime.now().year;

  String _valor(LinhaComparacao l, double v) =>
      l.dinheiro ? moeda(v.roundToDouble()).replaceAll(',00', '') : '${v == v.roundToDouble() ? v.round() : num1(v)} ${l.unidade}';

  @override
  Widget build(BuildContext context) {
    final corrente = ano == DateTime.now().year;
    return Scaffold(
      appBar: AppBar(title: const Text('Este ano x ano passado')),
      body: AoMudar<List<LinhaComparacao>>(
        carregar: () async => compararAnos(ano),
        builder: (c, l) => ListView(padding: const EdgeInsets.all(12), children: [
          Row(children: [
            IconButton(onPressed: () => setState(() => ano--), icon: const Icon(Icons.chevron_left)),
            Expanded(
              child: Text('$ano x ${ano - 1}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            ),
            IconButton(onPressed: corrente ? null : () => setState(() => ano++), icon: const Icon(Icons.chevron_right)),
          ]),
          if (corrente)
            Text('De 1º de janeiro até hoje, nos dois anos (para comparar igual).',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
          gap,
          Card(
            child: Table(
              columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(1.6), 2: FlexColumnWidth(1.6), 3: FlexColumnWidth(1.1)},
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: Color(0xFFE8F3EA)),
                  children: [
                    for (final t in ['', '$ano', '${ano - 1}', ''])
                      Padding(padding: const EdgeInsets.all(8), child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800))),
                  ],
                ),
                for (final x in l)
                  TableRow(children: [
                    Padding(padding: const EdgeInsets.all(8), child: Text(x.rotulo, style: const TextStyle(fontWeight: FontWeight.w600))),
                    Padding(padding: const EdgeInsets.all(8), child: Text(_valor(x, x.atual))),
                    Padding(padding: const EdgeInsets.all(8), child: Text(_valor(x, x.anterior), style: const TextStyle(color: Colors.black54))),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: x.variacao == null
                          ? const SizedBox.shrink()
                          : Builder(builder: (c) {
                              final cor = x.variacao! == 0
                                  ? Colors.black54
                                  : ((x.variacao! > 0) != x.menorMelhor ? Cores.sucesso : Cores.alerta);
                              return Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(x.variacao! >= 0 ? Icons.arrow_upward : Icons.arrow_downward, size: 16, color: cor),
                                Flexible(
                                  child: Text('${x.variacao!.abs().round()}%',
                                      style: TextStyle(fontWeight: FontWeight.w800, color: cor)),
                                ),
                              ]);
                            }),
                    ),
                  ]),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------- 19. Quanto o gado vale hoje ----------

class ValorGadoPage extends StatefulWidget {
  const ValorGadoPage({super.key});

  @override
  State<ValorGadoPage> createState() => _ValorGadoPageState();
}

class _ValorGadoPageState extends State<ValorGadoPage> {
  final preco = TextEditingController();
  String? fonte;

  @override
  void initState() {
    super.initState();
    // Vale a arroba lançada em Cotação da arroba; sem ela, a da B3.
    final minha = cotacoes().firstOrNull;
    if (minha != null && minha['valor'] is num) {
      preco.text = numeroBr((minha['valor'] as num).toDouble(), casas: 2);
      fonte = 'A sua cotação de ${br(minha['data'])}';
      return;
    }
    buscarCotacaoB3().then((c) {
      if (!mounted || c == null || preco.text.isNotEmpty) return;
      setState(() {
        preco.text = numeroBr(c.linhas.first.fechamento, casas: 2);
        fonte = 'Boi gordo ${c.fonte} em ${c.atualizado}';
      });
    });
  }

  @override
  void dispose() {
    preco.dispose();
    super.dispose();
  }

  static const _meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

  @override
  Widget build(BuildContext context) {
    final p = lerNumero(preco.text) ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Quanto o gado vale hoje')),
      body: AoMudar<(ValorRebanho, List<ValorRebanho>)>(
        carregar: () async => (valorDoRebanho(p), valorMesAMes(p)),
        builder: (c, d) {
          final (hoje, meses) = d;
          return ListView(padding: const EdgeInsets.all(16), children: [
            TextField(
              controller: preco,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: 'Preço da arroba', prefixText: r'R$ ', helperText: fonte ?? 'Digite o preço que você consegue hoje'),
            ),
            gap,
            Card(
              color: const Color(0xFFE8F3EA),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  const Text('Seu rebanho vale hoje', style: TextStyle(fontSize: 16)),
                  Text(moeda(hoje.valor), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Cores.olivaEscuro)),
                  Text('${hoje.cabecas} cabeças · ${num1(hoje.arrobas)} @ · ${kg(hoje.kg)}'),
                  if (hoje.cabecas > 0) Text('Média de ${moeda(hoje.valor / hoje.cabecas)} por cabeça'),
                ]),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Conta: peso vivo de cada animal (última pesagem; sem pesagem, o peso típico da categoria) ÷ 30 × o preço da arroba. '
                  'É uma estimativa; vaca e bezerro costumam valer menos por arroba que o boi gordo.',
                  style: TextStyle(color: Colors.black54)),
            ),
            const Secao('Mês a mês (com o preço de hoje)'),
            Barras({
              for (final m in meses)
                '${_meses[int.parse(m.data.substring(5, 7)) - 1]}/${m.data.substring(2, 4)}': (m.valor / 1000).roundToDouble(),
            }, sufixo: ' mil'),
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Mostra o crescimento do rebanho em peso e cabeças, sem a mudança do preço.', style: TextStyle(color: Colors.black54)),
            ),
          ]);
        },
      ),
    );
  }
}

// ---------- 15. Quantos cabem para comprar ----------

class QuantosCabemPage extends StatefulWidget {
  const QuantosCabemPage({super.key});

  @override
  State<QuantosCabemPage> createState() => _QuantosCabemPageState();
}

class _QuantosCabemPageState extends State<QuantosCabemPage> {
  final peso = TextEditingController(text: '250');
  final capacidade = TextEditingController(text: '1,0');
  final porFase = [for (final _ in fasesDeCompra) TextEditingController()];

  static const _coresFase = [Color(0xFF1565C0), Color(0xFFB45309), Color(0xFF6A1B9A)];

  /// Compra com várias fases: as cabeças de cada uma, o total em UA e se cabe.
  Widget _somarFases(List<FolgaPasto> pastos) {
    final c = CompraDeFases([for (final t in porFase) int.tryParse(t.text.trim()) ?? 0], folgaTotalUa(pastos));
    final cor = c.cabe ? Cores.sucesso : Cores.alerta;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Somar várias fases', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const Text('Quantas cabeças de cada uma você quer comprar?'),
          const SizedBox(height: 12),
          for (final (i, f) in fasesDeCompra.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(f.nome.replaceAll('/ ', '/'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _coresFase[i])),
                    Text('${f.arrobas}@ · ${pesoDaFase(f.arrobas)} kg', style: const TextStyle(color: Colors.black54)),
                  ]),
                ),
                SizedBox(
                  width: 130,
                  child: TextField(
                    key: Key('somar-fase-${f.arrobas}'),
                    controller: porFase[i],
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(hintText: '0', suffixText: 'cab.', isDense: true),
                  ),
                ),
              ]),
            ),
          if (c.cabecas > 0) ...[
            const Divider(),
            Text('${c.cabecas} ${c.cabecas == 1 ? 'cabeça' : 'cabeças'} = ${num1(c.ua)} UA',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            Text(c.cabe ? 'Cabe. Sobram ${num1(c.sobraUa.abs())} UA' : 'Não cabe. Passa ${num1(-c.sobraUa)} UA da capacidade',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cor)),
            if (c.aindaCabem(0) > 0)
              Text(
                'Ainda dá para pôr mais ${[
                  for (final (i, f) in fasesDeCompra.indexed)
                    if (c.aindaCabem(i) > 0) '${c.aindaCabem(i)} ${f.nome.replaceAll('/ ', '/').toLowerCase()}',
                ].join(' ou ')}.',
                textAlign: TextAlign.center,
              ),
          ],
        ]),
      ),
    );
  }

  /// Botão da fase: preenche o peso, que ainda pode ser ajustado.
  Widget _fase(int i, double pesoAtual) {
    final f = fasesDeCompra[i], kgFase = pesoDaFase(f.arrobas), escolhida = pesoAtual == kgFase;
    return FilledButton(
      key: Key('fase-compra-${f.arrobas}'),
      style: FilledButton.styleFrom(
        backgroundColor: escolhida ? _coresFase[i] : _coresFase[i].withValues(alpha: 0.14),
        foregroundColor: escolhida ? Colors.white : _coresFase[i],
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: () => setState(() => peso.text = '$kgFase'),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(f.nome, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        Text('${f.arrobas}@ · $kgFase kg', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
      ]),
    );
  }

  @override
  void dispose() {
    for (final c in [peso, capacidade, ...porFase]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cap = lerNumero(capacidade.text) ?? 1.0;
    final p = lerNumero(peso.text) ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Quantos cabem para comprar')),
      body: AoMudar<List<FolgaPasto>>(
        carregar: () async => folgaDosPastos(capacidade: cap),
        builder: (c, pastos) {
          final cabem = cabecasQueCabem(pastos, p);
          return ListView(padding: const EdgeInsets.all(16), children: [
            const Text('Fase do gado (média)', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var i = 0; i < fasesDeCompra.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _fase(i, p)),
                ],
              ]),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: peso,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Peso de cada um', suffixText: 'kg'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: capacidade,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Capacidade', suffixText: 'UA/ha'),
                ),
              ),
            ]),
            gap,
            Card(
              color: const Color(0xFFEDE7F6),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  const Text('Cabem mais, sem passar da capacidade', style: TextStyle(fontSize: 16)),
                  Text('$cabem cabeças', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Color(0xFF4527A0))),
                  Text('de ${p.round()} kg'),
                ]),
              ),
            ),
            _somarFases(pastos),
            if (pastos.any((x) => x.area == null))
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Pastos sem área ficam de fora: cadastre a área ou desenhe no mapa.', style: TextStyle(color: Cores.alerta)),
              ),
            const Secao('Cada pasto'),
            for (final x in pastos)
              ListTile(
                leading: _icone(Icons.grass, x.area == null ? Colors.grey : (x.folgaUa >= 0 ? Cores.sucesso : Cores.alerta)),
                title: Text(txt(x.piquete['nome']), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(x.area == null
                    ? 'Sem área'
                    : '${num1(x.uaAgora)} UA hoje de ${num1(x.uaCabe)} UA (${num1(x.capacidade)} UA/ha${x.capacidadePadrao ? ', a informada acima' : ''})'),
                trailing: x.area == null
                    ? null
                    : Text(x.folgaUa >= 0 ? '+${num1(x.folgaUa)} UA' : '${num1(x.folgaUa)} UA',
                        style: TextStyle(fontWeight: FontWeight.w800, color: x.folgaUa >= 0 ? Cores.sucesso : Cores.alerta)),
              ),
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('A capacidade acima vale para os pastos que não têm a capacidade cadastrada. '
                  '1 UA = 450 kg de peso vivo; 1@ = 30 kg de peso vivo. Na seca o pasto aguenta menos: use uma capacidade menor.',
                  style: TextStyle(color: Colors.black54)),
            ),
          ]);
        },
      ),
    );
  }
}

// ---------- 6. Seguros ----------

class SegurosPage extends StatelessWidget {
  const SegurosPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    return Scaffold(
      appBar: AppBar(title: const Text('Seguros')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Novo seguro'),
        onPressed: () => _abrir(context, const _SeguroForm()),
      ),
      body: AoMudar<List<Reg>>(
        carregar: () async => seguros(),
        builder: (c, l) => l.isEmpty
            ? Vazio('Guarde as apólices do gado, das máquinas e da sede. O app avisa 30 dias antes de vencer.',
                icone: Icons.verified_user_outlined, botao: 'Cadastrar seguro', onBotao: () => _abrir(context, const _SeguroForm()))
            : ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 96), children: [
                for (final s in l)
                  Builder(builder: (c) {
                    final d = diasParaVencer(s, hoje);
                    final cor = d == null ? Colors.grey : (d < 0 ? Cores.alerta : (d <= 30 ? const Color(0xFFE65100) : Cores.sucesso));
                    return Card(
                      child: ListTile(
                        leading: _icone(Icons.verified_user_outlined, cor),
                        title: Text('${txt(s['tipo'])}${txt(s['bem']).isEmpty ? '' : ' · ${txt(s['bem'])}'}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([
                          [txt(s['seguradora']), if (txt(s['apolice']).isNotEmpty) 'apólice ${txt(s['apolice'])}'].where((x) => x.isNotEmpty).join(' · '),
                          if (s['cobertura'] is num) 'Cobre ${moeda(s['cobertura'] as num)}',
                          if (d != null) d < 0 ? 'VENCIDO em ${br(s['fim'])}' : 'Vence em ${br(s['fim'])} ($d dias)',
                        ].where((x) => x.isNotEmpty).join('\n')),
                        onTap: () => _abrir(context, _SeguroForm(seguro: s)),
                      ),
                    );
                  }),
              ]),
      ),
    );
  }
}

class _SeguroForm extends StatefulWidget {
  const _SeguroForm({this.seguro});
  final Reg? seguro;

  @override
  State<_SeguroForm> createState() => _SeguroFormState();
}

class _SeguroFormState extends State<_SeguroForm> {
  late String? tipo = (widget.seguro?['tipo'] as String?) ?? tiposSeguro.first;
  late final seguradora = TextEditingController(text: txt(widget.seguro?['seguradora']));
  late final apolice = TextEditingController(text: txt(widget.seguro?['apolice']));
  late final bem = TextEditingController(text: txt(widget.seguro?['bem']));
  late final cobertura = TextEditingController(text: widget.seguro?['cobertura'] is num ? numeroBr((widget.seguro!['cobertura'] as num).toDouble(), casas: 2) : '');
  late final premio = TextEditingController(text: widget.seguro?['premio'] is num ? numeroBr((widget.seguro!['premio'] as num).toDouble(), casas: 2) : '');
  late final telefone = TextEditingController(text: txt(widget.seguro?['telefone']));
  late final obs = TextEditingController(text: txt(widget.seguro?['obs']));
  late String? inicio = widget.seguro?['inicio'] as String?;
  late String? fim = widget.seguro?['fim'] as String?;

  @override
  void dispose() {
    for (final c in [seguradora, apolice, bem, cobertura, premio, telefone, obs]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(
      child: Scaffold(
        appBar: AppBar(title: const Text('Seguro'), actions: [
          if (widget.seguro != null)
            IconButton(
              tooltip: 'Apagar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmar(context, 'Apagar o seguro?', '', ok: 'Apagar', lixeira: true) || !context.mounted) return;
                await Db.excluir('seguros', widget.seguro!['id'] as int);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ]),
        bottomNavigationBar: BotaoSalvar(onPressed: () async {
          if (fim == null) {
            avisar(context, 'Informe até quando vale o seguro.');
            return;
          }
          await salvarSeguro({
            'tipo': tipo,
            'seguradora': nulo(seguradora.text),
            'apolice': nulo(apolice.text),
            'bem': nulo(bem.text),
            'cobertura': lerNumero(cobertura.text),
            'premio': lerNumero(premio.text),
            'telefone': nulo(telefone.text),
            'obs': nulo(obs.text),
            'inicio': inicio,
            'fim': fim,
          }, id: widget.seguro?['id'] as int?);
          if (context.mounted) Navigator.pop(context);
        }),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          escolha('Seguro de', tipo, tiposSeguro, (v) => setState(() => tipo = v)),
          gap,
          campoTexto(bem, 'O que está segurado (ex.: trator, 120 vacas)'),
          gap,
          campoTexto(seguradora, 'Seguradora'),
          gap,
          campoTexto(apolice, 'Número da apólice'),
          gap,
          TextField(controller: cobertura, keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Valor coberto', prefixText: r'R$ ')),
          gap,
          TextField(controller: premio, keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Quanto paga pelo seguro (prêmio)', prefixText: r'R$ ')),
          gap,
          DateField(label: 'Começa em', value: inicio, onChanged: (v) => setState(() => inicio = v)),
          gap,
          DateField(label: 'Vale até', value: fim, onChanged: (v) => setState(() => fim = v), obrigatorio: true),
          gap,
          campoTexto(telefone, 'Telefone do corretor ou do sinistro'),
          gap,
          campoTexto(obs, 'Observação'),
        ]),
      ),
    );
  }
}

// ---------- 1. Fazenda de exemplo ----------

class FazendaExemploPage extends StatefulWidget {
  const FazendaExemploPage({super.key});

  @override
  State<FazendaExemploPage> createState() => _FazendaExemploPageState();
}

class _FazendaExemploPageState extends State<FazendaExemploPage> {
  bool trabalhando = false;

  @override
  Widget build(BuildContext context) {
    final existe = fazendaExemplo() != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Fazenda de exemplo')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Icon(Icons.science_outlined, size: 56, color: Color(0xFF5E35B1)),
        gap,
        const Text(
          'Cria uma fazenda separada, a "Fazenda Exemplo", com 3 pastos, 40 animais, pesagens, vacina, chuva, '
          'uma venda e anotações. Serve para testar tudo sem mexer na sua fazenda de verdade.\n\n'
          'Para voltar para a sua, troque a fazenda no topo do app. Quando terminar, apague a de exemplo aqui.',
          style: TextStyle(fontSize: 17),
        ),
        const SizedBox(height: 24),
        if (trabalhando) const Center(child: CircularProgressIndicator()),
        if (!trabalhando && !existe)
          FilledButton.icon(
            key: const Key('criar-exemplo'),
            icon: const Icon(Icons.add),
            label: const Text('Criar e abrir a fazenda de exemplo'),
            onPressed: () async {
              setState(() => trabalhando = true);
              await criarFazendaExemplo();
              if (!context.mounted) return;
              avisar(context, 'Pronto: você está na Fazenda Exemplo.');
              Navigator.popUntil(context, (r) => r.isFirst);
            },
          ),
        if (!trabalhando && existe) ...[
          FilledButton.icon(
            icon: const Icon(Icons.open_in_new),
            label: const Text('Abrir a fazenda de exemplo'),
            onPressed: () async {
              await criarFazendaExemplo();
              if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
            },
          ),
          gap,
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Cores.alerta, side: const BorderSide(color: Cores.alerta, width: 2)),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Apagar a fazenda de exemplo'),
            onPressed: () async {
              if (!await confirmar(context, 'Apagar a fazenda de exemplo?', 'Só ela é apagada. Sua fazenda continua igual.', ok: 'Apagar')) return;
              setState(() => trabalhando = true);
              await apagarFazendaExemplo();
              if (!context.mounted) return;
              avisar(context, 'Fazenda de exemplo apagada.');
              Navigator.pop(context);
            },
          ),
        ],
      ]),
    );
  }
}

/// Manda a ficha do animal pelo WhatsApp (texto com pesos, vacinas e pais).
Future<void> mandarFichaPeloWhats(Reg animal) =>
    _whats(textoFichaAnimal(animal, fazenda: txt(Db.registro('propriedades', Db.pid)?['nome'])));
