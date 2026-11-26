import {useEffect, useRef, useState} from 'react';
import {
  ChevronDown,
  ChevronUp,
  ExternalLink,
  Music,
  Pause,
  Play,
  SkipBack,
  SkipForward,
  Volume2,
  VolumeX,
} from 'lucide-react';

const YTM_STORAGE_KEY = 'organiza_ytm_url_v1';
const DEFAULT_EMBED_URL = 'https://www.youtube.com/embed/jfKfPfyJRdk?enablejsapi=1';

interface ParsedYouTube {
  embedUrl: string;
  watchUrl: string;
}

function parseYouTubeUrl(input: string): ParsedYouTube | null {
  try {
    const trimmed = input.trim();
    if (!trimmed) return null;
    const url = new URL(trimmed.startsWith('http') ? trimmed : `https://${trimmed}`);
    const listId = url.searchParams.get('list');
    const videoId =
      url.searchParams.get('v') ||
      (url.hostname.includes('youtu.be') ? url.pathname.replace('/', '') : null);

    if (videoId && listId) {
      return {
        embedUrl: `https://www.youtube.com/embed/${videoId}?list=${encodeURIComponent(listId)}&enablejsapi=1`,
        watchUrl: `https://music.youtube.com/watch?v=${videoId}&list=${encodeURIComponent(listId)}`,
      };
    }
    if (videoId) {
      return {
        embedUrl: `https://www.youtube.com/embed/${videoId}?enablejsapi=1`,
        watchUrl: `https://music.youtube.com/watch?v=${videoId}`,
      };
    }
    if (listId) {
      return {
        embedUrl: `https://www.youtube.com/embed/videoseries?list=${encodeURIComponent(listId)}&enablejsapi=1`,
        watchUrl: `https://music.youtube.com/playlist?list=${encodeURIComponent(listId)}`,
      };
    }
    return null;
  } catch {
    return null;
  }
}

function formatSeconds(sec: number): string {
  if (!Number.isFinite(sec) || sec <= 0) return '0:00';
  const total = Math.floor(sec);
  const mins = Math.floor(total / 60);
  const secs = total % 60;
  return `${mins}:${secs.toString().padStart(2, '0')}`;
}

