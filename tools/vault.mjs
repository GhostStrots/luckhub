import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { randomBytes } from 'node:crypto';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { readManifest, inside } from '../server/storage.mjs';
import { loadSourceKey, seal, open } from '../server/crypto.mjs';

const root = fileURLToPath(new URL('..', import.meta.url));
const [command, id, output] = process.argv.slice(2);
if (command === 'init') {
  await mkdir(inside(root, '.private'), { recursive: true, mode: 0o700 });
  try {
    await writeFile(inside(root, '.private/source.key'), randomBytes(32).toString('base64') + '\n', { flag: 'wx', mode: 0o600 });
    await writeFile(inside(root, '.private/admin.secret'), randomBytes(32).toString('base64url') + '\n', { flag: 'wx', mode: 0o600 });
    console.log('Created .private/source.key and .private/admin.secret. Keep both out of Git.');
  } catch (error) {
    if (error.code === 'EEXIST') throw new Error('Secrets already exist. They were not overwritten.');
    throw error;
  }
} else if (command === 'encrypt') {
  const key = await loadSourceKey(root), { games } = await readManifest(root);
  const selected = id ? games.filter(g => g.id === id) : games;
  if (!selected.length) throw new Error('Unknown game ID');
  for (const game of selected) {
    const source = await readFile(inside(root, game.source), 'utf8');
    const envelope = seal(source, key, game);
    await mkdir(dirname(inside(root, game.artifact)), { recursive: true });
    await writeFile(inside(root, game.artifact), JSON.stringify(envelope, null, 2) + '\n');
    if (open(envelope, key, game) !== source) throw new Error('Encryption verification failed');
    console.log(`Encrypted and verified ${game.id} (${game.version}).`);
  }
} else if (command === 'decrypt') {
  if (!id || !output) throw new Error('Usage: npm run vault -- decrypt GAME_ID OUTPUT_PATH');
  const { games } = await readManifest(root), game = games.find(g => g.id === id);
  if (!game) throw new Error('Unknown game ID');
  const envelope = JSON.parse(await readFile(inside(root, game.artifact), 'utf8'));
  const source = open(envelope, await loadSourceKey(root), game);
  // Exclusive create: decrypting cannot silently replace an existing source file.
  await writeFile(resolve(output), source, { flag: 'wx', mode: 0o600 });
  console.log(`Decrypted ${id} to the requested local file.`);
} else {
  console.log('Usage: npm run vault -- init | encrypt [GAME_ID] | decrypt GAME_ID OUTPUT_PATH');
  process.exitCode = 1;
}
