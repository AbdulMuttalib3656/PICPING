import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  AlertCircle,
  ArrowLeft,
  ArrowRight,
  CheckCircle2,
  Copy,
  Download,
  Eye,
  EyeOff,
  Home,
  Image as ImageIcon,
  KeyRound,
  Lock,
  LogOut,
  Menu,
  Plus,
  RefreshCw,
  ScanFace,
  Shield,
  ShieldCheck,
  Sparkles,
  Trash2,
  Upload,
  Users,
  X,
} from 'lucide-react';
import {
  api,
  getToken,
  setToken,
  type FaceProfileStatus,
  type MatchedPhoto,
  type Room,
  type RoomPhotoStatus,
  type RoomStats,
  type User,
} from './lib/api';
import {
  buildJoinUri,
  decryptBytes,
  encryptBytes,
  formatKeyBase64,
  generateRoomKey,
  getRoomKey,
  parseJoinUri,
  saveRoomKey,
} from './lib/crypto';

type View = 'auth' | 'dashboard' | 'create' | 'join' | 'room' | 'privacy';
type RoomTab = 'gallery' | 'upload' | 'share';

function makePreviewPhoto(title: string, c1: string, c2: string): string {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 480">
    <defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="${c1}"/><stop offset="100%" stop-color="${c2}"/>
    </linearGradient></defs>
    <rect width="640" height="480" fill="url(#g)"/>
    <circle cx="510" cy="110" r="140" fill="rgba(255,255,255,0.12)"/>
    <circle cx="130" cy="390" r="160" fill="rgba(255,255,255,0.09)"/>
    <circle cx="265" cy="195" r="48" fill="rgba(255,255,255,0.92)"/>
    <path d="M180 350c12-62 42-92 85-92s73 30 85 92z" fill="rgba(255,255,255,0.92)"/>
    <circle cx="385" cy="210" r="40" fill="rgba(255,228,218,0.88)"/>
    <path d="M318 350c10-52 34-76 67-76s57 24 67 76z" fill="rgba(255,228,218,0.88)"/>
    <rect x="206" y="138" width="118" height="118" rx="18" fill="none" stroke="#ff6b5a" stroke-width="5" stroke-dasharray="28 18"/>
    <rect x="28" y="28" width="210" height="40" rx="20" fill="rgba(19,16,46,0.42)"/>
    <text x="48" y="53" fill="#ffffff" font-family="Plus Jakarta Sans,sans-serif" font-size="16" font-weight="700">${title}</text>
    <text x="32" y="446" fill="rgba(255,255,255,0.86)" font-family="Plus Jakarta Sans,sans-serif" font-size="14" font-weight="600">Preview photo · AES-256-GCM decrypted locally</text>
  </svg>`;
  return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
}

const DEMO_USER: User = {
  id: 'demo-user-01',
  email: 'alex@picping.local',
  display_name: 'Alex Morgan',
};

const DEMO_ROOMS: Room[] = [
  {
    id: 'demo-room-aurora',
    code: '482910',
    name: 'Aurora Fest 2026',
    upload_permission: 'anyone',
    creator_id: 'demo-user-01',
    created_at: '2026-12-20T18:30:00Z',
    is_creator: true,
  },
  {
    id: 'demo-room-summit',
    code: '731044',
    name: 'Design Summit',
    upload_permission: 'creator_only',
    creator_id: 'demo-user-01',
    created_at: '2026-12-12T10:00:00Z',
    is_creator: true,
  },
  {
    id: 'demo-room-reunion',
    code: '205819',
    name: 'Alumni Homecoming',
    upload_permission: 'anyone',
    creator_id: 'other-user',
    created_at: '2026-11-28T20:15:00Z',
    is_creator: false,
  },
];

const DEMO_STATS: RoomStats = {
  members_count: 14,
  total_photos: 24,
  processed_photos: 23,
  pending_photos: 1,
  failed_photos: 0,
  faces_detected: 68,
  my_matches: 3,
};

const DEMO_PHOTOS: MatchedPhoto[] = [
  {
    photo_id: 'demo-p1',
    signed_url: '',
    similarity_score: 0.89,
    encrypted: true,
    created_at: '2026-12-21T01:12:00Z',
    previewUrl: makePreviewPhoto('Main Stage · 89%', '#3b2fc9', '#ff6b5a'),
  },
  {
    photo_id: 'demo-p2',
    signed_url: '',
    similarity_score: 0.84,
    encrypted: true,
    created_at: '2026-12-21T00:45:00Z',
    previewUrl: makePreviewPhoto('Group Shot · 84%', '#2a1fa8', '#7a5cff'),
  },
  {
    photo_id: 'demo-p3',
    signed_url: '',
    similarity_score: 0.78,
    encrypted: true,
    created_at: '2026-12-20T23:20:00Z',
    previewUrl: makePreviewPhoto('Afterparty · 78%', '#ff6b5a', '#4a3fe0'),
  },
];

const DEMO_STATUSES: RoomPhotoStatus[] = [
  {
    id: 'demo-s1',
    uploader_id: 'demo-user-01',
    status: 'done',
    faces_detected: 4,
    encrypted: true,
    created_at: '2026-12-21T01:12:00Z',
  },
  {
    id: 'demo-s2',
    uploader_id: 'demo-user-01',
    status: 'done',
    faces_detected: 7,
    encrypted: true,
    created_at: '2026-12-21T00:45:00Z',
  },
  {
    id: 'demo-s3',
    uploader_id: 'other-user',
    status: 'processing',
    faces_detected: 0,
    encrypted: true,
    created_at: '2026-12-21T01:28:00Z',
  },
];

export default function App() {
  const [view, setView] = useState<View>('auth');
  const [demoMode, setDemoMode] = useState(false);
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);

  // Auth
  const [authTab, setAuthTab] = useState<'login' | 'signup'>('login');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [user, setUser] = useState<User | null>(null);

  // Rooms
  const [rooms, setRooms] = useState<Room[]>([]);
  const [activeRoom, setActiveRoom] = useState<Room | null>(null);
  const [roomTab, setRoomTab] = useState<RoomTab>('gallery');
  const [roomKey, setRoomKey] = useState<Uint8Array | null>(null);
  const [inviteKeyDraft, setInviteKeyDraft] = useState('');
  const [showKey, setShowKey] = useState(false);
  const [roomStats, setRoomStats] = useState<RoomStats | null>(null);
  const [matchedPhotos, setMatchedPhotos] = useState<MatchedPhoto[]>([]);
  const [photoStatuses, setPhotoStatuses] = useState<RoomPhotoStatus[]>([]);
  const [lightboxPhoto, setLightboxPhoto] = useState<MatchedPhoto | null>(null);

  // Create / Join forms
  const [newRoomName, setNewRoomName] = useState('');
  const [newRoomPerm, setNewRoomPerm] = useState<'anyone' | 'creator_only'>('anyone');
  const [joinInput, setJoinInput] = useState('');
  const [joinConsent, setJoinConsent] = useState(false);

  // Face profile & privacy
  const [faceStatus, setFaceStatus] = useState<FaceProfileStatus>({
    enrolled: false,
    enrolled_at: null,
  });
  const [enrollConsent, setEnrollConsent] = useState(false);
  const [matchBeforeEncrypt, setMatchBeforeEncrypt] = useState(true);
  const [uploadStep, setUploadStep] = useState<string | null>(null);
  const [deletePassword, setDeletePassword] = useState('');
  const photoInputRef = useRef<HTMLInputElement | null>(null);
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const [challengeActive, setChallengeActive] = useState(false);
  const [challengeToken, setChallengeToken] = useState<string | null>(null);
  const [challengePoses, setChallengePoses] = useState<string[]>([]);
  const [challengeFrames, setChallengeFrames] = useState<Blob[]>([]);

  const initials = useMemo(() => {
    const label = user?.display_name || user?.email || 'P';
    return label.trim().charAt(0).toUpperCase();
  }, [user]);

  const clearAlerts = () => {
    setNotice(null);
    setSuccess(null);
  };

  const loadWorkspace = useCallback(async () => {
    const [me, myRooms, fp] = await Promise.all([
      api.getMe(),
      api.getMyRooms(),
      api.getFaceProfileStatus(),
    ]);
    setUser(me);
    setRooms(myRooms);
    setFaceStatus(fp);
  }, []);

  // Restore session on mount (or support ?preview=1&view=... for quick previews)
  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    if (params.get('preview') === '1') {
      const targetView = (params.get('view') as View) || 'dashboard';
      const targetTab = (params.get('tab') as RoomTab) || 'gallery';
      enterDemoMode(targetView, targetTab);
      return;
    }

    const token = getToken();
    if (!token) return;
    loadWorkspace()
      .then(() => setView('dashboard'))
      .catch(() => {
        setToken(null);
        setView('auth');
      });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const enterDemoMode = (targetView: View = 'dashboard', targetTab: RoomTab = 'gallery') => {
    clearAlerts();
    setDemoMode(true);
    setUser(DEMO_USER);
    setRooms(DEMO_ROOMS);
    setActiveRoom(DEMO_ROOMS[0]);
    setRoomKey(generateRoomKey());
    setRoomStats(DEMO_STATS);
    setMatchedPhotos(DEMO_PHOTOS);
    setPhotoStatuses(DEMO_STATUSES);
    setFaceStatus({ enrolled: true, enrolled_at: '2026-12-18T14:20:00Z' });
    setRoomTab(targetTab);
    setView(targetView);
  };

  const openRoom = async (room: Room) => {
    clearAlerts();
    setActiveRoom(room);
    setRoomTab('gallery');
    setShowKey(false);
    setView('room');

    if (demoMode) {
      setRoomKey(generateRoomKey());
      setRoomStats(DEMO_STATS);
      setMatchedPhotos(DEMO_PHOTOS);
      setPhotoStatuses(DEMO_STATUSES);
      return;
    }

    setBusy(true);
    try {
      const key = getRoomKey(room.id);
      setRoomKey(key);
      setInviteKeyDraft('');
      const [stats, statuses, matches] = await Promise.all([
        api.getRoomStats(room.id),
        api.getRoomPhotoStatuses(room.id),
        api.getMyPhotos(room.id),
      ]);
      setRoomStats(stats);
      setPhotoStatuses(statuses);

      if (!key) {
        setMatchedPhotos([]);
        return;
      }

      // Decrypt matched photos client-side with Web Crypto AES-256-GCM
      const hydrated = await Promise.all(
        matches.map(async (m) => {
          try {
            const resp = await fetch(m.signed_url);
            if (!resp.ok) return m;
            const raw = new Uint8Array(await resp.arrayBuffer());
            const plain = m.encrypted ? await decryptBytes(raw, key) : raw;
            const copy = new Uint8Array(plain.byteLength);
            copy.set(plain);
            const url = URL.createObjectURL(new Blob([copy.buffer], { type: 'image/jpeg' }));
            return { ...m, previewUrl: url };
          } catch {
            return m;
          }
        }),
      );
      setMatchedPhotos(hydrated);
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Failed to load room details.');
    } finally {
      setBusy(false);
    }
  };

  const handleAuthSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    clearAlerts();
    if (!email.trim() || !password) {
      setNotice('Please enter your email and password.');
      return;
    }
    if (authTab === 'signup' && (!displayName.trim() || password.length < 8)) {
      setNotice('Enter your name and a password of at least 8 characters.');
      return;
    }

    setBusy(true);
    try {
      setDemoMode(false);
      if (authTab === 'signup') {
        await api.signup(email.trim(), password, displayName.trim());
      } else {
        await api.login(email.trim(), password);
      }
      await loadWorkspace();
      setView('dashboard');
      setPassword('');
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Authentication failed.');
    } finally {
      setBusy(false);
    }
  };

  const handleCreateRoom = async (e: React.FormEvent) => {
    e.preventDefault();
    clearAlerts();
    if (demoMode) {
      const created: Room = {
        id: `demo-${Date.now()}`,
        code: String(Math.floor(100000 + Math.random() * 900000)),
        name: newRoomName.trim() || 'New Event Room',
        upload_permission: newRoomPerm,
        creator_id: DEMO_USER.id,
        created_at: new Date().toISOString(),
        is_creator: true,
      };
      setRooms([created, ...rooms]);
      setNewRoomName('');
      setSuccess('Created preview room with a fresh AES-256 room key.');
      await openRoom(created);
      return;
    }

    setBusy(true);
    try {
      const created = await api.createRoom(newRoomName.trim() || null, newRoomPerm);
      const key = generateRoomKey();
      saveRoomKey(created.id, key);
      setNewRoomName('');
      await loadWorkspace();
      await openRoom(created);
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Could not create room.');
    } finally {
      setBusy(false);
    }
  };

  const handleJoinRoom = async (e: React.FormEvent) => {
    e.preventDefault();
    clearAlerts();
    const raw = joinInput.trim();
    const parsedUri = parseJoinUri(raw);
    const code = parsedUri ? parsedUri.roomCode : raw;
    if (!/^\d{6}$/.test(code)) {
      setNotice('Enter a valid 6-digit room code or paste a PICPING join link.');
      return;
    }
    if (!joinConsent) {
      setNotice('You must accept the biometric face-matching consent notice to join.');
      return;
    }

    if (demoMode) {
      setSuccess(`Joined room ${code} in preview mode.`);
      setJoinInput('');
      setJoinConsent(false);
      await openRoom(DEMO_ROOMS[0]);
      return;
    }

    setBusy(true);
    try {
      const joined = await api.joinRoom(code, true);
      if (parsedUri) {
        saveRoomKey(joined.id, parsedUri.key);
      } else {
        setSuccess(
          'Joined room membership. Ask the creator for the invite link to unlock or upload photos.',
        );
      }
      setJoinInput('');
      setJoinConsent(false);
      await loadWorkspace();
      await openRoom(joined);
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Could not join room.');
    } finally {
      setBusy(false);
    }
  };

  const handleImportRoomKey = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!activeRoom) return;
    clearAlerts();
    const parsed = parseJoinUri(inviteKeyDraft.trim());
    if (!parsed) {
      setNotice('Invalid invite link. Paste a full picping://join#code=...&key=... link.');
      return;
    }
    if (parsed.roomCode !== activeRoom.code) {
      setNotice(`That invite link is for room ${parsed.roomCode}, not ${activeRoom.code}.`);
      return;
    }
    saveRoomKey(activeRoom.id, parsed.key);
    setInviteKeyDraft('');
    setSuccess('Room key saved on this device. Decrypting matched photos…');
    await openRoom(activeRoom);
  };

  const handlePhotoUpload = async (files: FileList | null) => {
    if (!files || files.length === 0 || !activeRoom) return;
    clearAlerts();

    if (demoMode) {
      setSuccess(
        `Preview mode: encrypted ${files.length} file(s) with AES-256-GCM locally (no network upload).`,
      );
      return;
    }

    const key = roomKey;
    if (!key) {
      setNotice(
        'Room key missing on this device. Paste the invite link from the room creator first.',
      );
      return;
    }

    setBusy(true);
    try {
      let uploaded = 0;
      let totalFaces = 0;
      const list = Array.from(files);
      for (let i = 0; i < list.length; i += 1) {
        const file = list[i];
        let embeddings: Awaited<ReturnType<typeof api.detectEmbeddingsInRam>>['embeddings'] = [];
        if (matchBeforeEncrypt) {
          setUploadStep(`Analyzing faces (${i + 1}/${list.length})…`);
          try {
            const det = await api.detectEmbeddingsInRam(file);
            embeddings = det.embeddings || [];
            totalFaces += embeddings.length;
          } catch {
            embeddings = [];
          }
        }
        setUploadStep(`Encrypting with AES-256-GCM (${i + 1}/${list.length})…`);
        const plain = new Uint8Array(await file.arrayBuffer());
        const encrypted = await encryptBytes(plain, key);
        setUploadStep(`Uploading encrypted blob (${i + 1}/${list.length})…`);
        await api.uploadEncryptedPhoto(activeRoom.id, encrypted, embeddings);
        uploaded += 1;
      }
      setSuccess(
        `Encrypted & uploaded ${uploaded} photo${uploaded === 1 ? '' : 's'}${
          matchBeforeEncrypt ? ` (${totalFaces} face${totalFaces === 1 ? '' : 's'} detected in RAM for matching)` : ''
        }.`,
      );
      await openRoom(activeRoom);
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Upload failed.');
    } finally {
      setBusy(false);
      setUploadStep(null);
      if (photoInputRef.current) photoInputRef.current.value = '';
    }
  };

  const stopChallengeCamera = () => {
    streamRef.current?.getTracks().forEach((t) => t.stop());
    streamRef.current = null;
    if (videoRef.current) videoRef.current.srcObject = null;
    setChallengeActive(false);
    setChallengeToken(null);
    setChallengePoses([]);
    setChallengeFrames([]);
  };

  useEffect(() => {
    return () => {
      streamRef.current?.getTracks().forEach((t) => t.stop());
    };
  }, []);

  const poseLabel = (pose: string) => {
    if (pose === 'center') return 'Look straight at the camera';
    if (pose === 'turn_left') return 'Turn your head clearly to the left';
    if (pose === 'turn_right') return 'Turn your head clearly to the right';
    return pose;
  };

  const handleStartLiveChallenge = async () => {
    clearAlerts();
    if (!enrollConsent) {
      setNotice('Please confirm biometric consent before starting the live selfie challenge.');
      return;
    }
    if (demoMode) {
      setFaceStatus({ enrolled: true, enrolled_at: new Date().toISOString() });
      setSuccess('Preview mode: live selfie challenge simulated (no camera uploaded).');
      return;
    }
    if (!navigator.mediaDevices?.getUserMedia) {
      setNotice('Camera API unavailable in this browser. Use HTTPS or the mobile app.');
      return;
    }

    setBusy(true);
    try {
      const challenge = await api.getEnrollmentChallenge();
      const stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: 'user', width: { ideal: 640 }, height: { ideal: 480 } },
        audio: false,
      });
      streamRef.current = stream;
      setChallengeToken(challenge.challenge_token);
      setChallengePoses(challenge.poses);
      setChallengeFrames([]);
      setChallengeActive(true);
      setTimeout(() => {
        if (videoRef.current) {
          videoRef.current.srcObject = stream;
          void videoRef.current.play();
        }
      }, 50);
    } catch (err) {
      stopChallengeCamera();
      setNotice(err instanceof Error ? err.message : 'Could not start live selfie challenge.');
    } finally {
      setBusy(false);
    }
  };

  const handleCaptureChallengeFrame = async () => {
    const video = videoRef.current;
    if (!video || !challengeToken) return;
    clearAlerts();
    const canvas = document.createElement('canvas');
    canvas.width = video.videoWidth || 640;
    canvas.height = video.videoHeight || 480;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    ctx.drawImage(video, 0, 0, canvas.width, canvas.height);

    const blob = await new Promise<Blob | null>((resolve) =>
      canvas.toBlob((b) => resolve(b), 'image/jpeg', 0.9),
    );
    if (!blob) {
      setNotice('Failed to capture camera frame. Please try again.');
      return;
    }

    const nextFrames = [...challengeFrames, blob];
    setChallengeFrames(nextFrames);

    if (nextFrames.length >= challengePoses.length) {
      const tokenToSend = challengeToken;
      setBusy(true);
      try {
        const res = await api.uploadFaceProfile(nextFrames, true, tokenToSend);
        const status = await api.getFaceProfileStatus();
        setFaceStatus(status);
        setSuccess(res.message);
      } catch (err) {
        setNotice(err instanceof Error ? err.message : 'Live selfie challenge failed.');
      } finally {
        stopChallengeCamera();
        setBusy(false);
      }
    }
  };

  const handleDeleteFaceProfile = async () => {
    clearAlerts();
    if (demoMode) {
      setFaceStatus({ enrolled: false, enrolled_at: null });
      setSuccess('Preview mode: face profile removed.');
      return;
    }
    setBusy(true);
    try {
      await api.deleteFaceProfile();
      setFaceStatus({ enrolled: false, enrolled_at: null });
      setSuccess('Face profile permanently deleted.');
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Could not delete face profile.');
    } finally {
      setBusy(false);
    }
  };

  const handleLeaveRoom = async () => {
    if (!activeRoom) return;
    clearAlerts();
    if (demoMode) {
      setRooms(rooms.filter((r) => r.id !== activeRoom.id));
      setActiveRoom(null);
      setView('dashboard');
      setSuccess('Preview mode: consent withdrawn and room left.');
      return;
    }
    setBusy(true);
    try {
      await api.leaveRoom(activeRoom.id);
      setActiveRoom(null);
      await loadWorkspace();
      setView('dashboard');
      setSuccess('Consent withdrawn, room left, and match records deleted.');
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Could not leave room.');
    } finally {
      setBusy(false);
    }
  };

  const handleLogout = () => {
    setToken(null);
    setDemoMode(false);
    setUser(null);
    setRooms([]);
    setActiveRoom(null);
    setDrawerOpen(false);
    clearAlerts();
    setView('auth');
  };

  const handleDeleteAccount = async (e: React.FormEvent) => {
    e.preventDefault();
    clearAlerts();
    if (demoMode) {
      setNotice('Account deletion is disabled in preview mode.');
      return;
    }
    if (!deletePassword) {
      setNotice('Enter your password to confirm account deletion.');
      return;
    }
    setBusy(true);
    try {
      await api.deleteAccount(deletePassword);
      setDeletePassword('');
      handleLogout();
      setSuccess('Account and all associated data permanently deleted.');
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Could not delete account.');
    } finally {
      setBusy(false);
    }
  };

  const copyText = (text: string, msg: string) => {
    navigator.clipboard?.writeText(text).then(
      () => setSuccess(msg),
      () => setNotice('Could not copy automatically — please copy manually.'),
    );
  };

  const canUpload =
    activeRoom && (activeRoom.upload_permission === 'anyone' || activeRoom.is_creator);
  const joinUri = activeRoom && roomKey ? buildJoinUri(activeRoom.code, roomKey) : '';

  return (
    <div className="app-shell">
      {/* Topbar */}
      <header className="topbar">
        {view !== 'auth' && (
          <button
            className="icon-button menu-button"
            aria-label="Open menu"
            onClick={() => setDrawerOpen(true)}
          >
            <Menu size={20} />
          </button>
        )}
        <button
          className="brand"
          onClick={() => {
            clearAlerts();
            setView(user ? 'dashboard' : 'auth');
          }}
        >
          <img className="brand-mark-svg" src="/picping-logo.svg" alt="PICPING logo" />
          <div className="brand-word">
            <strong>PIC</strong>
            <span>PING</span>
            <small>YOUR FACE. YOUR PHOTOS.</small>
          </div>
        </button>

        <div className="topbar-right">
          {demoMode && (
            <span className="preview-banner">
              <Sparkles size={13} /> Preview mode
            </span>
          )}
          <div className="status-pill">
            <span className="dot" />
            {demoMode ? 'Demo workspace' : 'AES-256-GCM storage'}
          </div>
          {user && (
            <button
              className="avatar"
              aria-label="Privacy & face profile"
              onClick={() => {
                clearAlerts();
                setView('privacy');
              }}
            >
              {initials}
            </button>
          )}
        </div>
      </header>

      {/* Drawer */}
      {drawerOpen && (
        <>
          <button
            className="scrim"
            aria-label="Close menu"
            onClick={() => setDrawerOpen(false)}
          />
          <aside className="drawer">
            <div className="drawer-head">
              <span className="muted-label">PICPING MENU</span>
              <button className="icon-button" onClick={() => setDrawerOpen(false)}>
                <X size={18} />
              </button>
            </div>
            {user && (
              <div className="drawer-user">
                <div className="avatar large">{initials}</div>
                <div>
                  <strong>{user.display_name || 'Member'}</strong>
                  <small>{user.email}</small>
                </div>
              </div>
            )}
            <button
              className={`drawer-item ${view === 'dashboard' ? 'selected' : ''}`}
              onClick={() => {
                setView('dashboard');
                setDrawerOpen(false);
              }}
            >
              <Home size={18} /> Workspace
            </button>
            <button
              className={`drawer-item ${view === 'create' ? 'selected' : ''}`}
              onClick={() => {
                setView('create');
                setDrawerOpen(false);
              }}
            >
              <Plus size={18} /> Create Room
            </button>
            <button
              className={`drawer-item ${view === 'join' ? 'selected' : ''}`}
              onClick={() => {
                setView('join');
                setDrawerOpen(false);
              }}
            >
              <KeyRound size={18} /> Join with Code
            </button>
            <button
              className={`drawer-item ${view === 'privacy' ? 'selected' : ''}`}
              onClick={() => {
                setView('privacy');
                setDrawerOpen(false);
              }}
            >
              <ShieldCheck size={18} /> Face Profile &amp; Privacy
            </button>

            <div className="drawer-bottom">
              <div className="privacy-mini">
                <Lock size={16} />
                <div>
                  Encrypted photo storage
                  <br />
                  <small>Room keys stay in your browser</small>
                </div>
              </div>
              <button className="drawer-item logout" onClick={handleLogout}>
                <LogOut size={18} /> Sign out
              </button>
            </div>
          </aside>
        </>
      )}

      <main className="main-content">
        {notice && (
          <div className="notice" role="alert">
            <AlertCircle size={17} />
            <span>{notice}</span>
            <button onClick={() => setNotice(null)} aria-label="Dismiss">
              <X size={15} />
            </button>
          </div>
        )}
        {success && (
          <div className="success-banner" role="status">
            <CheckCircle2 size={17} />
            <span style={{ flex: 1 }}>{success}</span>
            <button
              onClick={() => setSuccess(null)}
              style={{ border: 0, background: 'transparent', color: 'inherit' }}
            >
              <X size={15} />
            </button>
          </div>
        )}

        {/* 1. AUTH / WELCOME */}
        {view === 'auth' && (
          <section className="welcome-grid">
            <div className="welcome-art">
              <div className="orb orb-a" />
              <div className="orb orb-b" />
              <div className="scene">
                <div className="stack-card c1">
                  <div className="ph ph1" />
                </div>
                <div className="stack-card c2">
                  <div className="ph ph2" />
                </div>
                <div className="stack-card c3">
                  <div className="ph ph3">
                    <div className="sil" />
                    <div className="vf">
                      <i />
                      <i />
                      <i />
                      <i />
                    </div>
                  </div>
                  <div className="card-foot">
                    <b>Aurora Fest · Main stage</b>
                    <small>AES-256-GCM decrypted on device</small>
                  </div>
                </div>
                <div className="ping-chip">
                  <span className="ping-dot" /> 3 matched photos
                </div>
              </div>
              <div className="floating-card">
                <div className="mini-icon">
                  <Shield size={18} />
                </div>
                <div>
                  <b>Your photos, your keys</b>
                  <small>Web sends photo in RAM to detect faces</small>
                </div>
              </div>
            </div>

            <div className="auth-panel">
              <div className="eyebrow">
                <span /> PRIVACY-FIRST PHOTO DISCOVERY
              </div>
              <h1>
                Your moments.
                <br />
                <em>Your photos.</em>
              </h1>
              <p className="lead">
                Find every event photo you appear in without scrolling through an album.
                Encrypted on your device with AES-256-GCM and matched with ArcFace embeddings.
              </p>

              <div className="auth-card">
                <div className="tabs">
                  <button
                    type="button"
                    className={authTab === 'login' ? 'active' : ''}
                    onClick={() => {
                      setAuthTab('login');
                      clearAlerts();
                    }}
                  >
                    Log in
                  </button>
                  <button
                    type="button"
                    className={authTab === 'signup' ? 'active' : ''}
                    onClick={() => {
                      setAuthTab('signup');
                      clearAlerts();
                    }}
                  >
                    Sign up
                  </button>
                </div>

                <form onSubmit={handleAuthSubmit}>
                  {authTab === 'signup' && (
                    <label>
                      Display name
                      <input
                        type="text"
                        placeholder="Alex Morgan"
                        value={displayName}
                        onChange={(e) => setDisplayName(e.target.value)}
                      />
                    </label>
                  )}
                  <label>
                    Email address
                    <input
                      type="email"
                      placeholder="you@example.com"
                      value={email}
                      onChange={(e) => setEmail(e.target.value)}
                    />
                  </label>
                  <label>
                    Password
                    <input
                      type="password"
                      placeholder={
                        authTab === 'signup' ? 'At least 8 characters' : 'Enter your password'
                      }
                      value={password}
                      onChange={(e) => setPassword(e.target.value)}
                    />
                  </label>
                  <button className="btn primary full" type="submit" disabled={busy}>
                    {busy
                      ? 'Please wait…'
                      : authTab === 'login'
                        ? 'Log in securely'
                        : 'Create account'}
                    <ArrowRight size={15} />
                  </button>
                </form>

                <div className="auth-divider">or explore the interface first</div>
                <button
                  type="button"
                  className="btn secondary full"
                  onClick={() => enterDemoMode('dashboard')}
                >
                  <Sparkles size={14} /> Open interactive preview
                </button>

                <p className="auth-foot">
                  <Lock size={11} /> Room keys stay in your browser URI fragment — never sent to
                  servers.
                </p>
              </div>

              <div className="feature-row">
                <div>
                  <span>
                    <Lock />
                  </span>
                  <b>AES-256-GCM</b>
                  <small>client-side encryption</small>
                </div>
                <div>
                  <span>
                    <ScanFace />
                  </span>
                  <b>ArcFace 512-d</b>
                  <small>multi-angle matching</small>
                </div>
                <div>
                  <span>
                    <ShieldCheck />
                  </span>
                  <b>Consent first</b>
                  <small>server-enforced gates</small>
                </div>
              </div>
            </div>
          </section>
        )}

        {/* 2. DASHBOARD */}
        {view === 'dashboard' && (
          <section>
            <div className="page-heading">
              <div>
                <div className="eyebrow">
                  <span /> PICPING WORKSPACE
                </div>
                <h1>
                  Welcome back, <em>{user?.display_name?.split(' ')[0] || 'friend'}.</em>
                </h1>
                <p>
                  Your encrypted event rooms, face profile status, and matched photos in one calm
                  workspace.
                </p>
              </div>
              <div className="heading-actions">
                <button className="btn secondary" onClick={() => setView('join')}>
                  <KeyRound size={15} /> Join Room
                </button>
                <button className="btn primary" onClick={() => setView('create')}>
                  <Plus size={15} /> Create Room
                </button>
              </div>
            </div>

            <div className="hero-strip">
              <div>
                <div className="hero-kicker">ENCRYPTED PHOTO STORAGE · SERVER-SIDE MATCHING</div>
                <h2>
                  Every memory,
                  <br />
                  <em>closer to you.</em>
                </h2>
                <p>
                  Create a room or join with a 6-digit code. Only photos matched to your face
                  appear in your private gallery, decrypted directly in your browser.
                </p>
                <div className="hero-buttons">
                  <button className="btn light" onClick={() => setView('create')}>
                    <Plus size={15} /> Create Room
                  </button>
                  <button className="btn secondary" onClick={() => setView('privacy')}>
                    <ScanFace size={15} />{' '}
                    {faceStatus.enrolled ? 'Face ID active' : 'Enroll Face ID'}
                  </button>
                </div>
              </div>
              <div className="hero-illustration">
                <div className="orbit" />
                <div className="orbit orbit-2" />
                <div className="memory-card">
                  <div className="memory-shapes">
                    <span />
                    <span />
                    <span />
                    <span />
                  </div>
                  <div className="memory-bottom">
                    <span>PRIVATE GALLERY</span>
                    <Lock size={14} />
                  </div>
                </div>
                <div className="float-chip chip-secure">
                  <ShieldCheck size={13} /> Encrypted blobs
                </div>
                <div className="float-chip chip-wifi">
                  <ScanFace size={13} /> 512-d ArcFace
                </div>
              </div>
            </div>

            <div className="section-title">
              <div>
                <h2>Your rooms</h2>
                <p>Events you created or joined</p>
              </div>
              <span className="count-chip">
                {rooms.length} room{rooms.length === 1 ? '' : 's'}
              </span>
            </div>

            {rooms.length === 0 ? (
              <div className="empty-state">
                <div className="empty-icon">
                  <ImageIcon size={24} />
                </div>
                <h3>No rooms yet</h3>
                <p>Create your first encrypted event room or join with a 6-digit code.</p>
                <div className="empty-actions">
                  <button className="btn primary" onClick={() => setView('create')}>
                    <Plus size={15} /> Create Room
                  </button>
                  <button className="btn secondary" onClick={() => setView('join')}>
                    <KeyRound size={15} /> Join Room
                  </button>
                </div>
              </div>
            ) : (
              <div className="event-grid">
                {rooms.map((room) => (
                  <button key={room.id} className="event-card" onClick={() => openRoom(room)}>
                    <div className="event-cover">
                      <span className="event-status">
                        <span className="dot" /> Active
                      </span>
                      <div className="cover-mark">
                        <ImageIcon size={22} />
                      </div>
                    </div>
                    <div className="event-card-body">
                      <div className="event-meta">
                        <span>{room.is_creator ? 'ORGANIZER' : 'GUEST'}</span>
                        <span>CODE {room.code}</span>
                      </div>
                      <h3>{room.name || `Room #${room.code}`}</h3>
                      <p>
                        {room.upload_permission === 'creator_only'
                          ? 'Only organizer can upload encrypted photos.'
                          : 'All room members can upload encrypted photos.'}
                      </p>
                      <div className="event-card-foot">
                        <span>
                          <Lock size={13} /> AES-256-GCM room
                        </span>
                        <ArrowRight size={14} />
                      </div>
                    </div>
                  </button>
                ))}
              </div>
            )}

            <div className="security-callout">
              <ShieldCheck size={20} />
              <div>
                <b>Privacy is enforced server-side and client-side.</b>
                <p>
                  Photos are encrypted before upload using your room&apos;s 256-bit key. Consent is
                  required before joining or enrolling, and can be withdrawn at any time.
                </p>
              </div>
            </div>
          </section>
        )}

        {/* 3. CREATE ROOM */}
        {view === 'create' && (
          <section>
            <div className="page-heading">
              <div>
                <div className="eyebrow">
                  <span /> NEW EVENT ROOM
                </div>
                <h1>Create a private room.</h1>
                <p>Generate a 6-digit invite code and a local 256-bit AES encryption key.</p>
              </div>
              <button className="btn secondary" onClick={() => setView('dashboard')}>
                <ArrowLeft size={15} /> Back
              </button>
            </div>

            <div className="form-layout">
              <form className="form-card" onSubmit={handleCreateRoom}>
                <h2>Room details</h2>
                <p className="subtext">Configure who can upload encrypted event photos.</p>
                <label>
                  Event name <span className="optional">OPTIONAL</span>
                  <input
                    type="text"
                    placeholder="Aurora Fest 2026"
                    value={newRoomName}
                    onChange={(e) => setNewRoomName(e.target.value)}
                  />
                </label>

                <label>Upload permissions</label>
                <div className="perm-toggle">
                  <button
                    type="button"
                    className={`perm-option ${newRoomPerm === 'anyone' ? 'active' : ''}`}
                    onClick={() => setNewRoomPerm('anyone')}
                  >
                    <b>Anyone in room</b>
                    <small>All consenting members can upload</small>
                  </button>
                  <button
                    type="button"
                    className={`perm-option ${newRoomPerm === 'creator_only' ? 'active' : ''}`}
                    onClick={() => setNewRoomPerm('creator_only')}
                  >
                    <b>Organizer only</b>
                    <small>Enforced by the FastAPI backend</small>
                  </button>
                </div>

                <div className="form-actions">
                  <button
                    type="button"
                    className="btn secondary"
                    onClick={() => setView('dashboard')}
                  >
                    Cancel
                  </button>
                  <button className="btn primary" type="submit" disabled={busy}>
                    <Plus size={15} /> {busy ? 'Creating…' : 'Create Room'}
                  </button>
                </div>
              </form>

              <aside className="side-note">
                <div className="side-note-icon">
                  <Lock size={20} />
                </div>
                <h3>Invite-only random room keys</h3>
                <p>
                  Your room&apos;s random 256-bit key is generated in your browser via Web Crypto
                  and shared only in the invite URI fragment. Note: when automatic matching is on,
                  web uploads send unencrypted photos to the server in RAM to compute embeddings
                  before discarding them, and the server stores 512-dim face embeddings for
                  matching.
                </p>
                <div className="note-line">
                  <ShieldCheck size={15} /> 12-byte random nonce per photo
                </div>
                <div className="note-line">
                  <KeyRound size={15} /> Shared via URI fragment (`#key=…`)
                </div>
              </aside>
            </div>
          </section>
        )}

        {/* 4. JOIN ROOM */}
        {view === 'join' && (
          <section className="join-wrap">
            <form className="join-card" onSubmit={handleJoinRoom}>
              <div className="join-icon">
                <KeyRound size={26} />
              </div>
              <h2>Join an event room</h2>
              <p>
                Enter the 6-digit room code or paste a full `picping://join#code=…&amp;key=…`
                invite link.
              </p>
              <label>
                Room code or invite URI
                <input
                  type="text"
                  className="room-input"
                  placeholder="482910"
                  value={joinInput}
                  onChange={(e) => setJoinInput(e.target.value)}
                />
              </label>

              <label className="consent-box">
                <input
                  type="checkbox"
                  checked={joinConsent}
                  onChange={(e) => setJoinConsent(e.target.checked)}
                />
                <span>
                  I consent to biometric face matching inside this room. Only my matched photos will
                  be accessible to me, and I can withdraw consent and leave at any time.
                </span>
              </label>

              <button className="btn primary full" type="submit" disabled={busy}>
                {busy ? 'Joining…' : 'Agree & Join Room'} <ArrowRight size={15} />
              </button>
              <button
                type="button"
                className="text-button"
                onClick={() => setView('dashboard')}
              >
                Back to workspace
              </button>
            </form>

            <aside className="join-info">
              <Shield size={20} />
              <div>
                <b>A code alone never exposes others&apos; photos.</b>
                <p>
                  Room membership only enables matching against your enrolled face vector. Downloads
                  are scoped server-side to your authenticated user ID.
                </p>
              </div>
            </aside>
          </section>
        )}

        {/* 5. ROOM WORKSPACE */}
        {view === 'room' && activeRoom && (
          <section>
            <div className="event-banner">
              <div className="event-banner-icon">
                <ImageIcon size={24} />
              </div>
              <div className="event-banner-info">
                <div className="eyebrow">
                  <span /> {activeRoom.is_creator ? 'ORGANIZER VIEW' : 'GUEST VIEW'} · CODE{' '}
                  {activeRoom.code}
                </div>
                <h2>{activeRoom.name || `Room #${activeRoom.code}`}</h2>
                <p>
                  {activeRoom.upload_permission === 'creator_only'
                    ? 'Organizer-only uploads'
                    : 'Anyone in room can upload'}{' '}
                  · Client-side AES-256-GCM encryption enabled
                </p>
              </div>
              <span className="event-status big">
                <span className="dot" /> Encrypted storage
              </span>
              <button className="btn secondary" onClick={() => setView('dashboard')}>
                <ArrowLeft size={14} /> Rooms
              </button>
            </div>

            {roomStats && (
              <div className="stats-strip" style={{ marginTop: 18 }}>
                <div className="stat-tile">
                  <small>Members</small>
                  <strong>{roomStats.members_count}</strong>
                </div>
                <div className="stat-tile">
                  <small>Uploaded Photos</small>
                  <strong>{roomStats.total_photos}</strong>
                </div>
                <div className="stat-tile">
                  <small>Faces Detected</small>
                  <strong>{roomStats.faces_detected}</strong>
                </div>
                <div className="stat-tile">
                  <small>My Matches</small>
                  <strong>{roomStats.my_matches}</strong>
                </div>
              </div>
            )}

            <div className="event-tabs">
              <button
                className={roomTab === 'gallery' ? 'active' : ''}
                onClick={() => setRoomTab('gallery')}
              >
                <ImageIcon size={15} /> My Matched Photos
              </button>
              <button
                className={roomTab === 'upload' ? 'active' : ''}
                onClick={() => setRoomTab('upload')}
              >
                <Upload size={15} /> Upload &amp; Status
              </button>
              <button
                className={roomTab === 'share' ? 'active' : ''}
                onClick={() => setRoomTab('share')}
              >
                <KeyRound size={15} /> Share &amp; Room Key
              </button>
            </div>

            {roomTab === 'gallery' && (
              <div>
                {!roomKey && !demoMode ? (
                  <form className="privacy-card" onSubmit={handleImportRoomKey}>
                    <div className="privacy-card-icon">
                      <KeyRound size={24} />
                    </div>
                    <h2>Room key required on this device</h2>
                    <p>
                      Room keys are generated randomly and are never derived from the room code. Ask
                      the room creator for the full invite link (`picping://join#code=…&amp;key=…`)
                      to unlock and decrypt matched photos or upload new ones.
                    </p>
                    <label style={{ marginTop: 14 }}>
                      Paste invite link
                      <input
                        type="text"
                        placeholder="picping://join#code=123456&key=..."
                        value={inviteKeyDraft}
                        onChange={(e) => setInviteKeyDraft(e.target.value)}
                      />
                    </label>
                    <button className="btn primary" type="submit" disabled={busy}>
                      <KeyRound size={15} /> Unlock room on this device
                    </button>
                  </form>
                ) : matchedPhotos.length === 0 ? (
                  <div className="empty-state">
                    <div className="empty-icon">
                      <ScanFace size={24} />
                    </div>
                    <h3>No matched photos yet</h3>
                    <p>
                      Make sure your face profile is enrolled, then upload photos or refresh once
                      matching completes.
                    </p>
                    <div className="empty-actions">
                      <button className="btn secondary" onClick={() => openRoom(activeRoom)}>
                        <RefreshCw size={14} /> Refresh
                      </button>
                      {canUpload && (
                        <button className="btn primary" onClick={() => setRoomTab('upload')}>
                          <Upload size={14} /> Upload Photos
                        </button>
                      )}
                    </div>
                  </div>
                ) : (
                  <div className="matched-grid">
                    {matchedPhotos.map((p) => (
                      <article key={p.photo_id} className="photo-card">
                        {p.previewUrl ? (
                          <img
                            src={p.previewUrl}
                            alt="Matched event photo"
                            onClick={() => setLightboxPhoto(p)}
                            style={{ cursor: 'pointer' }}
                          />
                        ) : (
                          <div
                            className="photo-placeholder"
                            style={{ display: 'grid', placeItems: 'center', color: '#3b2fc9' }}
                          >
                            <Lock size={28} />
                          </div>
                        )}
                        <div className="photo-card-foot">
                          <span className="match-badge">
                            <ScanFace size={12} /> {Math.round(p.similarity_score * 100)}% match
                          </span>
                          <span className="enc-pill">
                            <Lock size={11} /> AES-GCM
                          </span>
                        </div>
                      </article>
                    ))}
                  </div>
                )}
              </div>
            )}

            {roomTab === 'upload' && (
              <div className="event-content-grid">
                <div className="upload-panel">
                  <div className="panel-heading">
                    <div>
                      <h3>Encrypt &amp; Upload Photos</h3>
                      <p>Files are encrypted with AES-256-GCM before leaving your browser.</p>
                    </div>
                    <Lock size={18} />
                  </div>
                  <label className="drop-zone">
                    <div className="upload-icon">
                      <Upload size={22} />
                    </div>
                    <b>{canUpload ? 'Choose event photos' : 'Uploads restricted to organizer'}</b>
                    <small>
                      Each photo gets a random 12-byte nonce + 16-byte GCM tag. Only ciphertext is
                      stored in private Supabase Storage.
                    </small>
                    <input
                      ref={photoInputRef}
                      type="file"
                      accept="image/*"
                      multiple
                      disabled={!canUpload || (!roomKey && !demoMode) || busy}
                      onChange={(e) => handlePhotoUpload(e.target.files)}
                    />
                  </label>
                  <label className="consent-box" style={{ margin: '10px 0 12px' }}>
                    <input
                      type="checkbox"
                      checked={matchBeforeEncrypt}
                      onChange={(e) => setMatchBeforeEncrypt(e.target.checked)}
                    />
                    <span>
                      Enable automatic face matching for this upload (recommended). This sends
                      the unencrypted photo to the server temporarily in RAM to compute 512-dim
                      face embeddings, then discards it; only the AES-256-GCM encrypted photo is
                      stored.
                    </span>
                  </label>
                  <button
                    className="btn primary full"
                    disabled={!canUpload || (!roomKey && !demoMode) || busy}
                    onClick={() => photoInputRef.current?.click()}
                  >
                    <Upload size={15} />{' '}
                    {!roomKey && !demoMode
                      ? 'Unlock room key first'
                      : uploadStep || (busy ? 'Encrypting & uploading…' : 'Select photos')}
                  </button>
                </div>

                <div className="processing-panel">
                  <div className="panel-heading">
                    <div>
                      <h3>Room Processing Status</h3>
                      <p>Privacy-safe metadata only (no URLs exposed for unmatched photos).</p>
                    </div>
                    <RefreshCw
                      size={16}
                      style={{ cursor: 'pointer' }}
                      onClick={() => openRoom(activeRoom)}
                    />
                  </div>
                  <div className="status-list">
                    {photoStatuses.length === 0 ? (
                      <div>
                        <span className="status-bullet" />
                        <span>No photos uploaded yet</span>
                      </div>
                    ) : (
                      photoStatuses.map((s) => (
                        <div key={s.id} className="inventory-row">
                          <span
                            className={`status-bullet ${s.status === 'done' ? 'done' : ''}`}
                          />
                          <span>
                            <b>{s.encrypted ? 'Encrypted photo blob' : 'Photo'}</b>
                            <small>
                              {s.faces_detected} face{s.faces_detected === 1 ? '' : 's'} detected
                            </small>
                          </span>
                          <span className={`status-chip ${s.status}`}>{s.status}</span>
                        </div>
                      ))
                    )}
                  </div>
                </div>
              </div>
            )}

            {roomTab === 'share' && (
              <div>
                <div className="room-share">
                  <div>
                    <div className="eyebrow">
                      <span /> INVITE CODE
                    </div>
                    <h3>Share with event guests</h3>
                    <p>
                      Guests need this code plus biometric consent to join. Share the full invite
                      URI privately to transfer the room&apos;s encryption key.
                    </p>
                  </div>
                  <div className="room-code">
                    <span>{activeRoom.code}</span>
                    <button
                      className="btn secondary"
                      onClick={() => copyText(activeRoom.code, 'Room code copied!')}
                    >
                      <Copy size={14} /> Copy
                    </button>
                  </div>
                </div>

                <div className="privacy-card" style={{ marginTop: 18 }}>
                  <div className="panel-heading" style={{ marginBottom: 10 }}>
                    <div>
                      <h3>Room Encryption Key (URI Fragment)</h3>
                      <p>Never sent in HTTP requests — stored only in participant browsers.</p>
                    </div>
                    <button className="btn secondary" onClick={() => setShowKey(!showKey)}>
                      {showKey ? <EyeOff size={14} /> : <Eye size={14} />}{' '}
                      {showKey ? 'Hide' : 'Reveal'}
                    </button>
                  </div>
                  <div className="key-box">
                    {!roomKey
                      ? 'No room key stored on this device. Paste the invite link in the gallery tab.'
                      : showKey
                        ? formatKeyBase64(roomKey)
                        : '••••••••••••••••••••••••••••••••••••••••••••'}
                  </div>
                  <div className="inline-actions">
                    <button
                      className="btn primary"
                      disabled={!roomKey}
                      onClick={() => copyText(joinUri, 'Encrypted invite link copied!')}
                    >
                      <Copy size={14} /> Copy full invite URI
                    </button>
                    <button className="btn danger" onClick={handleLeaveRoom} disabled={busy}>
                      <Trash2 size={14} /> Withdraw consent &amp; leave room
                    </button>
                  </div>
                </div>
              </div>
            )}
          </section>
        )}

        {/* 6. FACE PROFILE & PRIVACY */}
        {view === 'privacy' && (
          <section>
            <div className="page-heading">
              <div>
                <div className="eyebrow">
                  <span /> BIOMETRIC CONTROLS &amp; PRIVACY
                </div>
                <h1>Face profile &amp; privacy.</h1>
                <p>Manage your enrolled face vector, backend endpoint, and account data.</p>
              </div>
              <button className="btn secondary" onClick={() => setView('dashboard')}>
                <ArrowLeft size={15} /> Workspace
              </button>
            </div>

            <div className="privacy-layout">
              <div className="privacy-card">
                <div className="privacy-card-icon">
                  <ScanFace size={24} />
                </div>
                <h2>Face ID Enrollment</h2>
                <p>
                  {faceStatus.enrolled
                    ? 'Your 512-dim ArcFace face profile is active. Selfies are analyzed in RAM and discarded immediately.'
                    : 'Upload 1–5 clear selfies (front, left, right recommended) to start matching across rooms.'}
                </p>

                <div className="gate-row">
                  <span
                    className={`gate-indicator ${faceStatus.enrolled ? 'active' : 'blocked'}`}
                  />
                  <span>Profile status</span>
                  <b style={{ color: faceStatus.enrolled ? '#157554' : '#aa463b' }}>
                    {faceStatus.enrolled ? 'Enrolled' : 'Not enrolled'}
                  </b>
                </div>
                <div className="gate-row">
                  <span className="gate-indicator active" />
                  <span>Source photos saved to disk</span>
                  <b style={{ color: '#157554' }}>Never</b>
                </div>
                <div className="gate-row">
                  <span className="gate-indicator active" />
                  <span>Photo encryption</span>
                  <b style={{ color: '#157554' }}>AES-256-GCM</b>
                </div>

                <label className="consent-box">
                  <input
                    type="checkbox"
                    checked={enrollConsent}
                    onChange={(e) => setEnrollConsent(e.target.checked)}
                  />
                  <span>
                    I consent to sending live selfie frames to the server to compute and store my
                    512-dim face embedding. The server deletes the images from memory after
                    computing the vector.
                  </span>
                </label>

                {challengeActive && (
                  <div className="camera-preview-wrap">
                    <video ref={videoRef} className="camera-preview" muted playsInline />
                    <div className="notice" style={{ margin: 0 }}>
                      <ScanFace size={16} />
                      <span>
                        Step {challengeFrames.length + 1} of {challengePoses.length}:{' '}
                        <b>{poseLabel(challengePoses[challengeFrames.length] || 'center')}</b>
                      </span>
                    </div>
                    <div className="camera-capture-tools">
                      <button
                        className="btn primary"
                        disabled={busy}
                        onClick={handleCaptureChallengeFrame}
                      >
                        <ScanFace size={14} /> Capture pose ({challengeFrames.length + 1}/
                        {challengePoses.length})
                      </button>
                      <button className="btn secondary" onClick={stopChallengeCamera}>
                        Cancel
                      </button>
                    </div>
                  </div>
                )}

                {!challengeActive && (
                  <div className="inline-actions">
                    <button
                      className="btn primary"
                      disabled={busy}
                      onClick={handleStartLiveChallenge}
                    >
                      <ScanFace size={14} />{' '}
                      {faceStatus.enrolled
                        ? 'Re-enroll (live selfie challenge)'
                        : 'Start live selfie challenge'}
                    </button>
                    {faceStatus.enrolled && (
                      <button
                        className="btn danger"
                        disabled={busy}
                        onClick={handleDeleteFaceProfile}
                      >
                        <Trash2 size={14} /> Delete Face Profile
                      </button>
                    )}
                  </div>
                )}

                <p className="fine-print" style={{ marginTop: 12 }}>
                  Note: The pose challenge checks head turns and same-person consistency on the
                  server, but cannot stop high-resolution video replay, rotated printed photos, or
                  virtual-camera deepfakes.
                </p>
              </div>

              <div className="privacy-card">
                <div className="privacy-card-icon">
                  <ShieldCheck size={24} />
                </div>
                <h2>Account &amp; Security</h2>
                <p>Your account overview and permanent data-removal controls.</p>

                <div className="gate-row" style={{ marginTop: 12 }}>
                  <span className="gate-indicator active" />
                  <span>Display name</span>
                  <b style={{ color: '#1e1a4d' }}>{user?.display_name || 'Member'}</b>
                </div>
                <div className="gate-row">
                  <span className="gate-indicator active" />
                  <span>Email</span>
                  <b style={{ color: '#1e1a4d' }}>{user?.email || '—'}</b>
                </div>
                <div className="gate-row">
                  <span className="gate-indicator active" />
                  <span>Rooms joined</span>
                  <b style={{ color: '#1e1a4d' }}>{rooms.length}</b>
                </div>
                <div className="gate-row">
                  <span className="gate-indicator active" />
                  <span>Room key storage</span>
                  <b style={{ color: '#157554' }}>Browser only (#fragment)</b>
                </div>

                <div className="privacy-alert">
                  <AlertCircle size={18} />
                  <div>
                    <b>Delete account permanently</b>
                    <p>
                      Removes your face embedding, rooms, uploaded photos, match records, and
                      account in one step.
                    </p>
                  </div>
                </div>

                <form onSubmit={handleDeleteAccount}>
                  <label>
                    Confirm password
                    <input
                      type="password"
                      placeholder="Enter your password"
                      value={deletePassword}
                      onChange={(e) => setDeletePassword(e.target.value)}
                    />
                  </label>
                  <button className="btn danger full" type="submit" disabled={busy}>
                    <Trash2 size={14} /> Permanently delete account
                  </button>
                </form>
              </div>
            </div>
          </section>
        )}
      </main>

      {/* Lightbox */}
      {lightboxPhoto && lightboxPhoto.previewUrl && (
        <div className="lightbox" onClick={() => setLightboxPhoto(null)}>
          <div className="lightbox-inner" onClick={(e) => e.stopPropagation()}>
            <img src={lightboxPhoto.previewUrl} alt="Decrypted photo preview" />
            <div className="lightbox-bar">
              <div>
                <span className="match-badge">
                  <Users size={12} /> {Math.round(lightboxPhoto.similarity_score * 100)}% face match
                </span>
              </div>
              <div className="inline-actions" style={{ marginTop: 0 }}>
                <a
                  className="btn primary"
                  href={lightboxPhoto.previewUrl}
                  download={`picping-${lightboxPhoto.photo_id}.jpg`}
                >
                  <Download size={14} /> Download
                </a>
                <button className="btn secondary" onClick={() => setLightboxPhoto(null)}>
                  Close
                </button>
              </div>
            </div>
          </div>
        </div>
      )}

      <footer className="footer">
        <span>© PICPING · Your face. Your photos.</span>
        <span>
          <Lock size={12} /> Client-side AES-256-GCM storage · Server-side matching · Non-commercial
          research model
        </span>
      </footer>
    </div>
  );
}
