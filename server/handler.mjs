import { readFile } from 'node:fs/promises';
import { randomBytes, randomUUID, timingSafeEqual } from 'node:crypto';
import { readManifest, inside, digest, allowed } from './storage.mjs';
import { open } from './crypto.mjs';

class HttpError extends Error { constructor(status, code) { super(code); this.status = status; this.code = code; } }
const headers = { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer' };
const json = (payload, status = 200) => Response.json(payload, { status, headers });
const publicGame = g => ({ id: g.id, name: g.name, version: g.version, placeIds: g.placeIds });
const place = v => typeof v === 'string' && /^[1-9][0-9]{0,19}$/.test(v);

async function readBody(request) {
  if (!(request.headers.get('content-type') || '').startsWith('application/json')) throw new HttpError(415, 'JSON_REQUIRED');
  const reader = request.body?.getReader();
  if (!reader) throw new HttpError(400, 'INVALID_JSON');
  let size = 0; const chunks = [];
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > 4096) { await reader.cancel(); throw new HttpError(413, 'BODY_TOO_LARGE'); }
      chunks.push(value);
    }
    const data = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error('Not an object');
    return data;
  } catch (err) { if (err instanceof HttpError) throw err; throw new HttpError(400, 'INVALID_JSON'); }
}

export function createHandler({ root, store, sourceKey, adminSecret, now = Date.now, log = console.error }) {
  function admin(request) {
    if (!adminSecret || adminSecret.length < 32) throw new HttpError(503, 'ADMIN_NOT_CONFIGURED');
    const value = request.headers.get('authorization') || '';
    const token = value.startsWith('Bearer ') ? value.slice(7) : '';
    if (token.length > 256 || !timingSafeEqual(Buffer.from(digest(token), 'hex'), Buffer.from(digest(adminSecret), 'hex'))) throw new HttpError(401, 'AUTH_REQUIRED');
  }
  return async function handle(request) {
    try {
      const url = new URL(request.url), action = url.searchParams.get('action') || 'health';
      if (action === 'health' && request.method === 'GET') return json({ ok: true, service: 'LuckHub' });
      const ip = request.headers.get('x-real-ip') || request.headers.get('x-forwarded-for')?.split(',')[0]?.trim() || 'local';
      const max = action === 'check' ? 10 : 120;
      if (!await store.rateLimit(`${action}:${ip}`, max, 60)) throw new HttpError(429, 'RATE_LIMITED');
      if (action === 'games' && request.method === 'GET') {
        return json({ games: (await readManifest(root)).games.map(publicGame) });
      }
      if (action === 'create-key' && request.method === 'POST') {
        admin(request);
        const data = await readBody(request);
        const days = data.days ?? 30;
        if (!Number.isInteger(days) || days < 1 || days > 3650 || (data.label !== undefined && (typeof data.label !== 'string' || data.label.length > 80))) throw new HttpError(400, 'INVALID_REQUEST');
        const games = data.games ?? ['*'];
        const validIds = new Set((await readManifest(root)).games.map(g => g.id));
        if (!Array.isArray(games) || !games.length || games.some(g => typeof g !== 'string' || (g !== '*' && !validIds.has(g)))) throw new HttpError(400, 'INVALID_GAME_SCOPE');
        const key = `LH-${randomBytes(24).toString('base64url')}`;
        const record = { id: randomUUID(), hash: digest(key), label: data.label || '', games,
          enabled: true, createdAt: new Date(now()).toISOString(), expiresAt: new Date(now() + days * 86400000).toISOString() };
        await store.createLicense(record);
        return json({ id: record.id, key, games, expiresAt: record.expiresAt }, 201);
      }
      if (action === 'revoke-key' && request.method === 'POST') {
        admin(request); const data = await readBody(request);
        if (typeof data.id !== 'string' || !/^[a-f0-9-]{36}$/.test(data.id)) throw new HttpError(400, 'INVALID_REQUEST');
        if (!await store.revokeLicense(data.id)) throw new HttpError(404, 'KEY_NOT_FOUND');
        return json({ revoked: true });
      }
      if (action === 'check' && request.method === 'POST') {
        const data = await readBody(request);
        if (typeof data.key !== 'string' || data.key.length > 256 || !place(data.placeId)) throw new HttpError(400, 'INVALID_REQUEST');
        const game = (await readManifest(root)).games.find(g => g.placeIds.includes(data.placeId));
        if (!game) throw new HttpError(404, 'UNSUPPORTED_GAME');
        const hash = digest(data.key.trim()), license = await store.getLicense(hash);
        if (!allowed(license, game.id, now())) throw new HttpError(401, 'KEY_REJECTED');
        const token = randomBytes(32).toString('base64url');
        const expiresAt = Math.min(now() + 60000, license.expiresAt === null ? Infinity : Date.parse(license.expiresAt));
        const ttl = Math.max(1, Math.ceil((expiresAt - now()) / 1000));
        await store.putSession(token, { keyHash: hash, gameId: game.id, placeId: data.placeId, expiresAt }, ttl);
        return json({ token, expiresAt, game: publicGame(game) });
      }
      if (action === 'module' && request.method === 'GET') {
        const token = /^Bearer ([A-Za-z0-9_-]{43})$/.exec(request.headers.get('authorization') || '')?.[1];
        if (!token) throw new HttpError(401, 'AUTH_REQUIRED');
        const session = await store.consumeSession(token); // Atomic storage claim: concurrent replay cannot succeed twice.
        if (!session || session.expiresAt <= now()) throw new HttpError(401, 'SESSION_EXPIRED');
        if (url.searchParams.get('game') !== session.gameId || url.searchParams.get('placeId') !== session.placeId) throw new HttpError(403, 'WRONG_GAME');
        const license = await store.getLicense(session.keyHash);
        if (!allowed(license, session.gameId, now())) throw new HttpError(401, 'KEY_REJECTED');
        const game = (await readManifest(root)).games.find(g => g.id === session.gameId && g.placeIds.includes(session.placeId));
        if (!game) throw new HttpError(404, 'UNSUPPORTED_GAME');
        const envelope = JSON.parse(await readFile(inside(root, game.artifact), 'utf8'));
        const key = typeof sourceKey === 'function' ? await sourceKey() : sourceKey;
        return new Response(open(envelope, key, game), { status: 200, headers: { ...headers, 'Content-Type': 'text/plain; charset=utf-8' } });
      }
      throw new HttpError(404, 'NOT_FOUND');
    } catch (err) {
      if (!(err instanceof HttpError)) log('LuckHub request failed; check service configuration and artifacts.');
      return json({ error: err instanceof HttpError ? err.code : 'SERVICE_UNAVAILABLE' }, err instanceof HttpError ? err.status : 503);
    }
  };
}
