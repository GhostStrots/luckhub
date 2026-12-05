import { readFile } from 'node:fs/promises';
import { resolve, relative, isAbsolute } from 'node:path';
import { createHash } from 'node:crypto';

export function inside(root, name) {
  const path = resolve(root, name);
  const rel = relative(resolve(root), path);
  if (!rel || rel.startsWith('..') || isAbsolute(rel)) throw new Error('Path outside project');
  return path;
}

export async function readManifest(root) {
  const manifest = JSON.parse(await readFile(inside(root, 'games.json'), 'utf8'));
  if (!Array.isArray(manifest.games)) throw new Error('Invalid games manifest');
  const ids = new Set(), places = new Set();
  for (const game of manifest.games) {
    if (!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(game.id) || ids.has(game.id)) throw new Error('Invalid or duplicate game ID');
    if (typeof game.name !== 'string' || !game.name || typeof game.version !== 'string' || !game.version) throw new Error('Missing game metadata');
    if (!Array.isArray(game.placeIds) || game.placeIds.length === 0) throw new Error('Missing place IDs');
    ids.add(game.id);
    for (const place of game.placeIds) {
      if (typeof place !== 'string' || !/^[1-9][0-9]{0,19}$/.test(place) || places.has(place)) throw new Error('Invalid or duplicate place ID');
      places.add(place);
    }
    inside(root, game.source);
    const artifact = inside(root, game.artifact);
    if (!relative(inside(root, 'release'), artifact) || relative(inside(root, 'release'), artifact).startsWith('..')) throw new Error('Artifact must be in release/');
  }
  return manifest;
}

export function digest(value) { return createHash('sha256').update(value).digest('hex'); }

export function allowed(key, gameId, now) {
  return key?.enabled === true && (key.expiresAt === null || Date.parse(key.expiresAt) > now) &&
    (key.games.includes('*') || key.games.includes(gameId));
}
