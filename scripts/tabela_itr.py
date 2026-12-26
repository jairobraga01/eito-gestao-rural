"""Gera assets/dados/itr_municipios.txt, usado pelo simulador do ITR.

Todo ano, quando a Receita publicar a tabela nova do Valor da Terra Nua (VTN):
1. Baixe os PDFs do ano e do ano anterior em
   https://www.gov.br/receitafederal/pt-br/centrais-de-conteudo/publicacoes/documentos-tecnicos/vtn
   e passe para texto: pdftotext -layout tabela.pdf vtn2027.txt
2. Baixe o Anexo I da IN SRF 256/2002 (região e lotação mínima), em três páginas:
   https://www.normasbrasil.com.br/norma/instrucao-normativa-256-2002_74738.html (e _74739 e _74740)
3. python scripts/tabela_itr.py 2027 vtn2027.txt vtn2026.txt anexo1.html anexo2.html anexo3.html

Cada linha: UF;município;região;lotação mínima;seis valores do ano;seis do ano anterior.
O ano anterior só entra onde falta valor no ano (município que não mandou o VTN).
"""
import html
import os
import re
import sys
import unicodedata

UFS = {
    'ACRE': 'AC', 'ALAGOAS': 'AL', 'AMAPÁ': 'AP', 'AMAZONAS': 'AM', 'BAHIA': 'BA', 'CEARÁ': 'CE',
    'DISTRITO FEDERAL': 'DF', 'ESPÍRITO SANTO': 'ES', 'GOIÁS': 'GO', 'MARANHÃO': 'MA', 'MATO GROSSO': 'MT',
    'MATO GROSSO DO SUL': 'MS', 'MINAS GERAIS': 'MG', 'PARÁ': 'PA', 'PARAÍBA': 'PB', 'PARANÁ': 'PR',
    'PERNAMBUCO': 'PE', 'PIAUÍ': 'PI', 'RIO DE JANEIRO': 'RJ', 'RIO GRANDE DO NORTE': 'RN',
    'RIO GRANDE DO SUL': 'RS', 'RONDÔNIA': 'RO', 'RORAIMA': 'RR', 'SANTA CATARINA': 'SC', 'SÃO PAULO': 'SP',
    'SERGIPE': 'SE', 'TOCANTINS': 'TO',
}
def chave(nome):
    s = unicodedata.normalize('NFD', nome).upper()
    return re.sub('[^A-Z]', '', s)


# Grafia do anexo de 2002 (ou do VTN) diferente da outra lista.
APELIDOS = {
    ('GO', 'GOIANAPOLIS'): 'GOIANOPOLIS', ('MG', 'GOUVEIA'): 'GOUVEA', ('MG', 'QUELUZITO'): 'QUELUZITA',
    ('MG', 'ITABIRINHA'): 'ITABIRINHADEMANTENA',
    ('RO', 'ITAPUADOOESTE'): 'ITAPUADOESTE', ('SP', 'EMBUDASARTES'): 'EMBU',
    ('RJ', 'ARMACAODOSBUZIOS'): 'ARMACAODEBUZIOS', ('RJ', 'TRAJANODEMORAES'): 'TRAJANODEMORAIS',
    ('SC', 'BALNEARIODEPICARRAS'): 'PICARRAS', ('SC', 'PRESIDENTECASTELLOBRANCO'): 'PRESIDENTECASTELOBRANCO',
    ('SP', 'SAOLUIZDOPARAITINGA'): 'SAOLUISDOPARAITINGA', ('PR', 'ALTOPARAISO'): 'VILAALTA',
    ('RO', 'NOVAMAMORE'): 'NOVADOMAMORE', ('BA', 'LUISEDUARDOMAGALHAES'): 'LUIZEDUARDOMAGALHAES', ('SC', 'SAOMIGUELDOOESTE'): 'SAOMIGUELDOESTE',
    ('SP', 'SUZANAPOLIS'): 'SUZANOPOLIS', ('PR', 'BELAVISTADACAROBA'): 'BELAVISTADOCAROBA',
    ('PR', 'SANTACRUZDEMONTECASTELO'): 'SANTACRUZDOMONTECASTELO',
}
# Nome certo quando ele só vem na tabela do VTN, sem acento.
NOMES = {chave(n): n for n in (
    'Goianápolis', 'Embu das Artes', 'Armação dos Búzios', 'Balneário Piçarras', 'São Luiz do Paraitinga',
    'Alto Paraíso', 'Luís Eduardo Magalhães', 'Figueirão', 'Paraíso das Águas', 'Boa Esperança do Norte',
    'Itanhangá', 'Mojuí dos Campos', 'Itapuã do Oeste', 'Nova Mamoré', 'São Miguel do Oeste', 'Suzanápolis')}
