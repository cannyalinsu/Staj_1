import { DurableObject } from 'cloudflare:workers';

// Oda adı: iki cihazın anahtarlarından türeyen 32 bayt (64 hex). Yalnız o
// iki cihaz hesaplayabilir; tahmin edilemez.
const PATH = /^\/v1\/([0-9a-f]{64})$/;
const ROLES = new Set(['host', 'phone']);

// Köprü'nün en büyük çerçevesi ~64 KB dosya parçası; pay bırakıldı.
const MAX_FRAME = 256 * 1024;

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const m = url.pathname.match(PATH);
    const role = url.searchParams.get('role');
    if (!m || !ROLES.has(role)) {
      return new Response('Köprü aracı sunucusu', { status: 404 });
    }
    if (req.headers.get('Upgrade') !== 'websocket') {
      return new Response('WebSocket gerekli', { status: 426 });
    }
    // Tarayıcılar her zaman Origin yollar, Köprü yollamaz: web sayfaları
    // sunucuyu kendi işleri için kullanamaz.
    if (req.headers.get('Origin')) {
      return new Response(null, { status: 403 });
    }
    return env.ROOMS.get(env.ROOMS.idFromName(m[1])).fetch(req);
  },
};

/// Bir bilgisayar–telefon çifti. En çok bir "host" ve bir "phone" bağlantısı
/// tutar; ikisi de gelince "relay:ready" yollar ve çerçeveleri karşıya
/// taşır. Biri ayrılınca öteki de kapatılır, iki taraf yeniden bağlanır.
/// Hibernation API: boş beklerken ücret (süre) yazılmaz.
export class Room extends DurableObject {
  async fetch(req) {
    const role = new URL(req.url).searchParams.get('role');
    const old = this.open(role);
    for (const ws of old) {
      // Yerine yenisi geldi: kapanışı karşı tarafı düşürmesin...
      ws.serializeAttachment({ replaced: true });
      ws.close(4000, 'replaced');
    }
    // ...ama süren oturum eski bağlantıyla kurulmuştu: karşı taraf da
    // baştan bağlansın.
    if (old.length) for (const ws of this.open(other(role))) ws.close(4001, 'gone');

    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server, [role]);
    if (this.open(other(role)).length) {
      for (const ws of this.open('host')) ws.send('relay:ready');
      for (const ws of this.open('phone')) ws.send('relay:ready');
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, msg) {
    const size = typeof msg === 'string' ? msg.length : msg.byteLength;
    if (size > MAX_FRAME) {
      ws.close(1009, 'too big');
      return;
    }
    const peer = this.open(other(this.ctx.getTags(ws)[0]))[0];
    if (peer) peer.send(msg);
  }

  async webSocketClose(ws) {
    this.part(ws);
  }

  async webSocketError(ws) {
    this.part(ws);
  }

  part(ws) {
    try {
      ws.close(1000, 'bye');
    } catch {
      // Zaten kapalı.
    }
    if (ws.deserializeAttachment()?.replaced) return;
    for (const peer of this.open(other(this.ctx.getTags(ws)[0]))) {
      peer.close(4001, 'gone');
    }
  }

  open(role) {
    return this.ctx
      .getWebSockets(role)
      .filter((ws) => ws.readyState === WebSocket.OPEN);
  }
}

function other(role) {
  return role === 'host' ? 'phone' : 'host';
}
