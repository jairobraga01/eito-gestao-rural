import 'package:eito_gestao_rural/dados/formular_racao.dart' show TipoRacao;
import 'package:eito_gestao_rural/dados/racoes_mercado.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart' show salvarConta;
import 'package:eito_gestao_rural/dados/funcionarios.dart' show salvarFuncionario;
import 'package:eito_gestao_rural/tema.dart';
import 'package:eito_gestao_rural/telas/agendas_extras.dart' as p1;
import 'package:eito_gestao_rural/telas/ajuda.dart' as p2;
import 'package:eito_gestao_rural/telas/analises_ia.dart' as p3;
import 'package:eito_gestao_rural/telas/andrologico.dart' as p4;
import 'package:eito_gestao_rural/telas/animais.dart' as p5;
import 'package:eito_gestao_rural/telas/aparte.dart' as p6;
import 'package:eito_gestao_rural/telas/assistente.dart' as p7;
import 'package:eito_gestao_rural/telas/atalhos_app.dart' as p8;
import 'package:eito_gestao_rural/telas/backup.dart' as p10;
import 'package:eito_gestao_rural/telas/balanco_rebanho.dart' as p11;
import 'package:eito_gestao_rural/telas/batidas.dart' as p12;
import 'package:eito_gestao_rural/telas/caixa.dart' as p13;
import 'package:eito_gestao_rural/telas/calendario_sanitario.dart' as p14;
import 'package:eito_gestao_rural/telas/carbono.dart' as p15;
import 'package:eito_gestao_rural/telas/chuva.dart' as p16;
import 'package:eito_gestao_rural/telas/clima.dart' as p17;
import 'package:eito_gestao_rural/telas/comercial.dart' as p18;
import 'package:eito_gestao_rural/telas/concepcao.dart' as p19;
import 'package:eito_gestao_rural/telas/confinamento.dart' as p20;
import 'package:eito_gestao_rural/telas/confinamento_extras.dart' as p20c;
import 'package:eito_gestao_rural/telas/simulacao_confinamento.dart' as p20b;
import 'package:eito_gestao_rural/telas/contagem_gado.dart' as p21;
import 'package:eito_gestao_rural/telas/contas_extras.dart' as p22;
import 'package:eito_gestao_rural/telas/contatos.dart' as p23;
import 'package:eito_gestao_rural/telas/contratos.dart' as p24;
import 'package:eito_gestao_rural/telas/cotacao_arroba.dart' as p25;
import 'package:eito_gestao_rural/telas/cria.dart' as p26;
import 'package:eito_gestao_rural/telas/criador.dart' as p27;
import 'package:eito_gestao_rural/telas/custos.dart' as p28;
import 'package:eito_gestao_rural/telas/dia_a_dia.dart' as p29;
import 'package:eito_gestao_rural/telas/dieta.dart' as p30;
import 'package:eito_gestao_rural/telas/dividas.dart' as p31;
import 'package:eito_gestao_rural/telas/dossie_credito.dart' as p32;
import 'package:eito_gestao_rural/telas/dossie_origem.dart' as p33;
import 'package:eito_gestao_rural/telas/entradas.dart' as p34;
import 'package:eito_gestao_rural/telas/equipe.dart' as p35;
import 'package:eito_gestao_rural/telas/escolher_vacas.dart' as p36;
import 'package:eito_gestao_rural/telas/estacao_monta.dart' as p37;
import 'package:eito_gestao_rural/telas/capim.dart' as n1;
import 'package:eito_gestao_rural/telas/tarefa_mensagem.dart' as n2;
import 'package:eito_gestao_rural/telas/estoque.dart' as p38;
import 'package:eito_gestao_rural/telas/extrato.dart' as p39;
import 'package:eito_gestao_rural/telas/fila_do_dia.dart' as p40;
import 'package:eito_gestao_rural/telas/financeiro.dart' as p41;
import 'package:eito_gestao_rural/telas/fiscal.dart' as p42;
import 'package:eito_gestao_rural/telas/forragem.dart' as p43;
import 'package:eito_gestao_rural/telas/folha.dart' as p44b;
import 'package:eito_gestao_rural/telas/funcionarios.dart' as p44;
import 'package:eito_gestao_rural/telas/genetica.dart' as p45;
import 'package:eito_gestao_rural/telas/guia.dart' as p46;
import 'package:eito_gestao_rural/telas/importar_animais.dart' as p47;
import 'package:eito_gestao_rural/telas/importar_historico.dart' as p48;
import 'package:eito_gestao_rural/telas/importar_iatf.dart' as p49;
import 'package:eito_gestao_rural/telas/importar_kml.dart' as p50;
import 'package:eito_gestao_rural/telas/imposto_renda.dart' as p51;
import 'package:eito_gestao_rural/telas/indicacoes.dart' as p52;
import 'package:eito_gestao_rural/telas/indicadores.dart' as p53;
import 'package:eito_gestao_rural/telas/lancamento_voz.dart' as p55;
import 'package:eito_gestao_rural/telas/itr.dart' as itr;
import 'package:eito_gestao_rural/telas/lancar_documento.dart' as p56;
import 'package:eito_gestao_rural/telas/lancar_whatsapp.dart' as p57;
import 'package:eito_gestao_rural/telas/lixeira.dart' as p58;
import 'package:eito_gestao_rural/telas/lotes.dart' as p59;
import 'package:eito_gestao_rural/telas/mapa.dart' as p60;
import 'package:eito_gestao_rural/telas/maquinas.dart' as p61;
import 'package:eito_gestao_rural/telas/menu_extras.dart' as p62;
import 'package:eito_gestao_rural/telas/metas.dart' as p63;
import 'package:eito_gestao_rural/telas/mover.dart' as p64;
import 'package:eito_gestao_rural/telas/nota_compra.dart' as p65;
import 'package:eito_gestao_rural/telas/pagamentos_conferir.dart' as p66;
import 'package:eito_gestao_rural/telas/painel_gado.dart' as p67;
import 'package:eito_gestao_rural/telas/painel_indicadores.dart' as p68;
import 'package:eito_gestao_rural/telas/pastejo.dart' as p69;
import 'package:eito_gestao_rural/telas/patrimonio.dart' as p70;
import 'package:eito_gestao_rural/telas/pesagem_avulsa.dart' as p71;
import 'package:eito_gestao_rural/telas/peso_fita.dart' as p72;
import 'package:eito_gestao_rural/telas/piquetes.dart' as p73;
import 'package:eito_gestao_rural/telas/planilhas_iatf.dart' as p74;
import 'package:eito_gestao_rural/telas/pnib.dart' as p75;
import 'package:eito_gestao_rural/telas/producao_leite.dart' as p76;
import 'package:eito_gestao_rural/telas/projecao_abate.dart' as p77;
import 'package:eito_gestao_rural/telas/propriedades.dart' as p78;
import 'package:eito_gestao_rural/telas/formular_racao.dart' as pfr;
import 'package:eito_gestao_rural/telas/proteinado.dart' as p79;
import 'package:eito_gestao_rural/telas/protocolos.dart' as p80;
import 'package:eito_gestao_rural/telas/ranking_matrizes.dart' as p81;
import 'package:eito_gestao_rural/telas/reforma_2027.dart' as p82;
import 'package:eito_gestao_rural/telas/reforma_tributaria.dart' as p83;
import 'package:eito_gestao_rural/telas/relatorio_financeiro.dart' as p84;
import 'package:eito_gestao_rural/telas/relatorios.dart' as p85;
import 'package:eito_gestao_rural/telas/reproducao.dart' as p86;
import 'package:eito_gestao_rural/telas/resultado.dart' as p87;
import 'package:eito_gestao_rural/telas/resumo_semanal.dart' as p88;
import 'package:eito_gestao_rural/telas/romaneio.dart' as p89;
import 'package:eito_gestao_rural/telas/sanidade.dart' as p90;
import 'package:eito_gestao_rural/telas/sanidade_oficial.dart' as p91;
import 'package:eito_gestao_rural/telas/semens.dart' as p92;
import 'package:eito_gestao_rural/telas/simulador.dart' as p93;
import 'package:eito_gestao_rural/telas/troca.dart' as p94;
import 'package:eito_gestao_rural/telas/vacas_problema.dart' as p95;
import 'package:eito_gestao_rural/telas/vendas.dart' as p96;
import 'package:eito_gestao_rural/telas/vender_esperar.dart' as p97;
import 'package:eito_gestao_rural/telas/vitrine.dart' as p98;
import 'package:eito_gestao_rural/telas/visita_vet.dart' as pvv;
import 'package:eito_gestao_rural/telas/ferias.dart' as o_ferias;
import 'package:eito_gestao_rural/telas/enfermaria.dart' as o_enfermaria;
import 'package:eito_gestao_rural/telas/vendedores_gado.dart' as o_vendedores_gado;
import 'package:eito_gestao_rural/telas/tropa.dart' as o_tropa;
import 'package:eito_gestao_rural/telas/tanque_diesel.dart' as o_tanque_diesel;
import 'package:eito_gestao_rural/telas/ronda.dart' as o_ronda;
import 'package:eito_gestao_rural/telas/retrospectiva.dart' as o_retrospectiva;
import 'package:eito_gestao_rural/telas/socorro.dart' as o_socorro;
import 'package:eito_gestao_rural/telas/dose_peso.dart' as o_dose_peso;
import 'package:eito_gestao_rural/telas/vermifugo.dart' as o_vermifugo;
import 'package:eito_gestao_rural/telas/gado_furtado.dart' as o_gado_furtado;
import 'package:eito_gestao_rural/telas/agua_pasto.dart' as o_agua_pasto;
import 'package:eito_gestao_rural/telas/epi.dart' as o_epi;
import 'package:eito_gestao_rural/telas/cadernos.dart' as o_cadernos;
import 'package:eito_gestao_rural/telas/herbicida.dart' as o_herbicida;
import 'package:eito_gestao_rural/telas/ganho_pasto.dart' as o_ganho_pasto;
import 'package:eito_gestao_rural/telas/passagem_servico.dart' as o_passagem_servico;
import 'package:eito_gestao_rural/telas/volumoso.dart' as p99;
import 'package:eito_gestao_rural/util/util.dart' show hojeIso;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'rede_falsa.dart';

