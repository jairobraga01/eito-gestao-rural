// Avisos no celular (Firebase Cloud Messaging). Fica separado do sw.js, que
// guarda o app para abrir sem sinal: o Firebase registra este arquivo num
// escopo próprio, então um não atrapalha o outro.
//
// O robô (scripts/avisos_celular.py) manda só dados (titulo, texto, link);
// quem monta a notificação é este arquivo, sem precisar do Firebase aqui.
self.addEventListener('push', (e) => {
  let d = {};
  try {
    const j = e.data ? e.data.json() : {};
    d = j.data || j.notification || j;
  } catch (_) {
    d = { texto: e.data ? e.data.text() : '' };
  }
  const titulo = d.titulo || d.title || 'Eito';
  e.waitUntil(self.registration.showNotification(titulo, {
    body: d.texto || d.body || '',
    icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-192.png',
    tag: 'eito-avisos',
    renotify: true,
    data: { link: d.link || '/' },
  }));
});

// Tocar no aviso abre o Eito (ou traz para frente, se já estiver aberto).
self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  const link = (e.notification.data && e.notification.data.link) || '/';
  e.waitUntil((async () => {
    const abertas = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const c of abertas) {
      if ('focus' in c) return c.focus();
    }
    return clients.openWindow(link);
  })());
});
