"""Monta o PDF das agendas do pecuarista (Agenda Fiscal e Agenda Sanitária) em
web/marketing/<arquivo>-AAAA.pdf e a prévia em imagem usada no site, a partir de
web/<arquivo>-AAAA.json (que o teste test/calendario_fiscal_test.dart gera de
lib/dados/calendario_fiscal.dart e lib/dados/agenda_sanitaria.dart).

Uso (precisa de `pip install qrcode` e do Playwright do Node):
    python3 scripts/calendario_fiscal_pdf.py 2027 calendario-fiscal
    python3 scripts/calendario_fiscal_pdf.py 2027 agenda-sanitaria
"""
import html
import io
import json
import os
import subprocess
import sys
import tempfile

import qrcode
import qrcode.image.svg

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MESES = ['Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', 'Julho', 'Agosto', 'Setembro', 'Outubro',
         'Novembro', 'Dezembro']
SIGLAS = ['JAN', 'FEV', 'MAR', 'ABR', 'MAI', 'JUN', 'JUL', 'AGO', 'SET', 'OUT', 'NOV', 'DEZ']
LINK = 'https://eitogestao.com.br/?cadastro=completa'

# Textos de cada agenda (o que muda entre o PDF fiscal e o sanitário).
AGENDAS = {
    'fiscal': dict(
        titulo1='Agenda Fiscal do', titulo2='Pecuarista', lema='Nenhum prazo passa da porteira', escuro='#00602A', claro='#009C3B',
        sub='Imposto de Renda, LCDPR, ITR, CCIR, CAR, Funrural e reforma tributária, mês a mês. Imprima e deixe no escritório da fazenda.',
        legenda='<span><i style="background:#002776"></i>Receita e Incra</span>'
                '<span><i style="background:#FFF4B8;border:.3mm solid #E8CF3A"></i>Mês com prazo oficial</span>'
                '<span><b class="est">estimada</b> ainda sem data oficial</span>',
        aviso='Datas conferidas em dezembro de {ant}. As estimadas repetem o costume dos anos anteriores; o app Eito atualiza quando a Receita e o Incra publicarem. Não substitui o seu contador.',
        rodape='No app <b>Eito</b>: avisos no celular, checklist marcável e Funrural certo na venda.',
        bloco1='<h4>O que separar para o contador</h4><ul><li>Livro caixa (ou LCDPR) com receitas e despesas do ano</li>'
               '<li>Notas de venda e de compra, com o Funrural descontado</li><li>Estoque do rebanho em 31/12 por categoria e valor</li>'
               '<li>Financiamentos e dívidas da atividade rural</li><li>Recibo do CAR, CCIR quitado e CAFIR atualizado</li>'
               '<li>Contratos de arrendamento e parceria</li></ul>',
        bloco2='<h4>Funrural em {ano}</h4>Pessoa física: <b>1,63%</b> até 28/02 e <b>1,76%</b> a partir de 01/03/{ano} '
               '(LC nº 239/2026: 1,44% previdência + 0,12% RAT + 0,2% Senar). Pessoa jurídica: 2,41%.<br><br>'
               '<b>Reforma tributária:</b> a CBS começa em 01/01/{ano}. Produtor com receita abaixo de R$ 3,6 milhões não é contribuinte do IBS/CBS, mas pode optar.',
        eito='O Eito avisa os prazos no celular, guarda as notas e GTAs, monta o livro caixa e o estoque do rebanho para o contador e '
             'desconta o Funrural certo em cada venda. Aponte a câmera e teste 30 dias grátis.',
        nome='Agenda Fiscal do Pecuarista'),
    'sanitaria': dict(
        titulo1='Agenda Sanitária do', titulo2='Pecuarista', lema='Rebanho sadio, porteira aberta', escuro='#004D40', claro='#00897B',
        sub='Brucelose, raiva, clostridioses, vermífugo estratégico, vacinas reprodutivas, carrapato, PNIB e GTA, mês a mês. Imprima e deixe no curral ou no escritório.',
        legenda='<span><i style="background:#009C3B"></i>Obrigação oficial</span><span><i style="background:#00897B;opacity:.55"></i>Boa prática de manejo</span>'
                '<span><i style="background:#FFF4B8;border:.3mm solid #E8CF3A"></i>Mês com prazo oficial</span>'
                '<span><b class="uf">seu estado</b> muda por estado</span>',
        aviso='Boas práticas para gado de corte no Brasil Central (seca de maio a setembro). Ajuste com o seu veterinário à região e ao rebanho. Prazos oficiais conferidos em dezembro de {ant}; confira no órgão de defesa do seu estado.',
        rodape='No app <b>Eito</b>: fila do dia com os animais de cada vacina, carência e avisos no celular.',
        bloco1='<h4>Vacinas bem guardadas</h4><ul><li>Geladeira de 2 °C a 8 °C, com termômetro, só para vacinas</li>'
               '<li>No curral, caixa térmica com gelo, longe do sol</li><li>Agulha limpa e trocada a cada 10 a 15 animais</li>'
               '<li>Aplicar na tábua do pescoço, nunca na anca</li><li>Anotar produto, lote e validade de cada dose</li>'
               '<li>Respeitar a carência antes de vender para abate</li></ul>',
        bloco2='<h4>O que a lei manda</h4><b>Brucelose:</b> fêmeas de 3 a 8 meses, por veterinário cadastrado; comprovar até 10/07 e 10/01.<br>'
               '<b>Atualização do rebanho:</b> nas datas do órgão do seu estado; sem ela a GTA pode travar.<br>'
               '<b>PNIB:</b> desde 01/01/{ano}, brinco oficial nas fêmeas vacinadas contra brucelose antes da 1ª movimentação.<br>'
               '<b>GTA:</b> para todo trânsito de bovinos.',
        eito='No Eito a fila do dia mostra quais animais tomam cada vacina, o Modo Curral lança a dose no brinco, a carência trava a venda '
             'e o celular avisa os prazos. Aponte a câmera e teste 30 dias grátis.',
        nome='Agenda Sanitária do Pecuarista'),
}


