"""Avisos no celular na véspera: fases da IATF, diagnóstico e vacinas de amanhã.

Para cada documento avisos_celular/{uid} com ativo = true e aparelhos
cadastrados (campo tokens), lê os dados da fazenda em usuarios/{uid}/... e,
se amanhã houver alguma fase de protocolo (D0, D8, IATF...), diagnóstico de
gestação ou vacina/remédio marcado, manda uma notificação para cada aparelho
pelo Firebase Cloud Messaging (gratuito, não precisa do plano Blaze).

Aparelho que o Firebase diz não existir mais (desinstalou, limpou o navegador)
sai da lista sozinho.

Roda no GitHub Actions (.github/workflows/avisos-celular.yml), às 19h de
Brasília, com a conta de serviço do segredo FIREBASE_SERVICE_ACCOUNT.
Sem a conta, não faz nada.
"""
import datetime as dt
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from resumo_criador import BASE, PROJETO, listar  # noqa: E402

FCM = f'https://fcm.googleapis.com/v1/projects/{PROJETO}/messages:send'
TABELAS = ['propriedades', 'animais', 'protocolos', 'reproducoes', 'sanidade']


def _dia(v):
    s = '' if v is None else str(v)
    return s[:10] if len(s) >= 10 else s


def _int(v):
    try:
        return int(v)
    except (TypeError, ValueError):
        return None


def _mais(iso, dias):
    return (dt.date.fromisoformat(iso) + dt.timedelta(days=dias)).isoformat()


def _vacas(n):
    return f"{n} {'vaca' if n == 1 else 'vacas'}"


def montar(dados, amanha):
    """dados: {tabela: [docs]}. Devolve [(propriedade, [linhas])] do que cai em [amanha]."""
    props = {str(p['_id']): p.get('nome') or 'Fazenda' for p in dados.get('propriedades', [])}
    animais = {str(a['_id']): a for a in dados.get('animais', [])}
    ativos = {k for k, a in animais.items() if (a.get('status') or 'Ativo') == 'Ativo'}
    por_prop = {}

    def add(pid, linha):
        por_prop.setdefault(str(pid), []).append(linha)

    # Fases dos protocolos de IATF (dia contado a partir do D0 = início).
    for p in dados.get('protocolos', []):
        d0 = _dia(p.get('inicio'))
        etapas = [e for e in (p.get('etapas') or []) if isinstance(e, dict) and _int(e.get('dia')) is not None]
        if len(d0) != 10 or not etapas:
            continue
        descartes = {str(_int(x)) for x in (p.get('descartes') or [])}
        femeas = {str(_int(f)) for f in (p.get('femeas') or [])}
        no_lote = [f for f in femeas if f in ativos and f not in descartes]
        lote = (p.get('nome') or '').strip()
        sufixo = f' ({lote})' if lote else ''
        for e in etapas:
            if _mais(d0, _int(e['dia'])) != amanha or not no_lote:
                continue
            nome = (e.get('nome') or '').strip()
            fase = f"D{_int(e['dia'])}{'' if not nome or nome == 'D' + str(_int(e['dia'])) else ' · ' + nome}"
            hora = (e.get('hora') or '').strip()
            add(p.get('propriedade_id'), f"{fase}{' às ' + hora if hora else ''}: {_vacas(len(no_lote))}{sufixo}")
        # Diagnóstico de gestação: dias depois da IA (última etapa).
        ia = _mais(d0, _int(etapas[-1]['dia']))
        if _mais(ia, _int(p.get('dg_dias')) or 30) == amanha:
            pid = str(p.get('_id'))
            aguardando = {
                str(r.get('femea_id')) for r in dados.get('reproducoes', [])
                if str(_int(r.get('protocolo_id'))) == pid and str(r.get('femea_id')) in ativos
                and r.get('diagnostico') in (None, '', 'Pendente') and not r.get('parto_data') and r.get('perda') is not True
            }
            if aguardando:
                add(p.get('propriedade_id'), f"Diagnóstico de gestação (DG): {_vacas(len(aguardando))}{sufixo}")

    # Vacinas e remédios com a próxima aplicação amanhã, por produto.
    aplic = {}
    for s in dados.get('sanidade', []):
        aid = str(s.get('animal_id'))
        if _dia(s.get('proxima')) != amanha or aid not in ativos:
            continue
        k = (str(animais[aid].get('propriedade_id')), s.get('produto') or 'Aplicação')
        aplic[k] = aplic.get(k, 0) + 1
    for (pid, produto), n in sorted(aplic.items()):
        add(pid, f"{produto}: {n} {'animal' if n == 1 else 'animais'}")

    return [(props.get(pid, 'Fazenda'), linhas) for pid, linhas in por_prop.items()]