export function YouTubeMusicMiniPlayer() {
  const [expanded, setExpanded] = useState(false);
  const [urlInput, setUrlInput] = useState(() => {
    try {
      return localStorage.getItem(YTM_STORAGE_KEY) || '';
    } catch {
      return '';
    }
  });
  const [embedUrl, setEmbedUrl] = useState<string>(() => {
    try {
      const saved = localStorage.getItem(YTM_STORAGE_KEY);
      if (saved) {
        const parsed = parseYouTubeUrl(saved);
        if (parsed) return parsed.embedUrl;
      }
    } catch {
      // ignore storage errors
    }
    return DEFAULT_EMBED_URL;
  });
  const [error, setError] = useState<string | null>(null);

  const [isPlaying, setIsPlaying] = useState(false);
  const [isMuted, setIsMuted] = useState(false);
  const [trackTitle, setTrackTitle] = useState('Lofi Hip Hop Radio · Focus');
  const [trackAuthor, setTrackAuthor] = useState('YouTube Music');
  const [currentTime, setCurrentTime] = useState(0);
  const [duration, setDuration] = useState(0);

  const iframeRef = useRef<HTMLIFrameElement | null>(null);

  const sendPlayerCommand = (func: string, args: unknown[] = []) => {
    iframeRef.current?.contentWindow?.postMessage(
      JSON.stringify({event: 'command', func, args}),
      '*',
    );
  };

  useEffect(() => {
    const onMessage = (event: MessageEvent) => {
      if (typeof event.data !== 'string') return;
      try {
        const payload = JSON.parse(event.data) as {
          event?: string;
          info?: {
            playerState?: number;
            currentTime?: number;
            duration?: number;
            muted?: boolean;
            videoData?: {title?: string; author?: string};
          };
        };
        if (payload.event === 'infoDelivery' && payload.info) {
          const info = payload.info;
          if (typeof info.playerState === 'number') {
            setIsPlaying(info.playerState === 1 || info.playerState === 3);
          }
          if (typeof info.currentTime === 'number') {
            setCurrentTime(info.currentTime);
          }
          if (typeof info.duration === 'number') {
            setDuration(info.duration);
          }
          if (typeof info.muted === 'boolean') {
            setIsMuted(info.muted);
          }
          if (info.videoData?.title) {
            setTrackTitle(info.videoData.title);
          }
          if (info.videoData?.author) {
            setTrackAuthor(info.videoData.author);
          }
        }
      } catch {
        // Ignore non-YouTube postMessages
      }
    };

    window.addEventListener('message', onMessage);
    return () => window.removeEventListener('message', onMessage);
  }, []);

  const handleLoadUrl = async (e: React.FormEvent) => {
    e.preventDefault();
    const parsed = parseYouTubeUrl(urlInput);
    if (!parsed) {
      setError('Pega un enlace válido de canción o playlist de YouTube / YouTube Music.');
      return;
    }
    setError(null);
    setEmbedUrl(parsed.embedUrl);
    setCurrentTime(0);
    setDuration(0);
    try {
      localStorage.setItem(YTM_STORAGE_KEY, urlInput.trim());
    } catch {
      // ignore storage errors
    }

    try {
      const res = await fetch(
        `https://www.youtube.com/oembed?url=${encodeURIComponent(parsed.watchUrl)}&format=json`,
      );
      if (res.ok) {
        const data = (await res.json()) as {title?: string; author_name?: string};
        if (data.title) setTrackTitle(data.title);
        if (data.author_name) setTrackAuthor(data.author_name);
      }
    } catch {
      // Fallback handled by player infoDelivery
    }
  };

  const togglePlayPause = () => {
    if (isPlaying) {
      sendPlayerCommand('pauseVideo');
      setIsPlaying(false);
    } else {
      sendPlayerCommand('playVideo');
      setIsPlaying(true);
    }
  };

  const toggleMute = () => {
    if (isMuted) {
      sendPlayerCommand('unMute');
      setIsMuted(false);
    } else {
      sendPlayerCommand('mute');
      setIsMuted(true);
    }
  };

  const progressPct = duration > 0 ? Math.min(100, Math.max(0, (currentTime / duration) * 100)) : 0;

  return (
    <div className="relative flex min-w-0 flex-1 items-center gap-3">
      {/* Subtle live progress line along top of bottom bar */}
      {duration > 0 && (
        <div className="pointer-events-none fixed right-0 bottom-14 left-0 h-0.5 bg-slate-800/70">
          <div
            className="h-full bg-pink-500 transition-[width] duration-300"
            style={{width: `${progressPct}%`}}
          />
        </div>
      )}

      {/* Visual Artwork / Active Player Badge */}
      <button
        type="button"
        onClick={() => setExpanded((v) => !v)}
        className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-md border transition-colors ${
          isPlaying
            ? 'border-pink-500/60 bg-pink-500/20 text-pink-400'
            : 'border-slate-700 bg-slate-800/80 text-pink-400 hover:bg-slate-800'
        }`}
        title={expanded ? 'Minimizar reproductor' : 'Cambiar canción o playlist'}
        aria-label="YouTube Music"
      >
        {isPlaying ? (
          <span className="flex h-3.5 items-end gap-0.5" aria-hidden="true">
            <span className="w-0.5 animate-[bounce_0.9s_ease-in-out_infinite] rounded-full bg-pink-400 h-2.5" />
            <span className="w-0.5 animate-[bounce_0.7s_ease-in-out_infinite_0.15s] rounded-full bg-pink-400 h-3.5" />
            <span className="w-0.5 animate-[bounce_0.8s_ease-in-out_infinite_0.3s] rounded-full bg-pink-400 h-2" />
          </span>
        ) : (
          <Music className="h-4 w-4" />
        )}
      </button>

      {/* Track Metadata */}
      <div className="min-w-0 max-w-xs">
        <p className="truncate text-xs font-medium text-slate-100">{trackTitle}</p>
        <p className="truncate text-[11px] text-slate-400">
          {trackAuthor}
          {duration > 0 ? ` · ${formatSeconds(currentTime)} / ${formatSeconds(duration)}` : ''}
        </p>
      </div>

      {/* Transport Controls (Always Active) */}
      <div className="flex shrink-0 items-center gap-1">
        <button
          type="button"
          onClick={() => sendPlayerCommand('previousVideo')}
          className="flex h-7 w-7 items-center justify-center rounded-md text-slate-400 hover:bg-slate-800 hover:text-slate-100"
          title="Anterior"
          aria-label="Pista anterior"
        >
          <SkipBack className="h-3.5 w-3.5" />
        </button>

        <button
          type="button"
          onClick={togglePlayPause}
          className="flex h-8 w-8 items-center justify-center rounded-full bg-pink-600 text-white hover:bg-pink-500"
          title={isPlaying ? 'Pausar' : 'Reproducir'}
          aria-label={isPlaying ? 'Pausar' : 'Reproducir'}
        >
          {isPlaying ? (
            <Pause className="h-3.5 w-3.5 fill-current" />
          ) : (
            <Play className="h-3.5 w-3.5 translate-x-0.5 fill-current" />
          )}
        </button>

        <button
          type="button"
          onClick={() => sendPlayerCommand('nextVideo')}
          className="flex h-7 w-7 items-center justify-center rounded-md text-slate-400 hover:bg-slate-800 hover:text-slate-100"
          title="Siguiente"
          aria-label="Siguiente pista"
        >
          <SkipForward className="h-3.5 w-3.5" />
        </button>

        <button
          type="button"
          onClick={toggleMute}
          className="flex h-7 w-7 items-center justify-center rounded-md text-slate-400 hover:bg-slate-800 hover:text-slate-100"
          title={isMuted ? 'Activar sonido' : 'Silenciar'}
          aria-label={isMuted ? 'Activar sonido' : 'Silenciar'}
        >
          {isMuted ? <VolumeX className="h-3.5 w-3.5" /> : <Volume2 className="h-3.5 w-3.5" />}
        </button>

        <button
          type="button"
          onClick={() => setExpanded((v) => !v)}
          className="ml-1 inline-flex items-center gap-1 whitespace-nowrap shrink-0 rounded-md border border-slate-700 bg-slate-800/80 px-2.5 py-1 text-[11px] font-medium text-slate-200 hover:bg-slate-800"
          aria-expanded={expanded}
        >
          {expanded ? <ChevronDown className="h-3 w-3" /> : <ChevronUp className="h-3 w-3" />}
          YouTube Music
        </button>
      </div>

      {/* Persistent Popover + Mounted IFrame so playback never stops when minimized */}
      <div
        className={`fixed bottom-16 left-5 z-40 w-[380px] rounded-lg border border-slate-800 bg-slate-900 shadow-2xl transition-opacity duration-150 ${
          expanded
            ? 'pointer-events-auto opacity-100'
            : 'pointer-events-none h-0 w-0 overflow-hidden border-0 opacity-0'
        }`}
        aria-hidden={!expanded}
      >
        <div className="flex items-center justify-between border-b border-slate-800 px-4 py-2.5">
          <div className="flex items-center gap-2">
            <Music className="h-3.5 w-3.5 text-pink-400" />
            <span className="text-xs font-semibold text-slate-100">YouTube Music</span>
          </div>
          <div className="flex items-center gap-1.5">
            <a
              href="https://music.youtube.com"
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex items-center gap-1 rounded px-2 py-1 text-[11px] text-slate-400 hover:bg-slate-800 hover:text-slate-100"
            >
              Abrir app web
              <ExternalLink className="h-3 w-3" />
            </a>
            <button
              type="button"
              onClick={() => setExpanded(false)}
              className="rounded p-1 text-slate-400 hover:bg-slate-800 hover:text-slate-100"
              aria-label="Minimizar panel"
            >
              <ChevronDown className="h-3.5 w-3.5" />
            </button>
          </div>
        </div>

        <div className="space-y-3 p-4">
          <form onSubmit={handleLoadUrl} className="space-y-1.5">
            <label className="block text-[11px] font-medium text-slate-300">
              Cargar canción o playlist de YouTube Music
            </label>
            <div className="flex gap-2">
              <input
                type="text"
                value={urlInput}
                onChange={(e) => setUrlInput(e.target.value)}
                placeholder="https://music.youtube.com/watch?v=..."
                className="min-w-0 flex-1 rounded-md border border-slate-700 bg-slate-950 px-2.5 py-1.5 font-mono text-xs text-slate-100 placeholder:text-slate-500 focus:border-slate-500 focus:outline-none"
              />
              <button
                type="submit"
                className="whitespace-nowrap shrink-0 rounded-md bg-pink-600 px-3 py-1.5 text-xs font-medium text-white hover:bg-pink-500"
              >
                Cargar
              </button>
            </div>
            {error && <p className="text-[11px] text-red-400">{error}</p>}
          </form>

          <div className="overflow-hidden rounded-md border border-slate-800 bg-black">
            <iframe
              ref={iframeRef}
              src={embedUrl}
              onLoad={() => {
                iframeRef.current?.contentWindow?.postMessage(
                  JSON.stringify({event: 'listening'}),
                  '*',
                );
              }}
              title="YouTube Music Mini Player"
              className="aspect-video w-full"
              allow="autoplay; encrypted-media; picture-in-picture"
              allowFullScreen
            />
          </div>
        </div>
      </div>
    </div>
  );
}