// Abre cada tela que não pede dados para abrir, vazia e com lançamentos, e
// confere que ela não quebra. Ficam fora as que precisam do Firebase ligado.
final telas = <String, Widget Function()>{
  'SocorroPage': () => const o_socorro.SocorroPage(),
  'DosePesoPage': () => const o_dose_peso.DosePesoPage(),
  'VermifugoPage': () => const o_vermifugo.VermifugoPage(),
  'GadoFurtadoPage': () => const o_gado_furtado.GadoFurtadoPage(),
  'FurtoFormPage': () => const o_gado_furtado.FurtoFormPage(),
  'AguaPastoPage': () => const o_agua_pasto.AguaPastoPage(),
  'EpiPage': () => const o_epi.EpiPage(),
  'EpiFormPage': () => const o_epi.EpiFormPage(),
  'ListaCidadePage': () => const o_cadernos.ListaCidadePage(),
  'FerramentasPage': () => const o_cadernos.FerramentasPage(),
  'GeladeiraPage': () => const o_cadernos.GeladeiraPage(),
  'EmbalagensPage': () => const o_cadernos.EmbalagensPage(),
  'AceiroPage': () => const o_cadernos.AceiroPage(),
  'LuzPage': () => const o_cadernos.LuzPage(),
  'PastoHerbicidaPage': () => const o_herbicida.PastoHerbicidaPage(),
  'GanhoPastoPage': () => const o_ganho_pasto.GanhoPastoPage(),
  'PassagemServicoPage': () => const o_passagem_servico.PassagemServicoPage(),
  'FeriasPage': () => const o_ferias.FeriasPage(),
  'EnfermariaPage': () => const o_enfermaria.EnfermariaPage(),
  'TratamentoFormPage': () => const o_enfermaria.TratamentoFormPage(),
  'VendedoresGadoPage': () => const o_vendedores_gado.VendedoresGadoPage(),
  'TropaPage': () => const o_tropa.TropaPage(),
  'CavaloFormPage': () => const o_tropa.CavaloFormPage(),
  'CuidadoFormPage': () => const o_tropa.CuidadoFormPage(),
  'TanqueDieselPage': () => const o_tanque_diesel.TanqueDieselPage(),
  'RondaPage': () => const o_ronda.RondaPage(),
  'RetrospectivaPage': () => const o_retrospectiva.RetrospectivaPage(),
  'VisitaVetPage': () => const pvv.VisitaVetPage(),
  'VisitaVetFormPage': () => const pvv.VisitaVetFormPage(),
  'CapimPage': () => const n1.CapimPage(),
  'TarefaMensagemPage': () => const n2.TarefaMensagemPage(),
  'SimuladorItrPage': () => const itr.SimuladorItrPage(),
  'FunruralFolhaPage': () => const p1.FunruralFolhaPage(),
  'PastaIrPage': () => const p1.PastaIrPage(),
  'AjudaPage': () => const p2.AjudaPage(),
  'CompararEstacoesPage': () => const p3.CompararEstacoesPage(),
  'PartosBezerrosPage': () => const p3.PartosBezerrosPage(),
  'TourosIaPage': () => const p3.TourosIaPage(),
  'SimuladorIatfPage': () => const p3.SimuladorIatfPage(),
  'AndrologicoPage': () => const p4.AndrologicoPage(),
  'AnimaisPage': () => const p5.AnimaisPage(),
  'AnimalFormPage': () => const p5.AnimalFormPage(),
  'NascimentosPage': () => const p5.NascimentosPage(),
  'NascimentoFormPage': () => const p5.NascimentoFormPage(),
  'ApartePage': () => const p6.ApartePage(),
  'AparteCurralPage': () => const p6.AparteCurralPage(),
  'AssistentePage': () => const p7.AssistentePage(),
  'EscolherAtalhosPage': () => const p8.EscolherAtalhosPage(),
  'BackupPage': () => const p10.BackupPage(),
  'BalancoRebanhoPage': () => const p11.BalancoRebanhoPage(),
  'GerarBatidaPage': () => const p12.GerarBatidaPage(),
  'BatidasPage': () => const p12.BatidasPage(),
  'FluxoCaixaMensalPage': () => const p13.FluxoCaixaMensalPage(),
  'FazendasLadoPage': () => const p13.FazendasLadoPage(),
  'EntreFazendasPage': () => const p13.EntreFazendasPage(),
  'ConferirBancoPage': () => const p13.ConferirBancoPage(),
  'AnaliseDespesasPage': () => const p13.AnaliseDespesasPage(),
  'QuemMeDevePage': () => const p13.QuemMeDevePage(),
  'ContasFixasPage': () => const p13.ContasFixasPage(),
  'FuncionariosContaPage': () => const p13.FuncionariosContaPage(),
  'DespesasSemNotaPage': () => const p13.DespesasSemNotaPage(),
  'EtiquetasPage': () => const p13.EtiquetasPage(),
  'NotasEmLotePage': () => const p13.NotasEmLotePage(),
  'RelatoriosCaixaPage': () => const p13.RelatoriosCaixaPage(),
  'CalendarioSanitarioPage': () => const p14.CalendarioSanitarioPage(),
  'CarbonoPage': () => const p15.CarbonoPage(),
  'ChuvaPage': () => const p16.ChuvaPage(),
  'ClimaPage': () => const p17.ClimaPage(),
  'ComercialPage': () => const p18.ComercialPage(),
  'EmbarquePage': () => const p18.EmbarquePage(),
  'EscalasPage': () => const p18.EscalasPage(),
  'EscalaFormPage': () => const p18.EscalaFormPage(),
  'TravasPage': () => const p18.TravasPage(),
  'TravaFormPage': () => const p18.TravaFormPage(),
  'SimularVendaPage': () => const p18.SimularVendaPage(),
  'LotacaoPage': () => const p18.LotacaoPage(),
  'FrigorificosPage': () => const p18.FrigorificosPage(),
  'ReposicaoPage': () => const p18.ReposicaoPage(),
  'HabilitacoesPage': () => const p18.HabilitacoesPage(),
  'GtasPage': () => const p18.GtasPage(),
  'ConcepcaoPage': () => const p19.ConcepcaoPage(),
  'ConfinamentoPage': () => const p20.ConfinamentoPage(),
  'SimularConfinamentoPage': () => const p20b.SimularConfinamentoPage(),
  'SimulacoesConfinamentoPage': () => const p20b.SimulacoesConfinamentoPage(),
  'RacaoAteSaidaPage': () => const p20c.RacaoAteSaidaPage(),
  'CompararCiclosPage': () => const p20c.CompararCiclosPage(),
  'CicloFormPage': () => const p20.CicloFormPage(),
  'LeituraCochoPage': () => const p20.LeituraCochoPage(),
  'ContadorPorteiraPage': () => const p21.ContadorPorteiraPage(),
  'ContagemFotoPage': () => const p21.ContagemFotoPage(),
  'ContagemVideoPage': () => const p21.ContagemVideoPage(),
  'LancarVariasPage': () => const p22.LancarVariasPage(),
  'CalendarioContasPage': () => const p22.CalendarioContasPage(),
  'FaturasPage': () => const p22.FaturasPage(),
  'SaldosPage': () => const p22.SaldosPage(),
  'OrcamentoPage': () => const p22.OrcamentoPage(),
  'AtividadesPage': () => const p22.AtividadesPage(),
  'AjustesContasPage': () => const p22.AjustesContasPage(),
  'AprovarContasPage': () => const p22.AprovarContasPage(),
  'ContatosPage': () => const p23.ContatosPage(),
  'ContatoFormPage': () => const p23.ContatoFormPage(),
  'ContratosPage': () => const p24.ContratosPage(),
  'ContratoFormPage': () => const p24.ContratoFormPage(),
  'CotacaoArrobaPage': () => const p25.CotacaoArrobaPage(),
  'ModoMaternidadePage': () => const p26.ModoMaternidadePage(),
  'OcorrenciaMaternidadePage': () => const p26.OcorrenciaMaternidadePage(),
  'AbortoPage': () => const p26.AbortoPage(),
  'ConfigCriaPage': () => const p26.ConfigCriaPage(),
  'PrevisaoDesmamaPage': () => const p26.PrevisaoDesmamaPage(),
  'PainelCriaPage': () => const p26.PainelCriaPage(),
  'CriadorPage': () => const p27.CriadorPage(),
  'CustosPage': () => const p28.CustosPage(),
  'CustoFormPage': () => const p28.CustoFormPage(),
  'DiaADiaPage': () => const p29.DiaADiaPage(),
  'CadernoPage': () => const p29.CadernoPage(),
  'RecadosPage': () => const p29.RecadosPage(),
  'PontoPage': () => const p29.PontoPage(),
  'ManutencaoPage': () => const p29.ManutencaoPage(),
  'FotosPastoPage': () => const p29.FotosPastoPage(),
  'ConferirRebanhoPage': () => const p29.ConferirRebanhoPage(),
  'SalCochoPage': () => const p29.SalCochoPage(),
  'EnjeitadosPage': () => const p29.EnjeitadosPage(),
  'EsquecidosPage': () => const p29.EsquecidosPage(),
  'AnoAnoPage': () => const p29.AnoAnoPage(),
  'ValorGadoPage': () => const p29.ValorGadoPage(),
  'QuantosCabemPage': () => const p29.QuantosCabemPage(),
  'SegurosPage': () => const p29.SegurosPage(),
  'FazendaExemploPage': () => const p29.FazendaExemploPage(),
  'DietaPage': () => const p30.DietaPage(),
  'DietaFormPage': () => const p30.DietaFormPage(),
  'DividasPage': () => const p31.DividasPage(),
  'DividaFormPage': () => const p31.DividaFormPage(),
  'DossieCreditoPage': () => const p32.DossieCreditoPage(),
  'DossieOrigemPage': () => const p33.DossieOrigemPage(),
  'EntradasPage': () => const p34.EntradasPage(),
  'EntradaFormPage': () => const p34.EntradaFormPage(),
  'TarefasPage': () => const p35.TarefasPage(),
  'HistoricoPage': () => const p35.HistoricoPage(),
  'EscolherVacasPage': () => const p36.EscolherVacasPage(),
  'EstacoesPage': () => const p37.EstacoesPage(),
  'EstacaoFormPage': () => const p37.EstacaoFormPage(),
  'EstoquePage': () => const p38.EstoquePage(),
  'MovimentosEstoquePage': () => const p38.MovimentosEstoquePage(),
  'CadastroProdutosPage': () => const p38.CadastroProdutosPage(),
  'InsumoFormPage': () => const p38.InsumoFormPage(),
  'ExtratoPage': () => const p39.ExtratoPage(),
  'FilaDoDiaPage': () => const p40.FilaDoDiaPage(),
  'ResumoContasPage': () => const p41.ResumoContasPage(),
  'ContasPage': () => const p41.ContasPage(),
  'ContaFormPage': () => const p41.ContaFormPage(),
  'ExportacoesPage': () => const p41.ExportacoesPage(),
  'GtaPage': () => const p41.GtaPage(),
  'DadosLcdprPage': () => const p41.DadosLcdprPage(),
  'FiscalPage': () => const p42.FiscalPage(),
  'AgendaSanitariaPage': () => const p42.AgendaSanitariaPage(),
  'NormasPage': () => const p42.NormasPage(),
  'ForragemPage': () => const p43.ForragemPage(),
  'FuncionariosPage': () => const p44.FuncionariosPage(),
  'FolhaMesPage': () => const p44b.FolhaMesPage(),
  'PrestadoresPage': () => const p44.PrestadoresPage(),
  'FuncionarioFormPage': () => const p44.FuncionarioFormPage(),
  'GeneticaPage': () => const p45.GeneticaPage(),
  'GuiaPage': () => const p46.GuiaPage(),
  'ImportarAnimaisPage': () => const p47.ImportarAnimaisPage(),
  'ImportarHistoricoPage': () => const p48.ImportarHistoricoPage(),
  'ImportarIatfPage': () => const p49.ImportarIatfPage(),
  'ImportarKmlPage': () => const p50.ImportarKmlPage(),
  'ImpostoRendaPage': () => const p51.ImpostoRendaPage(),
  'IndicacoesPage': () => const p52.IndicacoesPage(),
  'DeclaracaoRebanhoPage': () => const p53.DeclaracaoRebanhoPage(),
  'IndicadoresCriaPage': () => const p53.IndicadoresCriaPage(),
  'LancamentoVozPage': () => const p55.LancamentoVozPage(),
  'LancarDocumentoPage': () => const p56.LancarDocumentoPage(),
  'LancarWhatsAppPage': () => const p57.LancarWhatsAppPage(),
  'LixeiraPage': () => const p58.LixeiraPage(),
  'LotesPage': () => const p59.LotesPage(),
  'LoteFormPage': () => const p59.LoteFormPage(),
  'MapaPage': () => const p60.MapaPage(),
  'OcorrenciasPage': () => const p60.OcorrenciasPage(),
  'OcorrenciaFormPage': () => const p60.OcorrenciaFormPage(),
  'PontosPage': () => const p60.PontosPage(),
  'PontoFormPage': () => const p60.PontoFormPage(),
  'RodizioPage': () => const p60.RodizioPage(),
  'ContagemPage': () => const p60.ContagemPage(),
  'MaquinasPage': () => const p61.MaquinasPage(),
  'MaquinaFormPage': () => const p61.MaquinaFormPage(),
  'OrganizarMenuPage': () => const p62.OrganizarMenuPage(),
  'MetasPage': () => const p63.MetasPage(),
  'MudarPastoPage': () => const p64.MudarPastoPage(),
  'NotaCompraPage': () => const p65.NotaCompraPage(),
  'ConferirPagamentosPage': () => const p66.ConferirPagamentosPage(),
  'PainelGadoPage': () => const p67.PainelGadoPage(),
  'PainelIndicadoresPage': () => const p68.PainelIndicadoresPage(),
  'PastejoPage': () => const p69.PastejoPage(),
  'PatrimonioPage': () => const p70.PatrimonioPage(),
  'PesagemAvulsaPage': () => const p71.PesagemAvulsaPage(),
  'PesoFitaPage': () => const p72.PesoFitaPage(),
  'PiquetesPage': () => const p73.PiquetesPage(),
  'PiqueteFormPage': () => const p73.PiqueteFormPage(),
  'PastagemPage': () => const p73.PastagemPage(),
  'PastagemFormPage': () => const p73.PastagemFormPage(),
  'PlanilhasIatfPage': () => const p74.PlanilhasIatfPage(),
  'PnibPage': () => const p75.PnibPage(),
  'VincularPnibPage': () => const p75.VincularPnibPage(),
  'ProducaoLeitePage': () => const p76.ProducaoLeitePage(),
  'OrdenhaPage': () => const p76.OrdenhaPage(),
  'ProjecaoAbatePage': () => const p77.ProjecaoAbatePage(),
  'PropriedadesPage': () => const p78.PropriedadesPage(),
  'PropriedadeFormPage': () => const p78.PropriedadeFormPage(),
  for (final t in TipoRacao.values) 'TiposRacaoPage ${t.name}': () => pfr.TiposRacaoPage(tipo: t),
  for (final e in racoesMercado.entries)
    for (final m in e.value)
      'FormularRacaoPage ${e.key.name} ${m.nome}': () => pfr.FormularRacaoPage(tipo: e.key, mercado: m),
  for (final t in [TipoRacao.corte, TipoRacao.leite])
    'FormularRacaoPage ${t.name} dieta total': () => pfr.FormularRacaoPage(tipo: t, dietaTotal: true),
  'FormularRacaoPage corte': () => const pfr.FormularRacaoPage(tipo: TipoRacao.corte),
  'FormularRacaoPage recria': () => const pfr.FormularRacaoPage(tipo: TipoRacao.recria),
  'FormularRacaoPage leite': () => const pfr.FormularRacaoPage(tipo: TipoRacao.leite),
  'FormularRacaoPage creep': () => const pfr.FormularRacaoPage(tipo: TipoRacao.creep),
  'ProteinadoPage': () => const p79.ProteinadoPage(),
  'FormulaPage': () => const p79.FormulaPage(),
  'ProtocolosPage': () => const p80.ProtocolosPage(),
  'ProtocoloFormPage': () => const p80.ProtocoloFormPage(),
  'RankingMatrizesPage': () => const p81.RankingMatrizesPage(),
  'Reforma2027Page': () => const p82.Reforma2027Page(),
  'SimularVenda2027Page': () => const p82.SimularVenda2027Page(),
  'LimiteReceitaPage': () => const p82.LimiteReceitaPage(),
  'ConferirVendasPage': () => const p82.ConferirVendasPage(),
  'DeclaracaoCompradorPage': () => const p82.DeclaracaoCompradorPage(),
  'ContratosTributosPage': () => const p82.ContratosTributosPage(),
  'PrecoMinimoPage': () => const p82.PrecoMinimoPage(),
  'Cenarios2027Page': () => const p82.Cenarios2027Page(),
  'PrecosCompradoresPage': () => const p82.PrecosCompradoresPage(),
  'DecisoesFiscaisPage': () => const p82.DecisoesFiscaisPage(),
  'PerguntasContadorPage': () => const p82.PerguntasContadorPage(),
  'FechamentoAnoPage': () => const p82.FechamentoAnoPage(),
  'CartasProntasPage': () => const p82.CartasProntasPage(),
  'Aliquotas2027Page': () => const p82.Aliquotas2027Page(),
  'Regras2027Page': () => const p82.Regras2027Page(),
  'ReformaTributariaPage': () => const p83.ReformaTributariaPage(),
  'RelatorioFinanceiroPage': () => const p84.RelatorioFinanceiroPage(),
  'RelatoriosPage': () => const p85.RelatoriosPage(),
  'ReproducaoPage': () => const p86.ReproducaoPage(),
  'ReproducaoFormPage': () => const p86.ReproducaoFormPage(),
  'ResultadoPage': () => const p87.ResultadoPage(),
  'ResumoSemanalPage': () => const p88.ResumoSemanalPage(),
  'RomaneioPage': () => const p89.RomaneioPage(),
  'SanidadePage': () => const p90.SanidadePage(),
  'PesagensPage': () => const p90.PesagensPage(),
  'SanidadeFormPage': () => const p90.SanidadeFormPage(),
  'PesagemFormPage': () => const p90.PesagemFormPage(),
  'PesagemLotePage': () => const p90.PesagemLotePage(),
  'SanidadeOficialPage': () => const p91.SanidadeOficialPage(),
  'SemensPage': () => const p92.SemensPage(),
  'SemenFormPage': () => const p92.SemenFormPage(),
  'SimuladorPage': () => const p93.SimuladorPage(),
  'TrocaPage': () => const p94.TrocaPage(),
  'VacasProblemaPage': () => const p95.VacasProblemaPage(),
  'SaidasPage': () => const p96.SaidasPage(),
  'VenderEsperarPage': () => const p97.VenderEsperarPage(),
  'VitrinePage': () => const p98.VitrinePage(),
  'VolumosoPage': () => const p99.VolumosoPage(),
};

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  Future<void> preencher() async {
    final p = Db.pid, hoje = hojeIso();
    final lote = await Db.inserir('lotes', {'nome': 'Novilhas Teste', 'propriedade_id': p, 'ativo': true});
    final animal = await Db.inserir('animais', {
      'brinco': '100', 'sexo': 'F', 'raca': 'Nelore', 'nascimento': '2024-01-10', 'status': 'Ativo', 'lote_id': lote, 'propriedade_id': p, //
    });
    await Db.inserir('pesagens', {'animal_id': animal, 'data': hoje, 'peso': 380, 'propriedade_id': p});
    await salvarFuncionario({'nome': 'João Exemplo', 'forma': 'Mensal', 'salario': 2000});
    for (final (tipo, categoria) in [('Despesa', 'Mão de obra'), ('Receita', 'Venda de gado')]) {
      for (final pago in [true, false]) {
        await salvarConta({
          'tipo': tipo, 'categoria': categoria, 'participante': 'João Exemplo', 'valor': 1200, //
          'vencimento': hoje, 'pago': pago, 'pago_em': pago ? hoje : null,
        });
      }
    }
    await Db.inserir('maquinas', {'nome': 'Trator Modelo', 'propriedade_id': p});
    await Db.inserir('contatos', {'nome': 'Loja Modelo', 'tipo': 'Fornecedor', 'propriedade_id': p});
  }

  for (final MapEntry(key: nome, value: criar) in telas.entries) {
    testWidgets('$nome abre', (t) async {
      redeFalsa();
      final erros = <String>[];
      final antes = FlutterError.onError;
      FlutterError.onError = (e) {
        // A letra dos testes é mais larga que a do app: texto cortado aqui não conta.
        if (!e.exceptionAsString().contains('overflowed')) erros.add(e.exceptionAsString());
      };
      try {
        for (final cheia in [false, true]) {
          if (cheia) await preencher();
          await t.pumpWidget(MaterialApp(theme: temaEito(), home: Material(child: criar())));
          for (var i = 0; i < 4; i++) {
            await t.pump(const Duration(milliseconds: 200));
          }
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 20));
        }
      } finally {
        FlutterError.onError = antes;
      }
      expect(erros, isEmpty);
    });
  }
}
