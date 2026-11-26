import {X, Terminal, CheckCircle2} from 'lucide-react';

interface CodemagicModalProps {
  isOpen: boolean;
  onClose: () => void;
}

export function CodemagicModal({isOpen, onClose}: CodemagicModalProps) {
  if (!isOpen) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4 backdrop-blur-xs"
      role="dialog"
      aria-modal="true"
      aria-labelledby="codemagic-title"
    >
      <div className="w-full max-w-2xl rounded-lg border border-slate-800 bg-slate-900 text-slate-100 shadow-2xl">
        <div className="flex items-center justify-between border-b border-slate-800 px-6 py-4">
          <div>
            <h2 id="codemagic-title" className="text-base font-semibold text-slate-100">
              Compilar app nativa de macOS en Codemagic
            </h2>
            <p className="text-xs text-slate-400">
              Proyecto SwiftUI listo en /macos y flujo CI en /codemagic.yaml
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-md p-1.5 text-slate-400 hover:bg-slate-800 hover:text-slate-100 focus-visible:outline-2 focus-visible:outline-slate-400"
            aria-label="Cerrar ventana"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="space-y-5 p-6 text-sm text-slate-300">
          <div className="space-y-3">
            <div className="flex items-start gap-3">
              <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-emerald-400" />
              <div>
                <p className="font-medium text-slate-100">1. Sube este proyecto a GitHub</p>
                <p className="text-xs text-slate-400">
                  Asegúrate de incluir la carpeta <code className="font-mono text-slate-200">macos/</code> y el archivo{' '}
                  <code className="font-mono text-slate-200">codemagic.yaml</code> en la raíz del repositorio.
                </p>
              </div>
            </div>

            <div className="flex items-start gap-3">
              <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-emerald-400" />
              <div>
                <p className="font-medium text-slate-100">2. Conecta el repositorio en Codemagic</p>
                <p className="text-xs text-slate-400">
                  En Codemagic selecciona <strong className="text-slate-200">Add application</strong>, elige tu repositorio de GitHub y selecciona el workflow{' '}
                  <code className="font-mono text-slate-200">macos-organiza-build</code>.
                </p>
              </div>
            </div>

            <div className="flex items-start gap-3">
              <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-emerald-400" />
              <div>
                <p className="font-medium text-slate-100">3. Descarga e instala Organiza-macOS.dmg</p>
                <p className="text-xs text-slate-400">
                  XcodeGen generará el proyecto <code className="font-mono text-slate-200">.xcodeproj</code> automáticamente y obtendrás{' '}
                  <code className="font-mono text-slate-200">Organiza-macOS.dmg</code> y{' '}
                  <code className="font-mono text-slate-200">Organiza-macOS.zip</code> en Artifacts. Al abrir una nueva versión en macOS Sequoia, pulsa <strong>Listo</strong> y autorízala en <strong>Configuración del Sistema → Privacidad y seguridad → Abrir de todos modos</strong> (o ejecuta <code className="font-mono text-slate-200">xattr -cr /Applications/Organiza.app</code>).
                </p>
              </div>
            </div>
          </div>

          <div className="rounded-md border border-slate-800 bg-slate-950 p-4">
            <div className="mb-2 flex items-center gap-2 text-xs font-medium text-slate-300">
              <Terminal className="h-3.5 w-3.5" />
              <span>Archivos nativos incluidos</span>
            </div>
            <pre className="overflow-x-auto text-xs leading-relaxed text-slate-400 font-mono">
{`codemagic.yaml
macos/project.yml
macos/Organiza/OrganizaApp.swift
macos/Organiza/Models/WorkspaceModels.swift
macos/Organiza/Store/WorkspaceStore.swift
macos/Organiza/Views/{ContentView,TopBarView,TasksView,NotesView,MaintenanceView,WebWorkspaceView}.swift`}
            </pre>
          </div>
        </div>

        <div className="flex justify-end border-t border-slate-800 px-6 py-3.5">
          <button
            type="button"
            onClick={onClose}
            className="whitespace-nowrap shrink-0 rounded-md bg-slate-100 px-4 py-2 text-xs font-medium text-slate-900 hover:bg-white"
          >
            Entendido
          </button>
        </div>
      </div>
    </div>
  );
}
