import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { inside } from './storage.mjs';

export async function loadSourceKey(root) {
  const encoded = process.env.LUCKHUB_SOURCE_KEY || (await readFile(inside(root, '.private/source.key'), 'utf8')).trim();
  if (!/^[A-Za-z0-9+/]{43}=$/.test(encoded)) throw new Error('Source key must be 32 bytes in base64');
  const key = Buffer.from(encoded, 'base64');
  if (key.length !== 32) throw new Error('Source key must be 32 bytes');
  return key;
}

function metadata(game) { return Buffer.from(JSON.stringify({ gameId: game.id, version: game.version })); }

export function seal(source, key, game) {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', key, iv);
  cipher.setAAD(metadata(game));
  const encrypted = Buffer.concat([cipher.update(source, 'utf8'), cipher.final()]);
  return { format: 'luckhub-aes-gcm-v1', gameId: game.id, version: game.version,
    iv: iv.toString('base64'), tag: cipher.getAuthTag().toString('base64'), ciphertext: encrypted.toString('base64') };
}

export function open(envelope, key, game) {
  if (envelope.format !== 'luckhub-aes-gcm-v1' || envelope.gameId !== game.id || envelope.version !== game.version) throw new Error('Artifact does not match game/version');
  const iv = Buffer.from(envelope.iv, 'base64'), tag = Buffer.from(envelope.tag, 'base64');
  if (iv.length !== 12 || tag.length !== 16) throw new Error('Invalid encrypted artifact');
  const decipher = createDecipheriv('aes-256-gcm', key, iv);
  decipher.setAAD(metadata(game));
  decipher.setAuthTag(tag);
  return Buffer.concat([decipher.update(Buffer.from(envelope.ciphertext, 'base64')), decipher.final()]).toString('utf8');
}
