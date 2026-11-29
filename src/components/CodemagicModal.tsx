import {Check, Copy, Terminal, X} from 'lucide-react';
import {useState} from 'react';

interface CodemagicModalProps {
  open: boolean;
  onClose: () => void;
}

const BUILD_COMMAND = `xcodegen generate --spec macos/project.yml
xcodebuild -project macos/Organiza.xcodeproj -scheme Organiza -configuration Release -derivedDataPath build CODE_SIGNING_ALLOWED=NO clean build
hdiutil create -volname "WhatsApp +" -srcfolder "build/Build/Products/Release/WhatsApp +.app" -ov -format UDZO "WhatsAppPlus-macOS.dmg"`;

export function CodemagicModal({open, onClose}: CodemagicModalProps) {
  const [copied, setCopied] = useState(false);

  if (!open) return null;

  const copyCommand = async () => {
    try {
      await navigator.clipboard.writeText(BUILD_COMMAND);
      setCopied(true);
      setTimeout(() => setCopied(false), 1800);
    } catch {
      // ignore clipboard permissions
    }
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
      aria-labelledby="codemagic-title"
    >
      <div className="w-full max-w-2xl rounded-xl border border-white/10 bg-[#1d1f23] p-5 text-[#f5f5f7] shadow-2xl">
        <div className="flex items-start justify-between border-b border-white/[0.08] pb-3.5">
          <div className="flex items-center gap-3">
            <img
              src="/whatsapp-plus-icon.png"
              alt="WhatsApp +"
              className="h-9 w-9 rounded-lg object-cover"
            />
            <div>
              <h2 id="codemagic-title" className="text-[15px] font-semibold">
                Generar instalador WhatsApp + (.dmg / .zip)
              </h2>
              <p className="text-[12px] text-[#98989f]">
                Proyecto nativo SwiftUI + WebKit listo para macOS 14+ con 3 sesiones aisladas de WhatsApp
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-lg p-1.5 text-[#98989f] transition-colors hover:bg-white/[0.08] hover:text-[#f5f5f7]"
            aria-label="Cerrar"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="mt-4 space-y-3.5 text-[13px] leading-relaxed text-[#d1d1d6]">
          <div className="rounded-lg border border-white/[0.08] bg-[#16171a] p-3.5">
            <div className="mb-1.5 font-semibold text-[#f5f5f7]">
              Opción A — Compilación automática en la nube (Codemagic)
            </div>
            <ol className="list-decimal space-y-1 pl-4 text-[12.5px] text-[#98989f]">
              <li>Sube este repositorio a GitHub.</li>
              <li>
                Conéctalo en Codemagic usando el archivo{' '}
                <code className="rounded bg-white/[0.07] px-1.5 py-0.5 text-[#f5f5f7]">
                  codemagic.yaml
                </code>{' '}
                incluido en la raíz.
              </li>
              <li>
                Descarga el artefacto{' '}
                <code className="rounded bg-white/[0.07] px-1.5 py-0.5 text-[#f5f5f7]">
                  WhatsAppPlus-macOS.dmg
                </code>{' '}
                o{' '}
                <code className="rounded bg-white/[0.07] px-1.5 py-0.5 text-[#f5f5f7]">
                  WhatsAppPlus-macOS.zip
                </code>{' '}
                y arrastra la app a <strong className="text-[#f5f5f7]">Aplicaciones</strong>.
              </li>
            </ol>
          </div>

          <div className="rounded-lg border border-white/[0.08] bg-[#16171a] p-3.5">
            <div className="mb-2 flex items-center justify-between">
              <div className="flex items-center gap-2 font-semibold text-[#f5f5f7]">
                <Terminal className="h-4 w-4 text-[#25D366]" />
                Opción B — Compilar directo en tu Mac
              </div>
              <button
                type="button"
                onClick={copyCommand}
                className="flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-md border border-white/10 bg-white/[0.06] px-2.5 py-1 text-[11.5px] font-medium text-[#f5f5f7] transition-colors hover:bg-white/[0.12]"
              >
                {copied ? <Check className="h-3.5 w-3.5 text-emerald-400" /> : <Copy className="h-3.5 w-3.5" />}
                {copied ? 'Copiado' : 'Copiar comandos'}
              </button>
            </div>
            <pre className="overflow-x-auto rounded-md border border-white/[0.06] bg-black/40 p-2.5 font-mono text-[11.5px] text-[#e5e5ea]">
              {BUILD_COMMAND}
            </pre>
            <p className="mt-2 text-[11.5px] text-[#98989f]">
              Si macOS indica que la app proviene de un desarrollador no identificado, ejecuta:{' '}
              <code className="rounded bg-white/[0.07] px-1.5 py-0.5 text-[#f5f5f7]">
                xattr -cr &quot;/Applications/WhatsApp +.app&quot;
              </code>
            </p>
          </div>
        </div>
      </div>
    </div>
  );
}
