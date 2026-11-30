import React, {useEffect, useState} from 'react';
import {ExternalLink, MessageSquarePlus, X} from 'lucide-react';
import {getAccountColorMeta, TabId} from '../types';

interface NewChatModalProps {
  open: boolean;
  initialTab: TabId;
  accountLabels: Record<TabId, string>;
  accountColors: Record<TabId, ReturnType<typeof getAccountColorMeta>>;
  onClose: () => void;
  onSelectTab: (tab: TabId) => void;
}

export function NewChatModal({
  open,
  initialTab,
  accountLabels,
  accountColors,
  onClose,
  onSelectTab,
}: NewChatModalProps) {
  const [phone, setPhone] = useState('');
  const [initialMessage, setInitialMessage] = useState('');
  const [targetTab, setTargetTab] = useState<TabId>(initialTab);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (open) {
      setTargetTab(initialTab);
      setError(null);
    }
  }, [open, initialTab]);

  if (!open) return null;

  const digits = phone.replace(/\D/g, '');

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (digits.length < 7) {
      setError('Ingresa un número válido con código de país (ej. +506 8888 9999).');
      return;
    }
    const params = new URLSearchParams({phone: digits});
    const trimmedMsg = initialMessage.trim();
    if (trimmedMsg) {
      params.set('text', trimmedMsg);
    }
    onSelectTab(targetTab);
    const url = `https://web.whatsapp.com/send?${params.toString()}`;
    window.open(url, '_blank', 'noopener,noreferrer');
    setPhone('');
    setInitialMessage('');
    onClose();
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
    >
      <form
        onSubmit={handleSubmit}
        className="w-full max-w-md rounded-xl border border-white/10 bg-[#1d1f23] p-5 text-[#f5f5f7] shadow-2xl"
      >
        <div className="flex items-center justify-between border-b border-white/[0.08] pb-3">
          <div className="flex items-center gap-2">
            <MessageSquarePlus className="h-4 w-4 text-[#25D366]" />
            <h2 className="text-[15px] font-semibold">Abrir chat sin guardar contacto</h2>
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
          <div>
            <label className="text-[12px] font-medium text-[#d1d1d6]">
              Número con código de país
            </label>
            <input
              type="tel"
              autoFocus
              value={phone}
              onChange={(e) => {
                setPhone(e.target.value);
                setError(null);
              }}
              placeholder="+506 8888 9999"
              className="mt-1.5 w-full rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13.5px] text-[#f5f5f7] outline-none focus:border-[#25D366]"
            />
            <p className="mt-1 text-[11px] text-[#98989f]">
              {digits.length >= 7
                ? `Se abrirá chat para +${digits}`
                : 'Incluye código de país sin ceros ni símbolos extras.'}
            </p>
          </div>

          <div>
            <label className="text-[12px] font-medium text-[#d1d1d6]">Cuenta</label>
            <div className="mt-1.5 grid grid-cols-3 gap-2">
              {(['whatsapp1', 'whatsapp2', 'whatsapp3'] as TabId[]).map((tab) => {
                const selected = targetTab === tab;
                const color = accountColors[tab];
                return (
                  <button
                    key={tab}
                    type="button"
                    onClick={() => setTargetTab(tab)}
                    className={`flex items-center justify-center gap-1.5 rounded-lg border px-2.5 py-2 text-[12px] font-medium transition-colors ${
                      selected
                        ? 'border-white/30 bg-white/[0.12] text-white'
                        : 'border-white/10 bg-[#16171a] text-[#98989f] hover:text-white'
                    }`}
                  >
                    <span
                      className="h-2 w-2 shrink-0 rounded-full"
                      style={{backgroundColor: color.hex}}
                    />
                    <span className="truncate">{accountLabels[tab]}</span>
                  </button>
                );
              })}
            </div>
          </div>

          <div>
            <label className="text-[12px] font-medium text-[#d1d1d6]">
              Mensaje inicial (opcional)
            </label>
            <textarea
              rows={2}
              value={initialMessage}
              onChange={(e) => setInitialMessage(e.target.value)}
              placeholder="Hola, te contacto sobre..."
              className="mt-1.5 w-full resize-none rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13px] text-[#f5f5f7] outline-none focus:border-[#25D366]"
            />
          </div>

          {error && (
            <div className="rounded-lg border border-red-500/30 bg-red-500/10 px-3 py-2 text-[12px] text-red-300">
              {error}
            </div>
          )}
        </div>

        <div className="mt-5 flex justify-end gap-2">
          <button
            type="button"
            onClick={onClose}
            className="rounded-lg border border-white/10 px-3.5 py-1.5 text-[12.5px] text-[#d1d1d6] hover:bg-white/[0.06]"
          >
            Cancelar
          </button>
          <button
            type="submit"
            className="flex items-center gap-1.5 rounded-lg bg-[#25D366] px-4 py-1.5 text-[12.5px] font-semibold text-[#0b1f12] hover:opacity-90"
          >
            <ExternalLink className="h-3.5 w-3.5" />
            Abrir chat
          </button>
        </div>
      </form>
    </div>
  );
}
