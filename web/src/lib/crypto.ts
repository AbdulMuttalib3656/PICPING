/**
 * Client-side AES-256-GCM encryption via the browser Web Crypto API.
 *
 * Wire format matches the PICPING Flutter app byte-for-byte:
 *   [12-byte random nonce] + [ciphertext] + [16-byte GCM auth tag]
 *
 * Room keys are strictly cryptographically random 256-bit values generated on
 * the creator's device and shared ONLY via invite link URI fragment
 * (#code=XXXXXX&key=BASE64URL) or QR code. Keys are never derived from room ID
 * or room code; a device without the key cannot encrypt or decrypt room photos.
 */

const NONCE_LEN = 12;
const KEY_PREFIX = 'picping_room_key_';

function toBase64Url(bytes: Uint8Array): string {
  let binary = '';
  bytes.forEach((b) => {
    binary += String.fromCharCode(b);
  });
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function fromBase64Url(input: string): Uint8Array {
  const normalized = input.replace(/-/g, '+').replace(/_/g, '/');
  const padded = normalized + '='.repeat((4 - (normalized.length % 4)) % 4);
  const binary = atob(padded);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) {
    out[i] = binary.charCodeAt(i);
  }
  return out;
}

export function generateRoomKey(): Uint8Array {
  const key = new Uint8Array(32);
  crypto.getRandomValues(key);
  return key;
}

export function saveRoomKey(roomId: string, key: Uint8Array): void {
  if (key.byteLength !== 32) {
    throw new Error('Room key must be exactly 32 bytes (256 bits).');
  }
  localStorage.setItem(`${KEY_PREFIX}${roomId}`, toBase64Url(key));
}

export function getRoomKey(roomId: string): Uint8Array | null {
  const raw = localStorage.getItem(`${KEY_PREFIX}${roomId}`);
  if (!raw) return null;
  try {
    const bytes = fromBase64Url(raw);
    return bytes.length === 32 ? bytes : null;
  } catch {
    return null;
  }
}

export function deleteRoomKey(roomId: string): void {
  localStorage.removeItem(`${KEY_PREFIX}${roomId}`);
}

export function formatKeyBase64(key: Uint8Array): string {
  return toBase64Url(key);
}

export function buildJoinUri(roomCode: string, key: Uint8Array): string {
  if (key.byteLength !== 32) {
    throw new Error('Room key must be exactly 32 bytes (256 bits).');
  }
  return `picping://join#code=${encodeURIComponent(roomCode)}&key=${toBase64Url(key)}`;
}

export function parseJoinUri(uriString: string): { roomCode: string; key: Uint8Array } | null {
  try {
    const trimmed = uriString.trim();
    const hashIdx = trimmed.indexOf('#');
    if (hashIdx === -1) return null;
    const prefix = trimmed.slice(0, hashIdx);
    if (prefix !== 'picping://join' && prefix !== 'facelinkai://join') {
      return null;
    }
    const params = new URLSearchParams(trimmed.slice(hashIdx + 1));
    const code = params.get('code');
    const keyB64 = params.get('key');
    if (!code || !/^\d{6}$/.test(code) || !keyB64) return null;
    const key = fromBase64Url(keyB64);
    if (key.length !== 32) return null;
    return { roomCode: code, key };
  } catch {
    return null;
  }
}

function asArrayBuffer(view: Uint8Array): ArrayBuffer {
  const copy = new Uint8Array(view.byteLength);
  copy.set(view);
  return copy.buffer;
}

export async function encryptBytes(plainBytes: Uint8Array, key: Uint8Array): Promise<Uint8Array> {
  if (key.byteLength !== 32) {
    throw new Error('AES-256 key must be 32 bytes.');
  }
  const cryptoKey = await crypto.subtle.importKey(
    'raw',
    asArrayBuffer(key),
    { name: 'AES-GCM' },
    false,
    ['encrypt'],
  );
  const nonce = new Uint8Array(NONCE_LEN);
  crypto.getRandomValues(nonce);

  // Web Crypto appends the 16-byte GCM authentication tag at the end of ciphertext
  const cipherWithTag = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: 'AES-GCM', iv: asArrayBuffer(nonce) },
      cryptoKey,
      asArrayBuffer(plainBytes),
    ),
  );
  const output = new Uint8Array(NONCE_LEN + cipherWithTag.byteLength);
  output.set(nonce, 0);
  output.set(cipherWithTag, NONCE_LEN);
  return output;
}

export async function decryptBytes(encryptedBlob: Uint8Array, key: Uint8Array): Promise<Uint8Array> {
  if (key.byteLength !== 32) {
    throw new Error('AES-256 key must be 32 bytes.');
  }
  if (encryptedBlob.byteLength < NONCE_LEN + 16) {
    throw new Error('Encrypted blob is too short.');
  }
  const cryptoKey = await crypto.subtle.importKey(
    'raw',
    asArrayBuffer(key),
    { name: 'AES-GCM' },
    false,
    ['decrypt'],
  );
  const nonce = encryptedBlob.subarray(0, NONCE_LEN);
  const cipherWithTag = encryptedBlob.subarray(NONCE_LEN);

  const plain = await crypto.subtle.decrypt(
    { name: 'AES-GCM', iv: asArrayBuffer(nonce) },
    cryptoKey,
    asArrayBuffer(cipherWithTag),
  );
  return new Uint8Array(plain);
}
