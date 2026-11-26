# Organiza — Entorno de Organizaciones para macOS

Aplicación nativa de escritorio para macOS (SwiftUI + WebKit, macOS 14.0+) preparada para compilarse automáticamente en **Codemagic** desde GitHub.

## Qué incluye la app nativa (`/macos`)

- **Entorno multi-organización:** Cambia entre organizaciones o crea nuevas desde la barra lateral; cada organización mantiene sus tareas, notas, mantenimientos y URLs propias.
- **Tareas:** Creación, prioridades (`Baja`, `Media`, `Alta`, `Urgente`), estados (`Pendiente`, `En progreso`, `Completada`), fecha límite y búsqueda.
- **Notas:** Editor dividido con búsqueda, fijado de notas y guardado automático local en `~/Library/Application Support/Organiza/workspace.json`.
- **Trabajos de mantenimiento:** Registro de mantenimientos preventivos, correctivos e inspecciones con equipo/activo, responsable, fecha programada y cambio de estado.
- **Odoo y Microsoft Teams:** WebViews persistentes con URL editable por organización y soporte de cámara/micrófono.
- **3 cuentas activas de WhatsApp simultáneas:** Cada pestaña (`WhatsApp 1`, `WhatsApp 2`, `WhatsApp 3`) usa su propio `WKWebsiteDataStore(forIdentifier:)` con un UUID fijo y se mantiene viva en memoria dentro de un `ZStack`, por lo que las 3 sesiones permanecen abiertas al mismo tiempo sin mezclarse.

## Cómo compilar `.dmg` y `.app` en Codemagic

1. Sube este repositorio a **GitHub**.
2. En **Codemagic**, conecta el repositorio (`Add application` → GitHub).
3. Codemagic detectará automáticamente el archivo `codemagic.yaml` en la raíz (`macos-organiza-build`).
4. Ejecuta **Start new build**. Al terminar, descarga `Organiza-macOS.dmg` o `Organiza-macOS.zip` desde la pestaña **Artifacts**.
5. Como es una compilación personal sin firma de distribución de Apple, la primera vez que la abras en tu Mac haz clic derecho → **Abrir** (o ejecútala desde **Ajustes del Sistema → Privacidad y seguridad → Abrir de todas formas**).
