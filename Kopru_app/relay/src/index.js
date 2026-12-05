import { DurableObject } from 'cloudflare:workers';

// Oda adı: iki cihazın anahtarlarından türeyen 32 bayt (64 hex). Yalnız o
// iki cihaz hesaplayabilir; tahmin edilemez.
const PATH = /^\/v1\/([0-9a-f]{64})$/;
const ROLES = new Set(['host', 'phone']);

// Köprü'nün en büyük çerçevesi ~64 KB dosya parçası; pay bırakıldı.
const MAX_FRAME = 256 * 1024;

// --- Kötüye kullanım sınırları ---
// Cloudflare her gelen 20 mesajı 1 istek sayar; kota mesaj sayısıyla
// ölçülür. Günler UTC'ye göre (Türkiye'de 03:00'te) sıfırlanır.
export const LIMITS = {
  // Bir telefon–bilgisayar çifti: ~1 saat kesintisiz touchpad ya da birkaç
  // GB dosya. Normal kullanım bunun çok altında.
  roomMessages: 300_000,
  roomBytes: 4 * 1024 ** 3,
  // Tek IP (IPv6'da /64): çok oda açarak oda sınırını aşmaya karşı. Mobil
  // operatörlerde birçok kişi aynı IP'yi paylaşabildiği için geniş.
  ipMessages: 1_000_000,
  // Bütün sunucu: ücretli planda faturayı sınırlar (~1M istek ≈ 0,15 $).
  globalMessages: 20_000_000,
  // Bağlantı başına saniyede (touchpad ~60-120, dosya ~50).
  perSecond: 400,
  // Sayaçlar her bu kadar mesajda bir ortak sayaca yazılır.
  reportEvery: 20_000,
};

/// Yerel denemede küçük sınırlar: wrangler dev --var TEST_LIMITS:'{...}'
function limits(env) {
  return env.TEST_LIMITS ? { ...LIMITS, ...JSON.parse(env.TEST_LIMITS) } : LIMITS;
}

// İstemcinin tanıdığı kapanış kodları.
const QUOTA = 4029; // günlük sınır doldu
const FLOOD = 4008; // çok hızlı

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
    const ip = clientKey(req);
    const { success } = await env.CONNECTS.limit({ key: ip });
    if (!success) return refuse(FLOOD, 'slow down');
    const L = limits(env);
    const [ipOver, globalOver] = await Promise.all([
      meter(env, `ip:${ip}`).over(L.ipMessages),
      meter(env, 'global').over(L.globalMessages),
    ]);
    if (ipOver || globalOver) return refuse(QUOTA, 'quota');

    const headers = new Headers(req.headers);
    headers.set('X-Kopru-Ip', ip);
    return env.ROOMS.get(env.ROOMS.idFromName(m[1])).fetch(
      new Request(req, { headers }),
    );
  },
};

/// Sınırı aşan istemciye: bağlantıyı açıp nedenini kodla söyleyip kapatır
/// (HTTP hata kodunu WebSocket istemcileri göremez).
function refuse(code, reason) {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  server.close(code, reason);
  return new Response(null, { status: 101, webSocket: client });
}

/// IPv4 olduğu gibi; IPv6'nın ilk 64 biti (bir abonenin bloğu).
function clientKey(req) {
  const ip = req.headers.get('CF-Connecting-IP') ?? 'local';
  return ip.includes(':') ? ip.split(':').slice(0, 4).join(':') : ip;
}

function meter(env, name) {
  return env.METERS.get(env.METERS.idFromName(name));
}

function today() {
  return new Date().toISOString().slice(0, 10);
}

/// Günlük sayaç (IP ya da bütün sunucu).
export class Meter extends DurableObject {
  async add(messages) {
    const day = today();
    const s = (await this.ctx.storage.get('s')) ?? {};
    const total = (s.day === day ? s.messages : 0) + messages;
    await this.ctx.storage.put('s', { day, messages: total });
    return total;
  }

  async over(limit) {
    const s = await this.ctx.storage.get('s');
    return s?.day === today() && s.messages >= limit;
  }
}

