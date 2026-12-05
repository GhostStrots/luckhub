import { get, put, BlobError, BlobPreconditionFailedError } from '@vercel/blob';
import { digest } from './storage.mjs';

// The SDK's error subclasses retain name="Error"; use their actual types.
const conflict = error => error instanceof BlobPreconditionFailedError ||
  (error instanceof BlobError && error.message.startsWith('Vercel Blob: This blob already exists,'));

// Consistent private reads and ETag-conditional writes make state safe across Functions.
export class BlobStore {
  constructor({ token, storeId, namespace = 'luckhub', client = { get, put }, now = Date.now } = {}) {
    this.auth = { ...(token ? { token } : {}), ...(storeId ? { storeId } : {}) };
    this.namespace = namespace; this.client = client; this.now = now;
  }
  static fromEnv() {
    if (!process.env.BLOB_READ_WRITE_TOKEN && !process.env.BLOB_STORE_ID) throw new Error('Private Blob storage is not configured');
    return new BlobStore({ token: process.env.BLOB_READ_WRITE_TOKEN, storeId: process.env.BLOB_STORE_ID,
      namespace: process.env.LUCKHUB_NAMESPACE || 'luckhub' });
  }
  path(type, id) { return `${this.namespace}/${type}/${id}.json`; }
  async read(path) {
    const response = await this.client.get(path, { access: 'private', useCache: false, ...this.auth, abortSignal: AbortSignal.timeout(8000) });
    if (!response) return null;
    if (response.statusCode !== 200 || !response.stream || !response.blob?.etag) throw new Error('Invalid private storage response');
    return { value: await new Response(response.stream).json(), etag: response.blob.etag };
  }
  async write(path, value, { etag, ttlDays } = {}) {
    return this.client.put(path, JSON.stringify(value), { access: 'private', addRandomSuffix: false,
      allowOverwrite: Boolean(etag), ...(etag ? { ifMatch: etag } : {}), ...(ttlDays ? { ttlDays } : {}),
      contentType: 'application/json', ...this.auth, abortSignal: AbortSignal.timeout(8000) });
  }
  async getLicense(hash) { return (await this.read(this.path('licenses', hash)))?.value || null; }
  async createLicense(record) {
    await this.write(this.path('licenses', record.hash), record);
    await this.write(this.path('key-ids', record.id), { hash: record.hash });
  }
  async revokeLicense(id) {
    const index = await this.read(this.path('key-ids', id));
    if (!index) return false;
    const path = this.path('licenses', index.value.hash);
    for (let attempt = 0; attempt < 3; attempt++) {
      const record = await this.read(path);
      if (!record) return false;
      if (!record.value.enabled) return true;
      try { await this.write(path, { ...record.value, enabled: false }, { etag: record.etag }); return true; }
      catch (error) { if (!conflict(error)) throw error; }
    }
    throw new Error('Concurrent license update');
  }
  async putSession(token, session) {
    await this.write(this.path('sessions', digest(token)), { ...session, used: false }, { ttlDays: 1 });
  }
  async consumeSession(token) {
    const path = this.path('sessions', digest(token)), record = await this.read(path);
    if (!record || record.value.used) return null;
    try {
      await this.write(path, { ...record.value, used: true }, { etag: record.etag, ttlDays: 1 });
      return record.value;
    } catch (error) { if (conflict(error)) return null; throw error; }
  }
  async rateLimit(subject, max, seconds) {
    const bucket = Math.floor(this.now() / (seconds * 1000));
    const path = this.path('rate', digest(`${subject}:${bucket}`));
    for (let attempt = 0; attempt < 5; attempt++) {
      const record = await this.read(path), count = record?.value.count || 0;
      if (count >= max) return false;
      try { await this.write(path, { count: count + 1 }, { etag: record?.etag, ttlDays: 1 }); return true; }
      catch (error) { if (!conflict(error)) throw error; }
    }
    return false; // Fail closed rather than permit a burst during contention.
  }
}
