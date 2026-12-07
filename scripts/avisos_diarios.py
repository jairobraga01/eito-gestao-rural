"""Avisos do dia por e-mail para quem ligou em Conta › Avisos por e-mail.

Para cada documento avisos/{uid} com ativo = true, lê os dados da fazenda em
usuarios/{uid}/... e, se houver o que avisar, põe um e-mail na fila mail/
(quem envia é a extensão "Trigger Email" do Firebase):
- partos previstos nos próximos 7 dias (e os atrasados até 15 dias);
- vacinas e remédios com próxima aplicação nos próximos 7 dias;
- parcelas de dívidas vencidas ou vencendo em 7 dias;
- tarefas atrasadas ou para hoje.

Roda no GitHub Actions (.github/workflows/avisos-diarios.yml) com a conta de
serviço do segredo FIREBASE_SERVICE_ACCOUNT. Sem a conta, não faz nada.
"""
import datetime as dt
import html
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(__file__))
from resumo_criador import BASE, listar, valor  # noqa: E402


def _dia(v):
    s = '' if v is None else str(v)
    return s[:10] if len(s) >= 10 else s


def _br(iso):
    return f'{iso[8:10]}/{iso[5:7]}' if len(iso) >= 10 else iso


def _num(v):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else None


def montar(dados, hoje):
    """dados: {tabela: [docs]}. Devolve [(propriedade, [(titulo, [linhas])])]."""
    d0 = dt.date.fromisoformat(hoje)
    em7 = (d0 + dt.timedelta(days=7)).isoformat()
    ha15 = (d0 - dt.timedelta(days=15)).isoformat()
    props = {str(p['_id']): p.get('nome') or 'Propriedade' for p in dados.get('propriedades', [])}
    animais = {str(a['_id']): a for a in dados.get('animais', [])}
    por_prop = {}

    def add(pid, titulo, linha):
        por_prop.setdefault(str(pid), {}).setdefault(titulo, []).append(linha)

    def rot(a):
        n = (a.get('nome') or '').strip()
        return f"{a.get('brinco', '')}{' · ' + n if n else ''}"

    # Partos: último serviço de cada fêmea ativa, prenhe e sem parto.
    ultimo = {}
    for r in dados.get('reproducoes', []):
        f = str(r.get('femea_id'))
        if f not in ultimo or _dia(r.get('data')) > _dia(ultimo[f].get('data')):
            ultimo[f] = r
    for f, r in ultimo.items():
        a = animais.get(f)
        if not a or a.get('status') != 'Ativo' or r.get('parto_data') or r.get('diagnostico') != 'Prenhe':
            continue
        p = _dia(r.get('parto_previsto'))
        if len(p) == 10 and ha15 <= p <= em7:
            add(a.get('propriedade_id'), 'Partos previstos',
                f"{rot(a)}: {_br(p)}{' (atrasado)' if p < hoje else ''}")

    # Retorno ao cio: 18 a 24 dias depois da inseminação, sem diagnóstico.
    for f, r in ultimo.items():
        a = animais.get(f)
        if not a or a.get('status') != 'Ativo' or r.get('diagnostico') != 'Pendente' or r.get('tipo') == 'Monta natural':
            continue
        d = _dia(r.get('data'))
        if len(d) == 10 and 18 <= (d0 - dt.date.fromisoformat(d)).days <= 24:
            add(a.get('propriedade_id'), 'Observar retorno ao cio', f"{rot(a)}: {r.get('tipo') or 'IA'} em {_br(d)}")

    # Brucelose: fêmeas de 3 a 8 meses sem a vacina.
    vacinadas = {str(s.get('animal_id')) for s in dados.get('sanidade', [])
                 if re.search(r'brucel|b-?19|rb-?51', str(s.get('produto') or ''), re.I)}
    bruc = {}
    for aid, a in animais.items():
        n = _dia(a.get('nascimento'))
        if a.get('status') != 'Ativo' or a.get('sexo') != 'F' or len(n) != 10 or aid in vacinadas:
            continue
        nasc = dt.date.fromisoformat(n)
        meses = (d0.year - nasc.year) * 12 + d0.month - nasc.month - (1 if d0.day < nasc.day else 0)
        if 3 <= meses < 8:
            bruc[str(a.get('propriedade_id'))] = bruc.get(str(a.get('propriedade_id')), 0) + 1
    for pid, n in bruc.items():
        add(pid, 'Brucelose (obrigatória)', f"{n} {'bezerra' if n == 1 else 'bezerras'} de 3 a 8 meses sem a vacina")

    # Próximas aplicações, por produto.
    aplic = {}
    for s in dados.get('sanidade', []):
        p = _dia(s.get('proxima'))
        a = animais.get(str(s.get('animal_id')))
        if len(p) != 10 or not (hoje <= p <= em7) or not a or a.get('status') != 'Ativo':
            continue
        k = (str(a.get('propriedade_id')), s.get('produto') or 'Aplicação', p)
        aplic[k] = aplic.get(k, 0) + 1
    for (pid, produto, p), n in sorted(aplic.items(), key=lambda x: x[0][2]):
        add(pid, 'Vacinas e remédios', f"{produto}: {n} {'animal' if n == 1 else 'animais'} em {_br(p)}")

    # Parcelas (dívidas são da conta, vão na primeira propriedade).
    primeira = next(iter(props), '')
    for dv in dados.get('dividas', []):
        for p in dv.get('parcelas') or []:
            if not isinstance(p, dict) or p.get('pago') is True:
                continue
            v = _dia(p.get('vencimento'))
            if len(v) == 10 and v <= em7:
                val = _num(p.get('valor')) or 0
                txt = f"R$ {val:,.2f}".replace(',', 'X').replace('.', ',').replace('X', '.')
                add(primeira, 'Parcelas', f"{_br(v)}{' (vencida)' if v < hoje else ''}: {txt} · {dv.get('credor') or dv.get('tipo') or ''}")

    # Tarefas atrasadas ou de hoje.
    for t in dados.get('tarefas', []):
        pr = _dia(t.get('prazo'))
        if t.get('feita') is True or len(pr) != 10 or pr > hoje:
            continue
        add(t.get('propriedade_id'), 'Tarefas', f"{t.get('titulo') or t.get('descricao') or 'Tarefa'} ({'hoje' if pr == hoje else 'desde ' + _br(pr)})")

    ordem = ['Partos previstos', 'Observar retorno ao cio', 'Brucelose (obrigatória)', 'Vacinas e remédios', 'Parcelas', 'Tarefas']
    r = []
    for pid, secoes in por_prop.items():
        r.append((props.get(pid, 'Fazenda'), [(t, secoes[t]) for t in ordem if t in secoes]))
    return r