def e(s):
    return html.escape(s, quote=True)


def qr_svg(texto):
    img = qrcode.make(texto, image_factory=qrcode.image.svg.SvgPathImage, box_size=10, border=1)
    b = io.BytesIO()
    img.save(b)
    s = b.getvalue().decode()
    return s[s.index('<svg'):]


def montar(dados):
    ano = dados['ano']
    ag = AGENDAS[dados.get('agenda', 'fiscal')]
    prazos = dados['prazos']
    por_mes = {m: [p for p in prazos if int(p['data'][5:7]) == m] for m in range(1, 13)}
    meses_imposto = {m for m, ps in por_mes.items() if any(p['fonte'] in ('oficial', 'estimada') for p in ps)}

    def item(p):
        cls = 'rec' if p['fonte'] == 'recomendada' else ('imp' if p['tema'] == 'impostos' else 'san')
        marca = ' <span class="est">estimada</span>' if p['fonte'] == 'estimada' else (
            ' <span class="uf">seu estado</span>' if p['fonte'] == 'doEstado' else '')
        dia = p['data'][8:10]
        janela = (f'<span class="jan">Entrega de {p["inicio"][8:10]}/{p["inicio"][5:7]} a {dia}/{p["data"][5:7]}</span>'
                  if p.get('inicio') else '')
        return (f'<li class="{cls}"><b class="dia">{dia}</b><div><strong>{e(p["titulo"])}</strong>{marca}{janela}</div></li>')

    cards = []
    for m in range(1, 13):
        lista = ''.join(item(p) for p in por_mes[m]) or '<li class="livre"><div>Sem prazo nacional. Bom mês para pôr notas, extrato e rebanho em dia.</div></li>'
        cards.append(f'<section class="mes{" comimp" if m in meses_imposto else ""}"><h3><span>{MESES[m - 1]}</span>'
                     f'<i>{m:02d}</i></h3><ul>{lista}</ul></section>')

    cab = ''.join(f'<th class="{"comimp" if m in meses_imposto else ""}">{SIGLAS[m - 1]}</th>' for m in range(1, 13))
    linhas = []
    for c in dados['checklist']:
        quem = f'<small>só {e(c["quem"])}</small>' if c['quem'] else ''
        caixas = ''.join(f'<td class="{"comimp" if m in meses_imposto else ""}"><span class="cx"></span></td>' for m in range(1, 13))
        linhas.append(f'<tr><td class="it"><b>{e(c["titulo"])}</b>{quem}<small>{e(c["detalhe"])}</small></td>{caixas}</tr>')
    marcos = ''.join(
        f'<td class="{"comimp" if m in meses_imposto else ""}">'
        + ''.join(f'<em>{e(c)}</em>' for c in list(dict.fromkeys(curto(p) for p in por_mes[m] if curto(p)))[:3])
        + '</td>' for m in range(1, 13))

    logo = 'file://' + os.path.join(RAIZ, 'web', 'icons', 'Icon-192.png')
    qr = qr_svg(LINK)
    esc, cla = ag['escuro'], ag['claro']
    t = {k: (v.format(ano=ano, ant=ano - 1) if isinstance(v, str) else v) for k, v in ag.items()}
    return f'''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>{t['nome']} {ano} · Eito</title>
<style>
@page{{size:A4;margin:0}}
*{{box-sizing:border-box}}
body{{margin:0;font-family:Inter,system-ui,sans-serif;color:#0B1F14;-webkit-print-color-adjust:exact;print-color-adjust:exact}}
.pg{{width:210mm;height:297mm;position:relative;overflow:hidden;page-break-after:always;background:#fff}}
.topo{{background:{esc};color:#fff;padding:8mm 12mm 6mm;position:relative;overflow:hidden}}
.topo:after{{content:"";position:absolute;right:-30mm;top:-30mm;width:95mm;height:95mm;border-radius:50%;background:{cla};opacity:.55}}
.topo .faixa{{position:absolute;left:0;bottom:0;height:3mm;width:100%;background:linear-gradient(90deg,#FFDF00 0 70%,#002776 70% 100%)}}
.marca{{display:flex;align-items:center;gap:3mm;position:relative;z-index:1;font-weight:800;font-size:11pt;letter-spacing:.04em}}
.marca img{{width:11mm;height:11mm;border-radius:2.5mm;background:#fff}}
.topo h1{{position:relative;z-index:1;margin:4mm 0 1mm;font-size:27pt;line-height:1;font-weight:900;letter-spacing:-.01em}}
.topo h1 span{{color:#FFDF00}}
.topo .lema{{position:relative;z-index:1;font-size:14pt;font-weight:800;color:#FFDF00;margin:0}}
.topo .sub{{position:relative;z-index:1;margin:2mm 0 0;font-size:9.5pt;color:#DFF3E4;max-width:150mm}}
.legenda{{display:flex;gap:4mm;padding:3.5mm 12mm 0;font-size:7.6pt;color:#33463a;align-items:center;white-space:nowrap}}
.legenda i{{display:inline-block;width:3mm;height:3mm;border-radius:1mm;margin-right:1.2mm;vertical-align:-.4mm}}
.grade{{display:grid;grid-template-columns:repeat(3,1fr);gap:3mm;padding:3mm 12mm 0}}
.mes{{border:.35mm solid #d9e3d4;border-radius:3mm;overflow:hidden;min-height:40mm;background:#fbfdfa}}
.mes h3{{margin:0;display:flex;justify-content:space-between;align-items:center;background:#EAF3E6;padding:1.6mm 3mm;font-size:10pt;color:{esc}}}
.mes h3 i{{font-style:normal;font-weight:900;color:#9bb59f;font-size:9pt}}
.mes.comimp h3{{background:#FFF4B8;color:#002776}}
.mes.comimp{{border-color:#E8CF3A}}
ul{{list-style:none;margin:0;padding:1.5mm 2.2mm 2mm}}
li{{display:flex;gap:2mm;align-items:flex-start;font-size:7.5pt;line-height:1.2;margin:.9mm 0}}
li .dia{{flex:0 0 6.4mm;height:5.4mm;border-radius:1.4mm;color:#fff;font-size:8pt;display:flex;align-items:center;justify-content:center}}
li.imp .dia{{background:#002776}}
li.san .dia{{background:#009C3B}}
li.rec .dia{{background:#fff;color:{cla};border:.45mm solid {cla}}}
li.rec strong{{font-weight:500}}
li strong{{font-weight:650}}
li.livre{{color:#6b7c70;font-style:italic}}
.jan{{display:block;font-weight:500;color:#33463a;font-size:7pt}}
.est,.uf{{display:inline-block;font-size:6.3pt;font-weight:800;text-transform:uppercase;border-radius:2mm;padding:0 1.3mm;margin-left:.6mm}}
.est{{background:#FFF0A8;color:#6d5600}}
.uf{{background:#E3E9F7;color:#002776}}
.rodape{{position:absolute;left:0;right:0;bottom:0;background:#0B1F14;color:#cfe1d3;padding:4mm 12mm;display:flex;justify-content:space-between;align-items:center;font-size:8.5pt}}
.rodape b{{color:#FFDF00}}
.aviso{{padding:2.5mm 12mm 0;font-size:7.2pt;color:#5b6b60}}
/* Página 2 */
.cab2{{display:flex;justify-content:space-between;align-items:flex-end;padding:11mm 12mm 3mm;border-bottom:.6mm solid #FFDF00;margin:0 12mm;padding-left:0;padding-right:0}}
.cab2 h2{{margin:0;font-size:22pt;color:{esc};font-weight:900}}
.cab2 p{{margin:0;font-size:9pt;color:#33463a}}
.cab2 .peq{{font-size:8pt;color:#5b6b60;text-align:right}}
table{{border-collapse:separate;border-spacing:0;margin:4mm 12mm 0;width:186mm;font-size:8pt;table-layout:fixed}}
th{{width:10.3mm}}
th:first-child{{width:62mm}}
th{{background:{esc};color:#fff;padding:2mm 0;font-size:7.5pt;letter-spacing:.04em}}
th:first-child{{border-top-left-radius:2.5mm;text-align:left;padding-left:3mm}}
th:last-child{{border-top-right-radius:2.5mm}}
th.comimp{{background:#002776;color:#FFDF00}}
td{{border-bottom:.3mm solid #e3ebdf;text-align:center;padding:1.6mm 0}}
td.comimp{{background:#FFFBE0}}
td.it{{text-align:left;padding:1.8mm 2mm 1.8mm 3mm;width:62mm}}
td.it b{{display:block;font-size:8.6pt}}
td.it small{{display:block;color:#5b6b60;font-size:6.8pt;line-height:1.2}}
.cx{{display:inline-block;width:4.2mm;height:4.2mm;border:.45mm solid #009C3B;border-radius:1mm;background:#fff}}
tr.marcos td{{background:#EAF3E6;font-size:5.4pt;vertical-align:top;padding:1.4mm .3mm;overflow-wrap:anywhere;hyphens:auto}}
tr.marcos td.comimp{{background:#FFF4B8}}
tr.marcos em{{display:block;font-style:normal;font-weight:800;color:#002776;line-height:1.15;margin-bottom:.6mm}}
tr.marcos td.it{{font-size:7.5pt;font-weight:800;color:{esc}}}
.blocos{{display:grid;grid-template-columns:1fr 1fr;gap:4mm;margin:6mm 12mm 0}}
.bloco{{border:.35mm solid #d9e3d4;border-radius:3mm;padding:3.5mm 4mm;font-size:8.2pt;line-height:1.35}}
.bloco h4{{margin:0 0 1.5mm;font-size:10.5pt;color:#002776}}
.bloco ul{{padding:0 0 0 4mm;list-style:disc}}
.bloco li{{display:list-item;font-size:8.2pt;margin:.6mm 0}}
.notas{{margin:5mm 12mm 0}}
.notas h4{{margin:0 0 1mm;font-size:10pt;color:{esc}}}
.notas i{{display:block;height:8mm;border-bottom:.3mm solid #cfd9cb}}
.eito{{background:{esc};color:#fff;border:0;display:flex;gap:4mm;align-items:center}}
.eito h4{{color:#FFDF00}}
.eito svg{{width:27mm;height:27mm;background:#fff;border-radius:2mm;padding:1mm;flex:0 0 27mm}}
.eito svg path{{fill:#0B1F14}}
</style></head><body>
<div class="pg">
  <div class="topo">
    <div class="marca"><img src="{logo}" alt="">EITO GESTÃO RURAL</div>
    <h1>{t['titulo1']}<br>{t['titulo2']} <span>{ano}</span></h1>
    <p class="lema">{t['lema']}</p>
    <p class="sub">{t['sub']}</p>
    <div class="faixa"></div>
  </div>
  <div class="legenda">{t['legenda']}</div>
  <div class="grade">{''.join(cards)}</div>
  <p class="aviso" style="position:absolute;bottom:14mm;left:0;right:0">{t['aviso']}</p>
  <div class="rodape"><span>{t['rodape']}</span><span><b>eitogestao.com.br</b></span></div>
</div>
<div class="pg">
  <div class="cab2"><div><p>TODO FIM DE MÊS</p><h2>Checklist de fechamento {ano}</h2></div>
    <div class="peq">Marque cada item feito.<br>Colunas em amarelo: mês com prazo oficial.</div></div>
  <table><thead><tr><th>O QUE CONFERIR</th>{cab}</tr></thead><tbody>
    <tr class="marcos"><td class="it">Prazos do mês</td>{marcos}</tr>
    {''.join(linhas)}
  </tbody></table>
  <div class="blocos">
    <div class="bloco">{t['bloco1']}</div>
    <div class="bloco">{t['bloco2']}</div>
    <div class="bloco eito" style="grid-column:1 / span 2">{qr}<div><h4>Tudo isso no celular, até sem sinal</h4>
      {t['eito']}</div></div>
  </div>
  <div class="notas"><h4>Anotações</h4><i></i><i></i><i></i><i></i></div>
  <div class="rodape"><span>{t['nome']} {ano} · <b>Eito Gestão Rural</b></span><span>eitogestao.com.br · eitogestaorural@gmail.com</span></div>
</div>
</body></html>'''