def mensagem(blocos):
    """Título e texto da notificação (o celular mostra umas 4 linhas)."""
    if len(blocos) == 1:
        titulo = f'Amanhã · {blocos[0][0]}'
        linhas = blocos[0][1]
    else:
        titulo = 'Amanhã nas fazendas'
        linhas = [f'{prop}: {x}' for prop, ls in blocos for x in ls]
    texto = '\n'.join(linhas[:6])
    if len(linhas) > 6:
        texto += f'\n+ {len(linhas) - 6} no app'
    return titulo, texto


def enviar(s, token, titulo, texto):
    """Manda uma notificação. Devolve 'ok', 'sumiu' (aparelho não existe mais) ou 'falha'."""
    corpo = {'message': {
        'token': token,
        # Só "data": quem mostra a notificação é o web/firebase-messaging-sw.js.
        'webpush': {
            'headers': {'Urgency': 'high', 'TTL': '43200'},
            'data': {'titulo': titulo, 'texto': texto, 'link': 'https://eitogestao.com.br'},
        },
    }}
    r = s.post(FCM, json=corpo)
    if r.status_code < 300:
        return 'ok'
    if r.status_code == 404 or 'UNREGISTERED' in r.text or 'registration-token-not-registered' in r.text:
        return 'sumiu'
    print(f'Falha no envio: {r.status_code} {r.text[:200]}')
    return 'falha'


def main():
    conta = os.environ.get('FIREBASE_SA', '').strip()
    if not conta:
        print('Sem FIREBASE_SERVICE_ACCOUNT: nada a fazer.')
        return
    from google.oauth2 import service_account
    from google.auth.transport.requests import AuthorizedSession

    cred = service_account.Credentials.from_service_account_info(
        json.loads(conta), scopes=['https://www.googleapis.com/auth/datastore',
                                   'https://www.googleapis.com/auth/firebase.messaging'])
    s = AuthorizedSession(cred)
    hoje = (dt.datetime.now(dt.timezone.utc) - dt.timedelta(hours=3)).date().isoformat()
    amanha = _mais(hoje, 1)
    enviados = 0
    for av in listar(s, 'avisos_celular'):
        tokens = [t for t in (av.get('tokens') or []) if isinstance(t, str) and t]
        if av.get('ativo') is not True or not tokens:
            continue
        uid = av['_id']
        try:
            blocos = montar({t: listar(s, f'usuarios/{uid}/{t}') for t in TABELAS}, amanha)
        except (Exception, SystemExit) as e:
            print(f'Falha ao ler {uid}: {e}')
            continue
        if not blocos:
            continue
        titulo, texto = mensagem(blocos)
        sumiram = []
        for t in tokens:
            r = enviar(s, t, titulo, texto)
            enviados += r == 'ok'
            if r == 'sumiu':
                sumiram.append(t)
        if sumiram:
            ficam = [{'stringValue': t} for t in tokens if t not in sumiram]
            s.patch(f'{BASE}/avisos_celular/{uid}', params={'updateMask.fieldPaths': 'tokens'},
                    json={'fields': {'tokens': {'arrayValue': {'values': ficam}}}})
    print(f'{enviados} aviso(s) no celular enviados para {amanha}.')


if __name__ == '__main__':
    main()