def texto_e_html(blocos, hoje):
    d = f'{hoje[8:10]}/{hoje[5:7]}/{hoje[:4]}'
    txt = [f'Avisos do dia · {d}', '']
    htm = [f'<h2 style="color:#00602A;font-family:Arial">Avisos do dia · {d}</h2>']
    for prop, secoes in blocos:
        txt.append(prop.upper())
        htm.append(f'<h3 style="font-family:Arial;margin-bottom:4px">{html.escape(prop)}</h3>')
        for titulo, linhas in secoes:
            txt.append(f'{titulo}:')
            txt += [f'  • {x}' for x in linhas[:30]]
            htm.append(f'<p style="font-family:Arial;margin:8px 0 2px"><b>{html.escape(titulo)}</b></p><ul style="font-family:Arial;margin-top:0">')
            htm += [f'<li>{html.escape(x)}</li>' for x in linhas[:30]]
            htm.append('</ul>')
        txt.append('')
    htm.append('<p style="font-family:Arial"><a href="https://eitogestao.com.br">Abrir o Eito</a> · '
               'para parar estes e-mails, desligue em Conta › Avisos por e-mail.</p>')
    return '\n'.join(txt), ''.join(htm)


TABELAS = ['propriedades', 'animais', 'reproducoes', 'sanidade', 'dividas', 'tarefas']


def main():
    conta = os.environ.get('FIREBASE_SA', '').strip()
    if not conta:
        print('Sem FIREBASE_SERVICE_ACCOUNT: nada a fazer.')
        return
    from google.oauth2 import service_account
    from google.auth.transport.requests import AuthorizedSession

    cred = service_account.Credentials.from_service_account_info(
        json.loads(conta), scopes=['https://www.googleapis.com/auth/datastore'])
    s = AuthorizedSession(cred)
    hoje = (dt.datetime.now(dt.timezone.utc) - dt.timedelta(hours=3)).date().isoformat()
    enviados = 0
    for av in listar(s, 'avisos'):
        if av.get('ativo') is not True or not av.get('email'):
            continue
        uid = av['_id']
        # Falha passageira ao ler um cliente (503) não pode parar os avisos
        # dos demais: listar() encerra com SystemExit, que é pego aqui.
        try:
            dados = {t: listar(s, f'usuarios/{uid}/{t}') for t in TABELAS}
            blocos = montar(dados, hoje)
        except (Exception, SystemExit) as e:
            print(f'Falha ao ler {uid}: {e}')
            continue
        if not blocos:
            continue
        txt, htm = texto_e_html(blocos, hoje)
        doc = {'to': av['email'], 'message': {'subject': f'Eito · avisos do dia {hoje[8:10]}/{hoje[5:7]}', 'text': txt, 'html': htm}}
        r = s.patch(f'{BASE}/mail/aviso-{uid}-{hoje}', json={'fields': {k: valor(v) for k, v in doc.items()}})
        if r.status_code >= 300:
            print(f'Falha para {uid}: {r.status_code} {r.text[:200]}')
            continue
        enviados += 1
    print(f'{enviados} e-mail(s) de avisos na fila.')


if __name__ == '__main__':
    main()