CURTOS = [
    ('Escolher o Funrural', 'Funrural: venda ou folha'),
    ('Funrural da pessoa física sobe', 'Funrural 1,76%'),
    ('Começa a entrega do Imposto', 'Início do IR'),
    ('Fim do prazo do Imposto', 'IR + LCDPR'),
    ('CCIR', 'CCIR'),
    ('Fim do prazo da declaração do ITR', 'ITR'),
    ('Conferir o CAR', 'CAR e CAFIR'),
    ('Começa a cobrança da CBS', 'Início da CBS'),
    ('Fim da vacinação da brucelose', 'Brucelose'),
    ('Comprovar a vacinação da brucelose', 'Comprovar'),
    ('Atualização do rebanho', 'Rebanho'),
    ('PNIB', 'PNIB'),
    ('Vermífugo estratégico', 'Vermíf.'),
    ('Vacina anual contra a raiva', 'Raiva'),
    ('Matrizes: vacinas reprodutivas', 'Reprod.'),
    ('Touros: exame andrológico', 'Touros'),
]


def curto(p):
    for ini, c in CURTOS:
        if p['titulo'].startswith(ini):
            return c
    return ''


def main():
    ano = int(sys.argv[1]) if len(sys.argv) > 1 else 2027
    arquivo = sys.argv[2] if len(sys.argv) > 2 else 'calendario-fiscal'
    with open(os.path.join(RAIZ, 'web', f'{arquivo}-{ano}.json'), encoding='utf-8') as f:
        dados = json.load(f)
    pdf = os.path.join(RAIZ, 'web', 'marketing', f'{arquivo}-{ano}.pdf')
    previa = os.path.join(RAIZ, 'web', 'marketing', f'{arquivo}-{ano}-previa.jpg')
    with tempfile.TemporaryDirectory() as tmp:
        pagina = os.path.join(tmp, 'calendario.html')
        with open(pagina, 'w', encoding='utf-8') as f:
            f.write(montar(dados))
        js = os.path.join(tmp, 'imprimir.js')
        with open(js, 'w') as f:
            f.write('''const {chromium} = require('playwright');
(async () => {
  const [pagina, pdf, previa] = process.argv.slice(2);
  const b = await chromium.launch();
  const p = await b.newPage({viewport: {width: 794, height: 1123}, deviceScaleFactor: 1.5});
  await p.goto('file://' + pagina);
  await p.waitForTimeout(300);
  await p.pdf({path: pdf, format: 'A4', printBackground: true, preferCSSPageSize: true});
  await p.screenshot({path: previa, type: 'jpeg', quality: 82, clip: {x: 0, y: 0, width: 794, height: 1123}});
  await b.close();
})();''')
        subprocess.run(['node', js, pagina, pdf, previa], check=True, cwd=tmp)
    print('PDF:', pdf)
    print('Prévia:', previa)


if __name__ == '__main__':
    main()
