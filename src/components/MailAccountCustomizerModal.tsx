import {useRef, useState} from 'react';
import {
  ArrowDown,
  ArrowUp,
  Bolt,
  Briefcase,
  Building2,
  Cloud,
  Globe,
  GripVertical,
  Inbox,
  Lock,
  Mail,
  RotateCcw,
  Send,
  Star,
  Tag,
  Upload,
  User,
  X,
} from 'lucide-react';
import {
  MailAccountCustomization,
  MailAccountId,
  MailIconMode,
} from '../types';
import {
  CURATED_MAIL_SYMBOLS,
  defaultMailCustomization,
  MAIL_COLOR_PRESETS,
  MailAccountBrandTile,
} from './BrandIcons';

export interface MailAccountMeta {
  id: MailAccountId;
  name: string;
  subtitle: string;
  defaultURL: string;
}

interface MailAccountCustomizerModalProps {
  isOpen: boolean;
  initialAccount: MailAccountId;
  accounts: MailAccountMeta[];
  accountOrder: MailAccountId[];
  customizations: Partial<Record<MailAccountId, MailAccountCustomization>>;
  isDefaultOrder: boolean;
  onClose: () => void;
  onMoveAccount: (dragged: MailAccountId, target: MailAccountId) => void;
  onStepAccount: (account: MailAccountId, delta: -1 | 1) => void;
  onResetOrder: () => void;
  onUpdateCustomization: (account: MailAccountId, next: MailAccountCustomization) => void;
  onResetCustomization: (account: MailAccountId) => void;
}

function renderSymbolButtonIcon(key: string) {
  const cls = 'h-4 w-4';
  switch (key) {
    case 'inbox':
      return <Inbox className={cls} />;
    case 'send':
      return <Send className={cls} />;
    case 'briefcase':
      return <Briefcase className={cls} />;
    case 'building':
      return <Building2 className={cls} />;
    case 'user':
      return <User className={cls} />;
    case 'star':
      return <Star className={cls} />;
    case 'globe':
      return <Globe className={cls} />;
    case 'cloud':
      return <Cloud className={cls} />;
    case 'lock':
      return <Lock className={cls} />;
    case 'bolt':
      return <Bolt className={cls} />;
    case 'tag':
      return <Tag className={cls} />;
    case 'envelope':
    default:
      return <Mail className={cls} />;
  }
}

async function resizeImageToPngDataUrl(file: File, maxDim = 128): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error('No se pudo leer la imagen.'));
    reader.onload = () => {
      const img = new Image();
      img.onerror = () => reject(new Error('Formato de imagen no compatible.'));
      img.onload = () => {
        const scale = Math.min(1, maxDim / Math.max(img.width || 1, img.height || 1));
        const width = Math.max(1, Math.round((img.width || maxDim) * scale));
        const height = Math.max(1, Math.round((img.height || maxDim) * scale));
        const canvas = document.createElement('canvas');
        canvas.width = width;
        canvas.height = height;
        const ctx = canvas.getContext('2d');
        if (!ctx) {
          reject(new Error('No se pudo procesar la imagen.'));
          return;
        }
        ctx.drawImage(img, 0, 0, width, height);
        resolve(canvas.toDataURL('image/png'));
      };
      img.src = String(reader.result || '');
    };
    reader.readAsDataURL(file);
  });
}

