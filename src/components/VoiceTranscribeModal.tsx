import React, {useRef, useState} from 'react';
import {
  AudioWaveform,
  Check,
  Copy,
  FileAudio,
  Loader2,
  Mic,
  Square,
  StickyNote,
  X,
} from 'lucide-react';
import {LIMITS} from '../firestoreSync';
import {QuickReplyScope, TabId, WorkspaceNote} from '../types';

interface VoiceTranscribeModalProps {
  open: boolean;
  activeTab: TabId;
  accountLabels: Record<TabId, string>;
  onClose: () => void;
  onSaveAsNote: (note: WorkspaceNote) => void;
}

function arrayBufferToBase64(buffer: ArrayBuffer): string {
  const bytes = new Uint8Array(buffer);
  const chunkSize = 0x4000;
  let binary = '';
  for (let i = 0; i < bytes.length; i += chunkSize) {
    const chunk = bytes.subarray(i, i + chunkSize);
    binary += String.fromCharCode(...chunk);
  }
  return btoa(binary);
}

export function VoiceTranscribeModal({
  open,
  activeTab,
  accountLabels,
  onClose,
  onSaveAsNote,
}: VoiceTranscribeModalProps) {
  const [busy, setBusy] = useState(false);
  const [recording, setRecording] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [transcript, setTranscript] = useState('');
  const [contactName, setContactName] = useState('');
  const [scope, setScope] = useState<QuickReplyScope>(activeTab);
  const [copied, setCopied] = useState(false);
  const [savedNote, setSavedNote] = useState(false);
  const [sourceName, setSourceName] = useState('');

  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const mediaRecorderRef = useRef<MediaRecorder | null>(null);
  const chunksRef = useRef<Blob[]>([]);

  if (!open) return null;

  const sendForTranscription = async (blob: Blob, label: string) => {
    setError(null);
    setBusy(true);
    setSavedNote(false);
    setSourceName(label);
    try {
      const buffer = await blob.arrayBuffer();
      const base64 = arrayBufferToBase64(buffer);
      const mimeType = blob.type || 'audio/ogg';
      const response = await fetch('/api/transcribe', {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({
          audioBase64: base64,
          mimeType,
        }),
      });
      const data = (await response.json()) as {text?: string; error?: string};
      if (!response.ok || !data.text) {
        throw new Error(data.error || 'No se pudo transcribir la nota de voz.');
      }
      setTranscript(data.text);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Error al transcribir el audio.');
    } finally {
      setBusy(false);
    }
  };

  const handleFileSelected = (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    void sendForTranscription(file, file.name);
  };

  const toggleRecording = async () => {
    if (recording && mediaRecorderRef.current) {
      mediaRecorderRef.current.stop();
      setRecording(false);
      return;
    }

    setError(null);
    try {
      const stream = await navigator.mediaDevices.getUserMedia({audio: true});
      const mimeType = MediaRecorder.isTypeSupported('audio/webm;codecs=opus')
        ? 'audio/webm;codecs=opus'
        : 'audio/webm';
      const recorder = new MediaRecorder(stream, {mimeType});
      chunksRef.current = [];
      recorder.ondataavailable = (ev) => {
        if (ev.data.size > 0) chunksRef.current.push(ev.data);
      };
      recorder.onstop = () => {
        stream.getTracks().forEach((track) => track.stop());
        const recorded = new Blob(chunksRef.current, {type: mimeType});
        if (recorded.size > 0) {
          void sendForTranscription(recorded, 'Grabación de voz');
        }
      };
      mediaRecorderRef.current = recorder;
      recorder.start();
      setRecording(true);
    } catch {
      setError('No se pudo acceder al micrófono del navegador.');
    }
  };

  const handleCopy = async () => {
    if (!transcript.trim()) return;
    try {
      await navigator.clipboard.writeText(transcript.trim());
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1800);
    } catch {
      // Ignore clipboard permission errors
    }
  };

  const handleSaveNote = () => {
    const text = transcript.trim().slice(0, LIMITS.NOTE_TEXT_MAX);
    if (!text) return;
    const now = Date.now();
    onSaveAsNote({
      id: `note_${now}`,
      text,
      contactName: contactName.trim().slice(0, LIMITS.NOTE_CONTACT_MAX),
      scope,
      isDone: false,
      reminderAtMs: 0,
      reminderFired: false,
      updatedAtMs: now,
    });
    setSavedNote(true);
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
      onClick={onClose}
    >
      <div
        className="w-full max-w-lg rounded-xl border border-white/10 bg-[#1d1f23] p-5 text-[#f5f5f7] shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between border-b border-white/[0.08] pb-3">
          <div className="flex items-center gap-2.5">
            <AudioWaveform className="h-4.5 w-4.5 text-[#30D158]" />
            <div>
              <h2 className="text-[15px] font-semibold">Transcripción de notas de voz</h2>
              <p className="text-[11.5px] text-[#98989f]">
                Convierte notas de voz (.ogg, .opus, .mp3, .m4a) en texto y guárdalas en tus notas.
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-lg p-1 text-[#98989f] hover:bg-white/[0.08] hover:text-[#f5f5f7]"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="mt-4 space-y-3.5">
          <div className="grid gap-2.5 sm:grid-cols-2">
            <input
              ref={fileInputRef}
              type="file"
              accept="audio/*,.ogg,.opus,.mp3,.m4a,.wav,.webm"
              onChange={handleFileSelected}
              className="hidden"
            />
            <button
              type="button"
              disabled={busy || recording}
              onClick={() => fileInputRef.current?.click()}
              className="flex items-center justify-center gap-2 rounded-lg border border-white/10 bg-[#16171a] px-3.5 py-2.5 text-[12.5px] font-medium text-[#f5f5f7] transition-colors hover:bg-white/[0.06] disabled:opacity-50"
            >
              <FileAudio className="h-4 w-4 text-[#5AC8FA]" />
              Subir audio de WhatsApp
            </button>

            <button
              type="button"
              disabled={busy}
              onClick={() => void toggleRecording()}
              className={`flex items-center justify-center gap-2 rounded-lg border px-3.5 py-2.5 text-[12.5px] font-medium transition-colors disabled:opacity-50 ${
                recording
                  ? 'border-red-500/40 bg-red-500/15 text-red-300'
                  : 'border-white/10 bg-[#16171a] text-[#f5f5f7] hover:bg-white/[0.06]'
              }`}
            >
              {recording ? (
                <>
                  <Square className="h-3.5 w-3.5 fill-current" />
                  Detener grabación
                </>
              ) : (
                <>
                  <Mic className="h-4 w-4 text-[#30D158]" />
                  Grabar nota rápida
                </>
              )}
            </button>
          </div>

          {busy && (
            <div className="flex items-center gap-2 rounded-lg border border-white/[0.08] bg-[#16171a] px-3.5 py-3 text-[12.5px] text-[#d1d1d6]">
              <Loader2 className="h-4 w-4 animate-spin text-[#30D158]" />
              Transcribiendo {sourceName || 'audio'}…
            </div>
          )}

          {error && (
            <div className="rounded-lg border border-red-500/30 bg-red-500/10 px-3.5 py-2.5 text-[12px] text-red-300">
              {error}
            </div>
          )}

          <div className="space-y-2">
            <div className="flex items-center justify-between text-[11.5px] text-[#98989f]">
              <span>Texto transcrito</span>
              {sourceName && <span className="truncate font-mono text-[10.5px]">{sourceName}</span>}
            </div>
            <textarea
              rows={4}
              value={transcript}
              onChange={(e) => {
                setTranscript(e.target.value);
                setSavedNote(false);
              }}
              placeholder="Aquí aparecerá la transcripción automática de la nota de voz…"
              className="w-full rounded-lg border border-white/10 bg-[#16171a] p-3 text-[13px] leading-relaxed text-[#f5f5f7] placeholder-[#6e6e77] outline-none focus:border-white/25"
            />
          </div>

          <div className="grid gap-2.5 sm:grid-cols-2">
            <input
              type="text"
              value={contactName}
              onChange={(e) => setContactName(e.target.value)}
              maxLength={LIMITS.NOTE_CONTACT_MAX}
              placeholder="Contacto (opcional)"
              className="rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[12.5px] text-[#f5f5f7] placeholder-[#6e6e77] outline-none focus:border-white/25"
            />
            <select
              value={scope}
              onChange={(e) => setScope(e.target.value as QuickReplyScope)}
              className="rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[12.5px] text-[#f5f5f7] outline-none focus:border-white/25"
            >
              <option value="all">Todas las cuentas</option>
              <option value="whatsapp1">{accountLabels.whatsapp1}</option>
              <option value="whatsapp2">{accountLabels.whatsapp2}</option>
              <option value="whatsapp3">{accountLabels.whatsapp3}</option>
            </select>
          </div>
        </div>

        <div className="mt-5 flex flex-wrap items-center justify-between gap-2 border-t border-white/[0.08] pt-3.5">
          <button
            type="button"
            disabled={!transcript.trim()}
            onClick={() => void handleCopy()}
            className="flex items-center gap-1.5 rounded-lg border border-white/10 bg-[#16171a] px-3 py-1.5 text-[12px] font-medium text-[#d1d1d6] hover:bg-white/[0.06] disabled:opacity-40"
          >
            {copied ? <Check className="h-3.5 w-3.5 text-[#25D366]" /> : <Copy className="h-3.5 w-3.5" />}
            {copied ? 'Copiado' : 'Copiar texto'}
          </button>

          <button
            type="button"
            disabled={!transcript.trim() || savedNote}
            onClick={handleSaveNote}
            className="flex items-center gap-1.5 rounded-lg bg-[#FFD43B] px-3.5 py-1.5 text-[12px] font-semibold text-[#1f1600] hover:opacity-90 disabled:opacity-50"
          >
            {savedNote ? <Check className="h-3.5 w-3.5" /> : <StickyNote className="h-3.5 w-3.5" />}
            {savedNote ? 'Guardada en Notas' : 'Guardar como nota'}
          </button>
        </div>
      </div>
    </div>
  );
}