NOMES['BALNEARIODEPICARRAS'] = 'Balneário Piçarras'
VALOR = r'(?:\d{1,3}(?:[.]\d{3})*[.,]\d{2}|\d+(?:,\d+)?|[sS]/\s?[iI]nforma[çc][ãa]o)'


def numero(v):
    if 'nforma' in v:
        return ''
    if re.search(r'[.]\d{2}$', v) and ',' not in v:  # "7.046.16": ponto no lugar da vírgula
        v = v[:-3] + ',' + v[-2:]
    n = float(v.replace('.', '').replace(',', '.'))
    return ('%.2f' % n) if n >= 1 else ''  # 0,01 é campo vazio na tabela


def ler_vtn(arquivo):
    r = {}
    for linha in open(arquivo, encoding='utf8'):
        m = re.match(r'\s*([A-Z]{2})\s+(\S.*?)\s+((?:%s\s+){6})\d\s*$' % VALOR, linha)
        if m:
            r[(m[1], chave(m[2]))] = (m[2].strip(), [numero(v) for v in re.findall(VALOR, m[3])])
        elif re.match(r'\s*[A-Z]{2}\s+.*\d,\d{2}', linha):
            print('linha não lida em', arquivo, '·', ' '.join(linha.split()))
    return r


def ler_anexo(arquivos):
    r = {}
    for arquivo in arquivos:
        partes = re.split(r'UNIDADE DA FEDERAÇÃO:\s*([^<]*)', open(arquivo, encoding='cp1252', errors='replace').read())
        for nome, corpo in zip(partes[1::2], partes[2::2]):
            uf = UFS.get(html.unescape(nome).strip())
            if not uf:
                continue
            for tr in re.findall(r'<tr.*?</tr>', corpo, re.S | re.I):
                cel = re.findall(r'<t[dh].*?</t[dh]>', tr, re.S | re.I)
                t = ' '.join(html.unescape(re.sub('<[^>]*>', ' ', ' '.join(cel))).split())
                m = re.match(r"(.+?) (Demais|Pol[íi]gono das [Ss]ecas?|Amazônia Ocidental|Amazônia Oriental|Pantanal \S+) (0? ?,\d\d)$", t)
                if not m:
                    if 'MUNIC' not in t and 'Todo o País' not in t and 'PRODUTO' not in t:
                        print('anexo, linha não lida', uf, t)
                    continue
                reg = m[2][:4]
                regiao = {'Dema': 'D', 'Polí': 'S', 'Poli': 'S', 'Pant': 'P'}.get(reg) or ('O' if 'Ocid' in m[2] else 'R')
                r[(uf, chave(m[1]))] = (m[1], regiao, '0,' + m[3][-2:])
    return r


def titulo(nome):
    p = nome.title().split()
    return ' '.join(x.lower() if x.lower() in ('de', 'da', 'do', 'das', 'dos', 'e') else x for x in p)


def main():
    ano, novo, velho, *anexos = sys.argv[1:]
    a, b, anexo = ler_vtn(novo), ler_vtn(velho), ler_anexo(anexos)
    linhas, usados = [], set()
    for k in sorted(set(a) | set(b)):
        ka = (k[0], APELIDOS.get(k, k[1]))
        nome, regiao, lotacao = anexo.get(ka, (None, '', ''))
        if not nome:
            print('sem região no anexo:', k)
        usados.add(ka)
        nome = NOMES.get(k[1]) or titulo((a.get(k) or b[k])[0]) if not nome or ka != k else nome
        v1 = a[k][1] if k in a else [''] * 6
        v2 = b[k][1] if k in b else [''] * 6
        v2 = ['' if x else y for x, y in zip(v1, v2)]
        linhas.append((k, [k[0], nome, regiao, lotacao, *v1, *v2]))
    for k, (nome, regiao, lotacao) in anexo.items():
        if k not in usados:
            linhas.append((k, [k[0], nome, regiao, lotacao]))
    linhas.sort(key=lambda x: x[0])
    destino = os.path.join(os.path.dirname(__file__), '..', 'assets', 'dados', 'itr_municipios.txt')
    with open(destino, 'w', encoding='utf8') as f:
        f.write(ano + '\n')
        for _, c in linhas:
            f.write(';'.join(c).rstrip(';') + '\n')
    print(len(a), 'municípios com VTN de', ano, '·', len(set(b) - set(a)), 'só do ano anterior ·', len(linhas), 'no total')


if __name__ == '__main__':
    main()
