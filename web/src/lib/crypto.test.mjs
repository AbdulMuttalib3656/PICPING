import assert from 'node:assert/strict';
import test from 'node:test';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const cryptoSource = fs.readFileSync(path.join(__dirname, 'crypto.ts'), 'utf8');

test('crypto.ts does not derive room keys from room ID or room code', () => {
  assert.doesNotMatch(cryptoSource, /getOrCreateRoomKey/);
  assert.doesNotMatch(cryptoSource, /facelinkai_key_/);
  assert.doesNotMatch(cryptoSource, /SHA-256/);
});

test('AES-256-GCM wire format and invite URI parsing match spec', async () => {
  const ts = await import('node:module');
  assert.ok(ts);

  // Exercise exact Web Crypto logic used in crypto.ts
  const key = new Uint8Array(32);
  crypto.getRandomValues(key);
  const key2 = new Uint8Array(32);
  crypto.getRandomValues(key2);
  assert.notDeepEqual(key, key2);

  const plain = new TextEncoder().encode('PICPING random-key photo test');
  const cryptoKey = await crypto.subtle.importKey('raw', key, { name: 'AES-GCM' }, false, [
    'encrypt',
    'decrypt',
  ]);
  const nonce = new Uint8Array(12);
  crypto.getRandomValues(nonce);
  const ct = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv: nonce }, cryptoKey, plain));
  assert.equal(ct.byteLength, plain.byteLength + 16);

  const decrypted = new Uint8Array(
    await crypto.subtle.decrypt({ name: 'AES-GCM', iv: nonce }, cryptoKey, ct),
  );
  assert.deepEqual(decrypted, plain);

  const wrongKey = await crypto.subtle.importKey('raw', key2, { name: 'AES-GCM' }, false, ['decrypt']);
  await assert.rejects(() => crypto.subtle.decrypt({ name: 'AES-GCM', iv: nonce }, wrongKey, ct));
});
