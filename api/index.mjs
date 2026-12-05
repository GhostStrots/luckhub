import { createHandler } from '../server/handler.mjs';
import { BlobStore } from '../server/blob-store.mjs';
import { loadSourceKey } from '../server/crypto.mjs';

async function handle(request) {
  try {
    const root = process.cwd();
    const store = BlobStore.fromEnv();
    const handler = createHandler({ root, store, sourceKey: () => loadSourceKey(root),
      adminSecret: process.env.LUCKHUB_ADMIN_SECRET });
    return await handler(request);
  } catch {
    console.error('LuckHub: required server environment variables are missing or invalid.');
    return Response.json({ error: 'SERVICE_NOT_CONFIGURED' }, { status: 503, headers: { 'Cache-Control': 'no-store' } });
  }
}
export { handle as GET, handle as POST };
