/**
 * Proxy Cloudflare Worker untuk APK Sankaku Fiz.
 *
 * Masalah yang diatasi: DNS sankakuapi.com ke-blok di HP Fiz
 * (SocketException "Failed host lookup", errno 7) walau VPN nyala,
 * sedangkan browser Brave di HP yang sama bisa resolve host itu
 * (Brave pakai DNS sendiri). Worker ini berjalan di domain
 * *.workers.dev (DNS-nya tidak diblokir), jadi APK bisa menjangkau
 * API lewat Worker sebagai fallback terakhir.
 *
 * Cara pakai (gratis, tanpa wrangler):
 * 1. Buka https://dash.cloudflare.com → Workers & Pages → Create → Worker.
 * 2. Hapus kode contoh, tempel seluruh file ini, Deploy.
 * 3. Salin URL Worker-nya (mis. https://sankaku-proxy.NAMA.workers.dev).
 * 4. Di APK: buka drawer (menu hamburger) → "URL Proxy" → tempel URL
 *    itu → Simpan. APK akan memakai proxy ini kalau semua host
 *    langsung gagal.
 *
 * Endpoint:
 * - GET /posts?lang=en&page=1&limit=20&tags=... → diteruskan ke
 *   host API (sankakuapi.com, lalu i.sankakuapi.com, lalu
 *   capi-v2.sankakucomplex.com), yang pertama balas 200 dengan
 *   JSON array post yang dipakai.
 * - GET /media?u=<url-asli-yang-di-encode> → meneruskan
 *   gambar/video (preview/sample/file) supaya media juga tidak
 *   kena blokir DNS. Hanya host yang diizinkan (daftar di bawah)
 *   yang diteruskan — URL lain ditolak 403.
 *
 * TIDAK ada kunci/token di sini. Worker ini hanya meneruskan
 * request GET publik (tamu anonim) — tidak ada login, tidak ada
 * data akun yang lewat sini.
 */

const API_HOSTS = [
  'https://sankakuapi.com',
  'https://i.sankakuapi.com',
  'https://capi-v2.sankakucomplex.com',
];

// Host media yang boleh diteruskan lewat /media. Semua domain ini
// milik Sankaku (CDN gambar/video). Domain lain ditolak.
const MEDIA_HOSTS = new Set([
  's.sankakucomplex.com',
  'v.sankakucomplex.com',
  'f.sankakucomplex.com',
  'a.sankakucomplex.com',
  'c.sankakucomplex.com',
  'sankakucomplex.com',
]);

const BROWSER_UA =
  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';

function corsHeaders() {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, OPTIONS',
    'Access-Control-Allow-Headers': 'Accept, Content-Type',
  };
}

function jsonError(message, status, code) {
  return new Response(
    JSON.stringify({ success: false, code: code || 'proxy_error', error: message }),
    {
      status,
      headers: { 'Content-Type': 'application/json', ...corsHeaders() },
    },
  );
}

export default {
  async fetch(request) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders() });
    }
    if (request.method !== 'GET') {
      return jsonError('Hanya GET yang didukung.', 405, 'method_not_allowed');
    }

    const url = new URL(request.url);

    if (url.pathname === '/posts') {
      // Teruskan query (lang/page/limit/tags) apa adanya ke host API.
      const upstream = new URL(url);
      for (const host of API_HOSTS) {
        try {
          upstream.protocol = new URL(host).protocol;
          upstream.host = new URL(host).host;
          const res = await fetch(upstream.toString(), {
            headers: {
              Accept: 'application/json',
              'User-Agent': BROWSER_UA,
              Referer: 'https://www.sankakucomplex.com/',
            },
          });
          if (res.status !== 200) continue;
          const body = await res.text();
          let parsed;
          try {
            parsed = JSON.parse(body);
          } catch {
            continue;
          }
          // Hanya terima JSON array post (bukan objek error).
          if (!Array.isArray(parsed)) continue;
          if (parsed.length === 0) continue; // coba host berikutnya
          return new Response(body, {
            status: 200,
            headers: {
              'Content-Type': 'application/json',
              'Cache-Control': 'no-store',
              ...corsHeaders(),
            },
          });
        } catch {
          // Host ini tidak bisa dijangkau — coba host berikutnya.
        }
      }
      return jsonError(
        'Semua host API gagal dijangkau dari Worker.',
        502,
        'all_hosts_failed',
      );
    }

    if (url.pathname === '/media') {
      const target = url.searchParams.get('u');
      if (!target) {
        return jsonError('Parameter u (URL media) wajib diisi.', 400, 'missing_u');
      }
      let targetUrl;
      try {
        targetUrl = new URL(target);
      } catch {
        return jsonError('URL media tidak valid.', 400, 'invalid_u');
      }
      if (!MEDIA_HOSTS.has(targetUrl.hostname)) {
        return jsonError('Host media tidak diizinkan.', 403, 'host_not_allowed');
      }
      try {
        const res = await fetch(targetUrl.toString(), {
          headers: { 'User-Agent': BROWSER_UA },
        });
        if (res.status !== 200) {
          return jsonError('Media tidak ditemukan di upstream.', res.status, 'upstream_error');
        }
        const headers = new Headers(res.headers);
        headers.set('Cache-Control', 'public, max-age=3600');
        headers.set('Access-Control-Allow-Origin', '*');
        return new Response(res.body, { status: 200, headers });
      } catch {
        return jsonError('Tidak bisa mengambil media dari upstream.', 502, 'media_fetch_failed');
      }
    }

    return jsonError(
      'Endpoint tidak dikenal. Pakai /posts atau /media?u=...',
      404,
      'not_found',
    );
  },
};
