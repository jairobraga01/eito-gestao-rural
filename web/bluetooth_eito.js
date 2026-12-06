// Conexão direta com bastão e balança por Bluetooth de baixo consumo (BLE),
// pelo Web Bluetooth do Chrome (Android e computador). No iPhone o Safari não
// tem Web Bluetooth: lá continua o modo teclado (HID).
// Assina todas as características que mandam notificação (serviços seriais
// conhecidos e os genéricos) e entrega ao app cada linha recebida.
(function () {
  // Serviços "porta serial" mais comuns nos módulos usados por balanças e bastões.
  var SERVICOS = [
    '6e400001-b5a3-f393-e0a9-e50e24dcca9e', // Nordic UART
    '0000ffe0-0000-1000-8000-00805f9b34fb', // HM-10 / CC254x
    '0000fff0-0000-1000-8000-00805f9b34fb', // genérico chinês
    '0000ff00-0000-1000-8000-00805f9b34fb',
    '49535343-fe7d-4ae5-8fa9-9fafd205e455', // Microchip ISSC
    '0000181d-0000-1000-8000-00805f9b34fb', // Weight Scale
    '0000180f-0000-1000-8000-00805f9b34fb', // bateria (para mostrar)
    '0000180a-0000-1000-8000-00805f9b34fb'  // informações do aparelho
  ];
  var aparelho = null;
  var aoLer = null;
  var aoEstado = null;
  var resto = '';
  var decodificador = new TextDecoder('utf-8');

  function avisar(t) { try { if (aoEstado) aoEstado(t); } catch (e) {} }

  function receber(evento) {
    var v = evento.target.value;
    var bytes = new Uint8Array(v.buffer, v.byteOffset, v.byteLength);
    // Balança padrão BLE (0x2A9D): flags + peso em 0,005 kg.
    if (evento.target.uuid && evento.target.uuid.indexOf('00002a9d') === 0 && bytes.length >= 3) {
      var kg = (bytes[1] | (bytes[2] << 8)) * 0.005;
      entregar(kg.toFixed(1) + ' kg ST');
      return;
    }
    resto += decodificador.decode(bytes, { stream: true });
    var partes = resto.split(/[\r\n\x02\x03]+/);
    resto = partes.pop();
    partes.forEach(function (p) { if (p.trim()) entregar(p); });
    // Aparelho que não manda fim de linha: entrega o pedaço se ficar parado.
    if (resto.length > 64) { entregar(resto); resto = ''; }
  }

  function entregar(t) { try { if (aoLer) aoLer(t); } catch (e) {} }

  async function assinarTudo(servidor) {
    var assinadas = 0;
    var servicos = [];
    try { servicos = await servidor.getPrimaryServices(); } catch (e) { servicos = []; }
    for (var i = 0; i < servicos.length; i++) {
      var cars = [];
      try { cars = await servicos[i].getCharacteristics(); } catch (e) { continue; }
      for (var j = 0; j < cars.length; j++) {
        var c = cars[j];
        if (!(c.properties.notify || c.properties.indicate)) continue;
        try {
          await c.startNotifications();
          c.addEventListener('characteristicvaluechanged', receber);
          assinadas++;
        } catch (e) {}
      }
    }
    return assinadas;
  }

  window.eitoBle = {
    disponivel: function () { return !!(navigator.bluetooth && navigator.bluetooth.requestDevice); },
    conectado: function () { return !!(aparelho && aparelho.gatt && aparelho.gatt.connected); },
    // Abre a lista do navegador para escolher o aparelho. Devolve o nome.
    conectar: async function (leitura, estado) {
      aoLer = leitura;
      aoEstado = estado;
      if (!navigator.bluetooth) throw new Error('Este navegador não tem Bluetooth. Use o Chrome no Android ou no computador.');
      var d = await navigator.bluetooth.requestDevice({ acceptAllDevices: true, optionalServices: SERVICOS });
      aparelho = d;
      d.addEventListener('gattserverdisconnected', function () { avisar('desconectado'); });
      avisar('conectando');
      var servidor = await d.gatt.connect();
      var n = await assinarTudo(servidor);
      if (n === 0) {
        try { d.gatt.disconnect(); } catch (e) {}
        throw new Error('O aparelho conectou, mas não manda leituras por Bluetooth BLE. Use o modo teclado (HID).');
      }
      avisar('conectado');
      return d.name || 'Aparelho sem nome';
    },
    reconectar: async function () {
      if (!aparelho) return false;
      var servidor = await aparelho.gatt.connect();
      await assinarTudo(servidor);
      avisar('conectado');
      return true;
    },
    desconectar: function () {
      try { if (aparelho && aparelho.gatt.connected) aparelho.gatt.disconnect(); } catch (e) {}
      aparelho = null;
      avisar('desconectado');
    }
  };
})();