export function MailAccountCustomizerModal({
  isOpen,
  initialAccount,
  accounts,
  accountOrder,
  customizations,
  isDefaultOrder,
  onClose,
  onMoveAccount,
  onStepAccount,
  onResetOrder,
  onUpdateCustomization,
  onResetCustomization,
}: MailAccountCustomizerModalProps) {
  const [selectedAccount, setSelectedAccount] = useState<MailAccountId>(initialAccount);
  const [draggingId, setDraggingId] = useState<MailAccountId | null>(null);
  const [dropTargetId, setDropTargetId] = useState<MailAccountId | null>(null);
  const [uploadError, setUploadError] = useState<string | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  if (!isOpen) return null;

  const metaById = new Map(accounts.map((a) => [a.id, a]));
  const selectedMeta = metaById.get(selectedAccount) ?? accounts[0];
  const currentCustom = customizations[selectedAccount] ?? defaultMailCustomization(selectedAccount);
  const visibleTitle = currentCustom.customLabel.trim() || selectedMeta.name;
  const hasCustom = Boolean(customizations[selectedAccount]);

  const handleImagePick = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    setUploadError(null);
    try {
      const dataUrl = await resizeImageToPngDataUrl(file);
      onUpdateCustomization(selectedAccount, {
        ...currentCustom,
        mode: 'image',
        customImageDataUrl: dataUrl,
      });
    } catch (err) {
      setUploadError(err instanceof Error ? err.message : 'No se pudo cargar la imagen.');
    }
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4 backdrop-blur-xs"
      role="dialog"
      aria-modal="true"
      aria-label="Ordenar y personalizar cuentas de correo"
    >
      <div className="flex w-full max-w-[660px] flex-col overflow-hidden rounded-xl border border-white/[0.12] bg-[#1d1f23] text-[#f5f5f7] shadow-2xl">
        {/* Header */}
        <div className="flex items-start justify-between border-b border-white/[0.08] px-5 py-4">
          <div>
            <h3 className="text-[15px] font-semibold text-[#f5f5f7]">Cuentas de correo</h3>
            <p className="mt-0.5 text-xs text-[#98989f]">
              Arrastra o usa las flechas para ordenar; personaliza el icono y color de cada cuenta.
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-md p-1 text-[#98989f] hover:bg-white/[0.08] hover:text-[#f5f5f7]"
            aria-label="Cerrar"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        {/* Body */}
        <div className="grid min-h-[370px] grid-cols-1 md:grid-cols-[238px_1fr]">
          {/* Left column: orderable list */}
          <div className="border-b border-white/[0.08] bg-[#16171a]/65 p-3.5 md:border-r md:border-b-0">
            <div className="mb-2 flex items-center justify-between px-1">
              <span className="text-[10px] font-semibold tracking-wider text-[#98989f] uppercase">
                Orden en la barra
              </span>
              {!isDefaultOrder && (
                <button
                  type="button"
                  onClick={onResetOrder}
                  className="text-[11px] font-medium text-[#0A84FF] hover:underline"
                >
                  Restablecer
                </button>
              )}
            </div>

            <div className="space-y-1.5">
              {accountOrder.map((accId, idx) => {
                const meta = metaById.get(accId);
                if (!meta) return null;
                const custom = customizations[accId] ?? defaultMailCustomization(accId);
                const title = custom.customLabel.trim() || meta.name;
                const isSelected = selectedAccount === accId;
                const isDropTarget = dropTargetId === accId && draggingId !== accId;

                return (
                  <div
                    key={accId}
                    draggable
                    onDragStart={() => setDraggingId(accId)}
                    onDragOver={(e) => {
                      e.preventDefault();
                      setDropTargetId(accId);
                      if (draggingId && draggingId !== accId) {
                        onMoveAccount(draggingId, accId);
                      }
                    }}
                    onDragLeave={() => {
                      if (dropTargetId === accId) setDropTargetId(null);
                    }}
                    onDrop={(e) => {
                      e.preventDefault();
                      setDraggingId(null);
                      setDropTargetId(null);
                    }}
                    onDragEnd={() => {
                      setDraggingId(null);
                      setDropTargetId(null);
                    }}
                    onClick={() => setSelectedAccount(accId)}
                    className={`flex cursor-pointer items-center gap-2 rounded-lg border px-2 py-1.5 transition-colors ${
                      isDropTarget
                        ? 'border-[#0A84FF] bg-[#0A84FF]/15'
                        : isSelected
                          ? 'border-white/[0.16] bg-white/[0.10]'
                          : 'border-white/[0.06] bg-white/[0.03] hover:bg-white/[0.06]'
                    }`}
                  >
                    <GripVertical className="h-3.5 w-3.5 shrink-0 text-[#98989f]/65" />
                    <MailAccountBrandTile
                      account={accId}
                      customization={custom}
                      className="h-6 w-6"
                    />
                    <div className="min-w-0 flex-1">
                      <p className="truncate text-xs font-medium text-[#f5f5f7]">{title}</p>
                      <p className="truncate text-[10px] text-[#98989f]">{meta.subtitle}</p>
                    </div>
                    <div className="flex shrink-0 items-center gap-0.5">
                      <button
                        type="button"
                        disabled={idx === 0}
                        onClick={(e) => {
                          e.stopPropagation();
                          onStepAccount(accId, -1);
                        }}
                        className="rounded p-1 text-[#98989f] hover:bg-white/[0.08] hover:text-white disabled:opacity-25"
                        aria-label={`Subir ${title}`}
                      >
                        <ArrowUp className="h-3 w-3" />
                      </button>
                      <button
                        type="button"
                        disabled={idx === accountOrder.length - 1}
                        onClick={(e) => {
                          e.stopPropagation();
                          onStepAccount(accId, 1);
                        }}
                        className="rounded p-1 text-[#98989f] hover:bg-white/[0.08] hover:text-white disabled:opacity-25"
                        aria-label={`Bajar ${title}`}
                      >
                        <ArrowDown className="h-3 w-3" />
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          </div>

          {/* Right column: icon & label editor */}
          <div className="space-y-4 p-5">
            <div className="flex items-center justify-between gap-3">
              <div className="flex items-center gap-3.5">
                <MailAccountBrandTile
                  account={selectedAccount}
                  customization={currentCustom}
                  className="h-11 w-11"
                  large
                />
                <div>
                  <h4 className="text-sm font-semibold text-[#f5f5f7]">{visibleTitle}</h4>
                  <p className="text-[11px] text-[#98989f]">Cuenta base: {selectedMeta.name}</p>
                </div>
              </div>
              {hasCustom && (
                <button
                  type="button"
                  onClick={() => onResetCustomization(selectedAccount)}
                  className="inline-flex items-center gap-1 rounded-md border border-white/[0.12] bg-white/[0.05] px-2.5 py-1 text-[11px] font-medium text-[#f5f5f7] hover:bg-white/[0.10]"
                >
                  <RotateCcw className="h-3 w-3" />
                  Restablecer icono
                </button>
              )}
            </div>

            <div>
              <label className="mb-1 block text-[11px] font-medium text-[#98989f]">
                Nombre visible (opcional)
              </label>
              <input
                type="text"
                maxLength={40}
                value={currentCustom.customLabel}
                onChange={(e) =>
                  onUpdateCustomization(selectedAccount, {
                    ...currentCustom,
                    customLabel: e.target.value,
                  })
                }
                placeholder={selectedMeta.name}
                className="w-full rounded-md border border-white/[0.10] bg-[#16171a] px-3 py-1.5 text-xs text-[#f5f5f7] placeholder:text-[#98989f]/60 focus:border-[#0A84FF] focus:outline-none"
              />
            </div>

            <div>
              <span className="mb-1.5 block text-[11px] font-medium text-[#98989f]">
                Estilo de icono
              </span>
              <div className="grid grid-cols-4 gap-1 rounded-lg border border-white/[0.08] bg-[#16171a] p-1">
                {(
                  [
                    {id: 'brand', label: 'Original'},
                    {id: 'symbol', label: 'Símbolo'},
                    {id: 'monogram', label: 'Texto / Emoji'},
                    {id: 'image', label: 'Imagen'},
                  ] as Array<{id: MailIconMode; label: string}>
                ).map((modeOpt) => {
                  const active = currentCustom.mode === modeOpt.id;
                  return (
                    <button
                      key={modeOpt.id}
                      type="button"
                      onClick={() =>
                        onUpdateCustomization(selectedAccount, {
                          ...currentCustom,
                          mode: modeOpt.id,
                        })
                      }
                      className={`rounded-md px-2 py-1 text-[11px] font-medium transition-colors ${
                        active
                          ? 'bg-[#2a2d33] text-[#f5f5f7] shadow-xs'
                          : 'text-[#98989f] hover:text-[#f5f5f7]'
                      }`}
                    >
                      {modeOpt.label}
                    </button>
                  );
                })}
              </div>
            </div>

            {currentCustom.mode === 'symbol' && (
              <div>
                <span className="mb-1.5 block text-[11px] font-medium text-[#98989f]">
                  Símbolo macOS
                </span>
                <div className="grid grid-cols-6 gap-2">
                  {CURATED_MAIL_SYMBOLS.map((item) => {
                    const active = currentCustom.symbolKey === item.key;
                    return (
                      <button
                        key={item.key}
                        type="button"
                        title={item.label}
                        onClick={() =>
                          onUpdateCustomization(selectedAccount, {
                            ...currentCustom,
                            mode: 'symbol',
                            symbolKey: item.key,
                          })
                        }
                        className={`flex h-9 items-center justify-center rounded-lg border transition-colors ${
                          active
                            ? 'border-white/30 bg-[#0A84FF] text-white'
                            : 'border-white/[0.08] bg-[#2a2d33]/70 text-[#f5f5f7] hover:bg-[#2a2d33]'
                        }`}
                      >
                        {renderSymbolButtonIcon(item.key)}
                      </button>
                    );
                  })}
                </div>
              </div>
            )}

            {currentCustom.mode === 'monogram' && (
              <div>
                <label className="mb-1 block text-[11px] font-medium text-[#98989f]">
                  Iniciales o emoji (máx. 3 caracteres)
                </label>
                <input
                  type="text"
                  maxLength={3}
                  value={currentCustom.monogram}
                  onChange={(e) =>
                    onUpdateCustomization(selectedAccount, {
                      ...currentCustom,
                      mode: 'monogram',
                      monogram: e.target.value,
                    })
                  }
                  placeholder="Ej. AR o 💼"
                  className="w-36 rounded-md border border-white/[0.10] bg-[#16171a] px-3 py-1.5 text-xs text-[#f5f5f7] focus:border-[#0A84FF] focus:outline-none"
                />
              </div>
            )}

            {(currentCustom.mode === 'symbol' || currentCustom.mode === 'monogram') && (
              <div>
                <span className="mb-1.5 block text-[11px] font-medium text-[#98989f]">
                  Color del mosaico
                </span>
                <div className="flex flex-wrap items-center gap-2">
                  {MAIL_COLOR_PRESETS.map((preset) => {
                    const active = currentCustom.colorPreset === preset.id;
                    return (
                      <button
                        key={preset.id}
                        type="button"
                        title={preset.label}
                        aria-label={preset.label}
                        onClick={() =>
                          onUpdateCustomization(selectedAccount, {
                            ...currentCustom,
                            colorPreset: preset.id,
                          })
                        }
                        className={`h-6 w-6 rounded-full transition-transform ${
                          active
                            ? 'scale-110 ring-2 ring-white ring-offset-2 ring-offset-[#1d1f23]'
                            : 'ring-1 ring-white/20 hover:scale-105'
                        }`}
                        style={{
                          background: `linear-gradient(180deg, ${preset.top} 0%, ${preset.bottom} 100%)`,
                        }}
                      />
                    );
                  })}
                </div>
              </div>
            )}

            {currentCustom.mode === 'image' && (
              <div className="space-y-2.5">
                <span className="block text-[11px] font-medium text-[#98989f]">
                  Imagen personalizada
                </span>
                <input
                  ref={fileInputRef}
                  type="file"
                  accept="image/*"
                  onChange={(e) => void handleImagePick(e)}
                  className="hidden"
                />
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={() => fileInputRef.current?.click()}
                    className="inline-flex items-center gap-1.5 rounded-md bg-[#0A84FF] px-3 py-1.5 text-xs font-medium text-white hover:bg-[#2392ff]"
                  >
                    <Upload className="h-3.5 w-3.5" />
                    Elegir imagen…
                  </button>
                  {currentCustom.customImageDataUrl && (
                    <button
                      type="button"
                      onClick={() =>
                        onUpdateCustomization(selectedAccount, {
                          ...currentCustom,
                          mode: 'brand',
                          customImageDataUrl: undefined,
                        })
                      }
                      className="rounded-md border border-white/[0.12] px-3 py-1.5 text-xs text-[#f5f5f7] hover:bg-white/[0.08]"
                    >
                      Quitar imagen
                    </button>
                  )}
                </div>
                {uploadError && <p className="text-xs text-red-400">{uploadError}</p>}
                <p className="text-[11px] text-[#98989f]">
                  Se recorta automáticamente en formato squircle estilo macOS.
                </p>
              </div>
            )}

            {currentCustom.mode === 'brand' && (
              <p className="rounded-lg border border-white/[0.06] bg-[#16171a]/70 p-3 text-xs text-[#98989f]">
                Usando el icono nativo predeterminado de {selectedMeta.name}. Selecciona Símbolo,
                Texto / Emoji o Imagen para personalizarlo.
              </p>
            )}
          </div>
        </div>

        {/* Footer */}
        <div className="flex justify-end border-t border-white/[0.08] px-5 py-3">
          <button
            type="button"
            onClick={onClose}
            className="rounded-md bg-[#0A84FF] px-4 py-1.5 text-xs font-medium text-white hover:bg-[#2392ff]"
          >
            Listo
          </button>
        </div>
      </div>
    </div>
  );
}