/// Bir bilgisayar–telefon çifti. En çok bir "host" ve bir "phone" bağlantısı
/// tutar; ikisi de gelince "relay:ready" yollar ve çerçeveleri karşıya
/// taşır. Biri ayrılınca öteki de kapatılır, iki taraf yeniden bağlanır.
/// Hibernation API: boş beklerken ücret (süre) yazılmaz. Bağlantı başına
/// sayaçlar soketin ekinde (attachment) durur: uykuda kaybolmaz.
export class Room extends DurableObject {
  // Saniyelik hız penceresi; uykuda sıfırlanması sorun değil.
  rate = new WeakMap();

  async fetch(req) {
    const role = new URL(req.url).searchParams.get('role');
    const ip = req.headers.get('X-Kopru-Ip') ?? 'local';
    if (await this.roomOver()) return refuse(QUOTA, 'quota');

    const old = this.open(role);
    for (const ws of old) {
      // Yerine yenisi geldi: kapanışı karşı tarafı düşürmesin...
      ws.serializeAttachment({ ...this.info(ws), replaced: true });
      ws.close(4000, 'replaced');
    }
    // ...ama süren oturum eski bağlantıyla kurulmuştu: karşı taraf da
    // baştan bağlansın.
    if (old.length) for (const ws of this.open(other(role))) ws.close(4001, 'gone');

    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server, [role]);
    server.serializeAttachment({ ip, n: 0, bytes: 0 });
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
    if (this.flooding(ws)) {
      ws.close(FLOOD, 'slow down');
      return;
    }
    // Rol ve sayaç await'ten önce okunur: sonrasında soket kapanmış olabilir.
    const peer = this.open(other(this.ctx.getTags(ws)[0]))[0];
    const a = this.info(ws);
    a.n++;
    a.bytes += size;
    ws.serializeAttachment(a);
    if (a.n >= limits(this.env).reportEvery && !(await this.report(ws, a))) {
      this.closeAll(QUOTA, 'quota');
      return;
    }
    if (peer?.readyState === WebSocket.OPEN) peer.send(msg);
  }

  async webSocketClose(ws) {
    await this.part(ws);
  }

  async webSocketError(ws) {
    await this.part(ws);
  }

  async part(ws) {
    const role = this.ctx.getTags(ws)[0];
    const a = this.info(ws);
    try {
      ws.close(1000, 'bye');
    } catch {
      // Zaten kapalı.
    }
    if (!a.replaced) {
      for (const peer of this.open(other(role))) peer.close(4001, 'gone');
    }
    await this.report(ws, a);
  }

  /// Soketin birikmiş sayacını oda, IP ve genel sayaçlara yazar. Sınırlar
  /// içindeyse true.
  async report(ws, a) {
    if (!a.n && !a.bytes) return true;
    const { n, bytes } = a;
    a.n = 0;
    a.bytes = 0;
    try {
      ws.serializeAttachment(a);
    } catch {
      // Kapanmış soket: ek yazılamaz, sayaç yine de aşağıda işlenir.
    }
    const day = today();
    const s = (await this.ctx.storage.get('s')) ?? {};
    const room =
      s.day === day
        ? { day, messages: s.messages + n, bytes: s.bytes + bytes }
        : { day, messages: n, bytes };
    await this.ctx.storage.put('s', room);
    const [ipTotal, globalTotal] = await Promise.all([
      meter(this.env, `ip:${a.ip}`).add(n),
      meter(this.env, 'global').add(n),
    ]);
    const L = limits(this.env);
    return (
      room.messages < L.roomMessages &&
      room.bytes < L.roomBytes &&
      ipTotal < L.ipMessages &&
      globalTotal < L.globalMessages
    );
  }

  async roomOver() {
    const s = await this.ctx.storage.get('s');
    const L = limits(this.env);
    return (
      s?.day === today() &&
      (s.messages >= L.roomMessages || s.bytes >= L.roomBytes)
    );
  }

  flooding(ws) {
    const now = Date.now();
    const r = this.rate.get(ws);
    if (!r || now - r.start >= 1000) {
      this.rate.set(ws, { start: now, count: 1 });
      return false;
    }
    return ++r.count > limits(this.env).perSecond;
  }

  closeAll(code, reason) {
    for (const ws of this.ctx.getWebSockets()) {
      try {
        ws.close(code, reason);
      } catch {
        // Zaten kapalı.
      }
    }
  }

  info(ws) {
    return ws.deserializeAttachment() ?? { ip: 'local', n: 0, bytes: 0 };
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