// Conexão por porta serial (Web Serial do Chrome): Bluetooth clássico (perfil
// SPP, o "COM" dos bastões e indicadores de balança) no Android (Chrome 137+)
// e no computador (Chrome 117+), e também cabo USB-serial no computador.
// O aparelho precisa estar pareado antes, nos Ajustes do Bluetooth.
(function () {
  var SPP = '00001101-0000-1000-8000-00805f9b34fb';
  var porta = null;
  var leitor = null;
  var aoLer = null;
  var aoEstado = null;
  var parar = false;

  function avisar(t) { try { if (aoEstado) aoEstado(t); } catch (e) {} }
  function entregar(t) { try { if (aoLer) aoLer(t); } catch (e) {} }

  function nomeDa(p) {
    try {
      var i = p.getInfo ? p.getInfo() : {};
      if (i.bluetoothServiceClassId) return 'Bluetooth (porta serial)';
      if (i.usbVendorId) return 'Cabo USB (porta serial)';
    } catch (e) {}
    return 'Porta serial';
  }

  async function lerSempre() {
    var decodificador = new TextDecoder('latin1');
    var resto = '';
    var ultimo = Date.now();
    while (porta && porta.readable && !parar) {
      leitor = porta.readable.getReader();
      try {
        while (true) {
          var r = await leitor.read();
          if (r.done) break;
          resto += decodificador.decode(r.value, { stream: true });
          var partes = resto.split(/[\r\n\x02\x03]+/);
          resto = partes.pop();
          partes.forEach(function (p) { if (p.trim()) entregar(p); });
          if (resto.length > 64) { entregar(resto); resto = ''; }
          ultimo = Date.now();
        }
      } catch (e) {
        // Erro de leitura (ruído no cabo): tenta de novo enquanto a porta existir.
      } finally {
        try { leitor.releaseLock(); } catch (e) {}
        leitor = null;
      }
      if (Date.now() - ultimo > 2000 && resto.trim()) { entregar(resto); resto = ''; }
    }
    if (!parar) avisar('desconectado');
  }

  window.eitoSerial = {
    disponivel: function () { return !!(navigator.serial && navigator.serial.requestPort); },
    conectado: function () { return !!(porta && porta.readable); },
    // Abre a lista do navegador (aparelhos pareados e cabos). Devolve o nome.
    conectar: async function (baud, leitura, estado) {
      aoLer = leitura;
      aoEstado = estado;
      if (!navigator.serial) throw new Error('Este navegador não tem porta serial. Use o Chrome atualizado no Android ou no computador.');
      var p = await navigator.serial.requestPort({ allowedBluetoothServiceClassIds: [SPP] });
      avisar('conectando');
      await p.open({ baudRate: baud || 9600 });
      porta = p;
      parar = false;
      lerSempre();
      avisar('conectado');
      return nomeDa(p);
    },
    desconectar: async function () {
      parar = true;
      try { if (leitor) await leitor.cancel(); } catch (e) {}
      try { if (porta) await porta.close(); } catch (e) {}
      porta = null;
      avisar('desconectado');
    }
  };
  if (navigator.serial && navigator.serial.addEventListener) {
    navigator.serial.addEventListener('disconnect', function (ev) {
      if (porta && ev.target === porta) { porta = null; avisar('desconectado'); }
    });
  }
})();
