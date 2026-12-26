/**
 * Typed REST API client for the PICPING FastAPI backend.
 */

const TOKEN_KEY = 'picping_auth_token';
const BASE_URL_KEY = 'picping_api_base_url';
const DEFAULT_BASE_URL =
  import.meta.env.VITE_API_BASE_URL || 'https://picping.onrender.com';

export function getApiBaseUrl(): string {
  return (localStorage.getItem(BASE_URL_KEY) || DEFAULT_BASE_URL).replace(/\/+$/, '');
}

export function setApiBaseUrl(url: string): void {
  const clean = url.trim().replace(/\/+$/, '');
  if (clean) {
    localStorage.setItem(BASE_URL_KEY, clean);
  } else {
    localStorage.removeItem(BASE_URL_KEY);
  }
}

export function getToken(): string | null {
  return localStorage.getItem(TOKEN_KEY);
}

export function setToken(token: string | null): void {
  if (token) {
    localStorage.setItem(TOKEN_KEY, token);
  } else {
    localStorage.removeItem(TOKEN_KEY);
  }
}

export interface User {
  id: string;
  email: string;
  display_name?: string | null;
}

export interface Room {
  id: string;
  code: string;
  name?: string | null;
  upload_permission: 'anyone' | 'creator_only';
  creator_id: string;
  created_at: string;
  is_creator: boolean;
  joined_at?: string;
}

export interface MatchedPhoto {
  photo_id: string;
  signed_url: string;
  similarity_score: number;
  encrypted: boolean;
  created_at: string;
  previewUrl?: string; // populated locally after decrypt or in preview mode
}

export interface RoomPhotoStatus {
  id: string;
  uploader_id: string;
  status: 'pending' | 'processing' | 'done' | 'failed';
  faces_detected: number;
  encrypted: boolean;
  created_at: string;
}

export interface RoomStats {
  members_count: number;
  total_photos: number;
  processed_photos: number;
  pending_photos: number;
  failed_photos: number;
  faces_detected: number;
  my_matches: number;
}

export interface FaceProfileStatus {
  enrolled: boolean;
  enrolled_at: string | null;
}

export interface DetectedEmbedding {
  embedding: number[];
  bbox_x: number;
  bbox_y: number;
  bbox_w: number;
  bbox_h: number;
  det_score?: number;
}

async function request<T>(path: string, init: RequestInit = {}): Promise<T> {
  const token = getToken();
  const headers = new Headers(init.headers || {});
  if (!headers.has('Content-Type') && !(init.body instanceof FormData)) {
    headers.set('Content-Type', 'application/json');
  }
  if (token) {
    headers.set('Authorization', `Bearer ${token}`);
  }

  const res = await fetch(`${getApiBaseUrl()}${path}`, { ...init, headers });
  if (!res.ok) {
    let msg = `Request failed (${res.status})`;
    try {
      const data = await res.json();
      if (typeof data?.detail === 'string') {
        msg = data.detail;
      } else if (Array.isArray(data?.detail)) {
        msg = data.detail.map((d: { msg?: string }) => d.msg || String(d)).join(' ');
      }
    } catch {
      // keep fallback message
    }
    throw new Error(msg);
  }
  if (res.status === 204) return undefined as T;
  return (await res.json()) as T;
}

export const api = {
  health: () => request<{ status: string; app?: string; version?: string }>('/health'),

  async signup(email: string, password: string, displayName: string): Promise<string> {
    const data = await request<{ access_token: string }>('/auth/signup', {
      method: 'POST',
      body: JSON.stringify({ email, password, display_name: displayName }),
    });
    setToken(data.access_token);
    return data.access_token;
  },

  async login(email: string, password: string): Promise<string> {
    const data = await request<{ access_token: string }>('/auth/login', {
      method: 'POST',
      body: JSON.stringify({ email, password }),
    });
    setToken(data.access_token);
    return data.access_token;
  },

  getMe: () => request<User>('/auth/me'),

  deleteAccount: (password: string) =>
    request<{ status: string; message: string }>('/auth/account', {
      method: 'DELETE',
      body: JSON.stringify({ password }),
    }),

  getMyRooms: () => request<Room[]>('/rooms/mine'),

  createRoom: (name: string | null, uploadPermission: 'anyone' | 'creator_only') =>
    request<Room>('/rooms', {
      method: 'POST',
      body: JSON.stringify({ name: name || null, upload_permission: uploadPermission }),
    }),

  joinRoom: (code: string, consentAccepted: boolean) =>
    request<Room>('/rooms/join', {
      method: 'POST',
      body: JSON.stringify({ code, consent_accepted: consentAccepted }),
    }),

  leaveRoom: (roomId: string) =>
    request<{ status: string; message: string }>(`/rooms/${roomId}/leave`, {
      method: 'DELETE',
    }),

  getRoomStats: (roomId: string) => request<RoomStats>(`/rooms/${roomId}/photos/stats`),

  getRoomPhotoStatuses: (roomId: string) =>
    request<RoomPhotoStatus[]>(`/rooms/${roomId}/photos`),

  getMyPhotos: (roomId: string) => request<MatchedPhoto[]>(`/rooms/${roomId}/photos/mine`),

  async detectEmbeddingsInRam(
    file: File,
  ): Promise<{ faces_detected: number; embeddings: DetectedEmbedding[] }> {
    const form = new FormData();
    form.append('file', file, file.name);
    return request<{ faces_detected: number; embeddings: DetectedEmbedding[] }>(
      '/face-profile/detect-embeddings',
      {
        method: 'POST',
        body: form,
      },
    );
  },

  async uploadEncryptedPhoto(
    roomId: string,
    encryptedBytes: Uint8Array,
    embeddings: DetectedEmbedding[] = [],
  ): Promise<RoomPhotoStatus> {
    const form = new FormData();
    const copy = new Uint8Array(encryptedBytes.byteLength);
    copy.set(encryptedBytes);
    form.append('file', new Blob([copy.buffer], { type: 'application/octet-stream' }), 'photo.enc');
    form.append('encrypted', 'true');
    form.append('embeddings_json', JSON.stringify(embeddings));
    return request<RoomPhotoStatus>(`/rooms/${roomId}/photos`, {
      method: 'POST',
      body: form,
    });
  },

  deletePhoto: (roomId: string, photoId: string) =>
    request<{ status: string }>(`/rooms/${roomId}/photos/${photoId}`, {
      method: 'DELETE',
    }),

  getFaceProfileStatus: () => request<FaceProfileStatus>('/face-profile/status'),

  async uploadFaceProfile(files: File[], consentAccepted: boolean): Promise<{ message: string }> {
    const form = new FormData();
    form.append('consent_accepted', String(consentAccepted));
    form.append('min_embeddings', '1');
    files.forEach((f) => form.append('files', f, f.name));
    return request<{ message: string }>('/face-profile/upload', {
      method: 'POST',
      body: form,
    });
  },

  deleteFaceProfile: () =>
    request<{ status: string; message: string }>('/face-profile', {
      method: 'DELETE',
    }),
};
