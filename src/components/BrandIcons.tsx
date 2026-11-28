import {useId} from 'react';
import {
  Bolt,
  Briefcase,
  Building2,
  Cloud,
  Globe,
  Inbox,
  Lock,
  Mail,
  Send,
  Star,
  Tag,
  User,
} from 'lucide-react';
import {MailAccountCustomization, MailAccountId, MailIconColorPreset} from '../types';

interface IconProps {
  className?: string;
}

export const MAIL_COLOR_PRESETS: Array<{
  id: MailIconColorPreset;
  label: string;
  top: string;
  bottom: string;
  fg: string;
}> = [
  {id: 'blue', label: 'Azul', top: '#3FBAFF', bottom: '#0A84FF', fg: '#FFFFFF'},
  {id: 'indigo', label: 'Índigo', top: '#737AF1', bottom: '#4741C3', fg: '#FFFFFF'},
  {id: 'purple', label: 'Púrpura', top: '#9E63FF', bottom: '#6D28D9', fg: '#FFFFFF'},
  {id: 'pink', label: 'Rosa', top: '#FF456E', bottom: '#D11849', fg: '#FFFFFF'},
  {id: 'red', label: 'Rojo', top: '#FF5449', bottom: '#D92D20', fg: '#FFFFFF'},
  {id: 'orange', label: 'Naranja', top: '#FF9F0A', bottom: '#E05A0C', fg: '#FFFFFF'},
  {id: 'emerald', label: 'Verde', top: '#3FDF79', bottom: '#13A64A', fg: '#FFFFFF'},
  {id: 'teal', label: 'Turquesa', top: '#40D1C9', bottom: '#0E948C', fg: '#FFFFFF'},
  {id: 'graphite', label: 'Grafito', top: '#474C56', bottom: '#272A30', fg: '#FFFFFF'},
  {id: 'white', label: 'Blanco', top: '#FFFFFF', bottom: '#ECEFF4', fg: '#1D1F23'},
];

export const CURATED_MAIL_SYMBOLS: Array<{key: string; label: string}> = [
  {key: 'envelope', label: 'Sobre'},
  {key: 'inbox', label: 'Bandeja'},
  {key: 'send', label: 'Envío'},
  {key: 'briefcase', label: 'Trabajo'},
  {key: 'building', label: 'Empresa'},
  {key: 'user', label: 'Personal'},
  {key: 'star', label: 'VIP'},
  {key: 'globe', label: 'Web'},
  {key: 'cloud', label: 'Nube'},
  {key: 'lock', label: 'Privado'},
  {key: 'bolt', label: 'Rápido'},
  {key: 'tag', label: 'Etiqueta'},
];

export function defaultMailCustomization(account: MailAccountId): MailAccountCustomization {
  const defaultPresetMap: Record<MailAccountId, MailIconColorPreset> = {
    gmail: 'red',
    outlookPersonal: 'blue',
    microsoft365: 'indigo',
    icloud: 'teal',
    hostinger: 'purple',
  };
  const defaultMonogramMap: Record<MailAccountId, string> = {
    gmail: 'GM',
    outlookPersonal: 'OL',
    microsoft365: 'M3',
    icloud: 'IC',
    hostinger: 'H',
  };
  return {
    mode: 'brand',
    symbolKey: 'envelope',
    monogram: defaultMonogramMap[account],
    colorPreset: defaultPresetMap[account],
    customLabel: '',
  };
}

function renderSymbolGlyph(key: string, color: string, iconClassName: string) {
  const props = {className: iconClassName, style: {color}, strokeWidth: 2.2};
  switch (key) {
    case 'inbox':
      return <Inbox {...props} />;
    case 'send':
      return <Send {...props} />;
    case 'briefcase':
      return <Briefcase {...props} />;
    case 'building':
      return <Building2 {...props} />;
    case 'user':
      return <User {...props} />;
    case 'star':
      return <Star {...props} />;
    case 'globe':
      return <Globe {...props} />;
    case 'cloud':
      return <Cloud {...props} />;
    case 'lock':
      return <Lock {...props} />;
    case 'bolt':
      return <Bolt {...props} />;
    case 'tag':
      return <Tag {...props} />;
    case 'envelope':
    default:
      return <Mail {...props} />;
  }
}

export function MailAccountBrandTile({
  account,
  customization,
  className = 'h-[22px] w-[22px]',
  large = false,
}: {
  account: MailAccountId;
  customization?: MailAccountCustomization;
  className?: string;
  large?: boolean;
}) {
  const custom = customization ?? defaultMailCustomization(account);
  const preset =
    MAIL_COLOR_PRESETS.find((p) => p.id === custom.colorPreset) ?? MAIL_COLOR_PRESETS[0];

  if (custom.mode === 'image' && custom.customImageDataUrl) {
    return (
      <img
        src={custom.customImageDataUrl}
        alt=""
        className={`${className} shrink-0 rounded-[26.5%] border border-white/25 object-cover shadow-sm`}
      />
    );
  }

  if (custom.mode === 'symbol') {
    return (
      <span
        className={`${className} relative inline-flex shrink-0 items-center justify-center rounded-[26.5%] border border-white/25 shadow-sm`}
        style={{
          background: `linear-gradient(180deg, ${preset.top} 0%, ${preset.bottom} 100%)`,
        }}
      >
        {renderSymbolGlyph(custom.symbolKey, preset.fg, large ? 'h-[52%] w-[52%]' : 'h-[54%] w-[54%]')}
      </span>
    );
  }

  if (custom.mode === 'monogram') {
    const txt = (custom.monogram || defaultMailCustomization(account).monogram).slice(0, 3);
    return (
      <span
        className={`${className} relative inline-flex shrink-0 items-center justify-center rounded-[26.5%] border border-white/25 font-bold leading-none tracking-tight shadow-sm`}
        style={{
          background: `linear-gradient(180deg, ${preset.top} 0%, ${preset.bottom} 100%)`,
          color: preset.fg,
          fontSize: large ? (txt.length === 1 ? '24px' : '18px') : txt.length === 1 ? '11.5px' : '9px',
        }}
      >
        {txt}
      </span>
    );
  }

  switch (account) {
    case 'gmail':
      return <GmailLogoIcon className={className} />;
    case 'outlookPersonal':
      return <OutlookLogoIcon className={className} />;
    case 'microsoft365':
      return <Microsoft365LogoIcon className={className} />;
    case 'icloud':
      return <ICloudLogoIcon className={className} />;
    case 'hostinger':
      return <HostingerLogoIcon className={className} />;
  }
}

export function TasksAppIcon({className = 'h-5 w-5'}: IconProps) {
  const uid = useId();
  const bgId = `tasks-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#3FBAFF" />
          <stop offset="100%" stopColor="#0A84FF" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <circle cx="7.2" cy="7.8" r="1.35" fill="#FFFFFF" />
      <rect x="10.2" y="6.8" width="7.4" height="2" rx="1" fill="#FFFFFF" fillOpacity="0.95" />
      <circle cx="7.2" cy="12" r="1.35" fill="#FFFFFF" />
      <rect x="10.2" y="11" width="7.4" height="2" rx="1" fill="#FFFFFF" fillOpacity="0.95" />
      <circle cx="7.2" cy="16.2" r="1.35" fill="#FFFFFF" />
      <rect x="10.2" y="15.2" width="7.4" height="2" rx="1" fill="#FFFFFF" fillOpacity="0.95" />
    </svg>
  );
}

export function NotesAppIcon({className = 'h-5 w-5'}: IconProps) {
  const uid = useId();
  const topId = `notes-top-${uid}`;
  const paperId = `notes-paper-${uid}`;
  const clipId = `notes-clip-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={paperId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#FDFCF8" />
          <stop offset="100%" stopColor="#E9E6DF" />
        </linearGradient>
        <linearGradient id={topId} x1="12" y1="1.5" x2="12" y2="8" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#FFD23F" />
          <stop offset="100%" stopColor="#F5A60B" />
        </linearGradient>
        <clipPath id={clipId}>
          <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" />
        </clipPath>
      </defs>
      <g clipPath={`url(#${clipId})`}>
        <rect x="1.5" y="1.5" width="21" height="21" fill={`url(#${paperId})`} />
        <rect x="1.5" y="1.5" width="21" height="6.6" fill={`url(#${topId})`} />
        <rect x="1.5" y="8.1" width="21" height="0.7" fill="#000000" fillOpacity="0.1" />
        <rect x="4.5" y="11.4" width="15" height="1" rx="0.5" fill="#C7C2B8" />
        <rect x="4.5" y="14.7" width="15" height="1" rx="0.5" fill="#C7C2B8" />
        <rect x="4.5" y="18" width="11.5" height="1" rx="0.5" fill="#C7C2B8" />
      </g>
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
    </svg>
  );
}

export function MaintenanceAppIcon({className = 'h-5 w-5'}: IconProps) {
  const uid = useId();
  const bgId = `maint-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#FF9F0A" />
          <stop offset="100%" stopColor="#E05A0C" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <path
        d="M15.7 6.8a3.6 3.6 0 0 0-4.65 4.46l-4.27 4.27a1.35 1.35 0 1 0 1.9 1.9l4.28-4.27A3.6 3.6 0 0 0 17.4 8.5l-1.95 1.95-1.7-1.7L15.7 6.8Z"
        fill="#FFFFFF"
      />
    </svg>
  );
}

export function SafariAppIcon({className = 'h-5 w-5'}: IconProps) {
  const uid = useId();
  const bgId = `safari-bg-${uid}`;
  const dialId = `safari-dial-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#FFFFFF" />
          <stop offset="100%" stopColor="#E7EBF1" />
        </linearGradient>
        <linearGradient id={dialId} x1="12" y1="4.2" x2="12" y2="19.8" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#2AB0FF" />
          <stop offset="100%" stopColor="#006BF5" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="black"
        strokeOpacity="0.08"
        strokeWidth="0.7"
      />
      <circle cx="12" cy="12" r="7.8" fill={`url(#${dialId})`} />
      <circle cx="12" cy="12" r="7.4" stroke="white" strokeOpacity="0.22" strokeWidth="0.6" />
      <g transform="rotate(45 12 12)">
        <polygon points="12,5.6 13.7,12 10.3,12" fill="#FF4038" />
        <polygon points="12,18.4 13.7,12 10.3,12" fill="#FFFFFF" />
      </g>
    </svg>
  );
}

export function MailAppIcon({className = 'h-5 w-5'}: IconProps) {
  const uid = useId();
  const bgId = `mail-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#5AC8FA" />
          <stop offset="100%" stopColor="#007AFF" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <rect x="5.5" y="7.5" width="13" height="9" rx="1.6" fill="#FFFFFF" />
      <path
        d="M6.3 8.3 12 12.6l5.7-4.3"
        stroke="#0A84FF"
        strokeWidth="1.45"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}

export function OdooLogoIcon({className = 'h-5 w-5'}: IconProps) {
  const uid = useId();
  const bgId = `odoo-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#B063A2" />
          <stop offset="100%" stopColor="#714169" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <circle cx="12" cy="12" r="4.8" stroke="#FFFFFF" strokeWidth="3.1" />
    </svg>
  );
}

export function TeamsLogoIcon({className = 'h-5 w-5'}: IconProps) {
  const uid = useId();
  const bgId = `teams-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#737AF1" />
          <stop offset="100%" stopColor="#4741C3" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <circle cx="15.8" cy="9.2" r="1.8" fill="#FFFFFF" fillOpacity="0.62" />
      <rect x="13.2" y="11.4" width="5.2" height="5.2" rx="1.8" fill="#FFFFFF" fillOpacity="0.56" />
      <rect x="5.4" y="7.6" width="9.2" height="9.2" rx="2.1" fill="#FFFFFF" />
      <path d="M7.6 10.1h4.8v1.3h-1.7v3.6H9.3v-3.6H7.6v-1.3Z" fill="#504FC9" />
    </svg>
  );
}

export function WhatsAppAppIcon({className = 'h-5 w-5'}: IconProps) {
  const uid = useId();
  const bgId = `wa-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#3FDF79" />
          <stop offset="100%" stopColor="#13A64A" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <path
        d="M12 6.2c-3.25 0-5.85 2.48-5.85 5.54 0 1.24.43 2.4 1.18 3.33l-.77 2.55 2.66-.75a6.05 6.05 0 0 0 2.78.66c3.25 0 5.85-2.48 5.85-5.54C17.85 8.68 15.25 6.2 12 6.2Z"
        fill="#FFFFFF"
      />
      <path
        d="M10.15 9.6c-.18-.4-.38-.4-.55-.41h-.47c-.16 0-.42.06-.64.3-.22.24-.84.82-.84 2 0 1.17.86 2.31.98 2.47.12.16 1.66 2.65 4.1 3.6 2.02.8 2.43.64 2.87.6.44-.04 1.42-.58 1.62-1.14.2-.56.2-1.04.14-1.14-.06-.1-.22-.16-.46-.28-.24-.12-1.42-.7-1.64-.78-.22-.08-.38-.12-.54.12-.16.24-.62.78-.76.94-.14.16-.28.18-.52.06-.24-.12-1.01-.37-1.92-1.18-.71-.63-1.19-1.41-1.33-1.65-.14-.24-.01-.37.1-.49.11-.11.24-.28.36-.42.12-.14.16-.24.24-.4.08-.16.04-.3-.02-.42-.06-.12-.53-1.3-.74-1.78Z"
        fill="#18B051"
      />
    </svg>
  );
}

export function GmailLogoIcon({className = 'h-4 w-4'}: IconProps) {
  const uid = useId();
  const bgId = `gmail-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#FFFFFF" />
          <stop offset="100%" stopColor="#EFF1F5" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <path d="M5.2 9.4V16.8a1.2 1.2 0 0 0 1.2 1.2h2.1v-5.7L5.2 9.4Z" fill="#4285F4" />
      <path d="M18.8 9.4V16.8a1.2 1.2 0 0 1-1.2 1.2h-2.1v-5.7l3.3-2.9Z" fill="#34A853" />
      <path d="M15.5 12.3V7.9l2.4-1.8A1.15 1.15 0 0 1 18.8 9.4l-3.3 2.9Z" fill="#FBBC05" />
      <path d="M8.5 12.3V7.9L6.1 6.1A1.15 1.15 0 0 0 5.2 9.4l3.3 2.9Z" fill="#C5221F" />
      <path d="M8.5 7.9 12 10.6l3.5-2.7v4.4L12 15l-3.5-2.7V7.9Z" fill="#EA4335" />
    </svg>
  );
}

export function OutlookLogoIcon({className = 'h-4 w-4'}: IconProps) {
  const uid = useId();
  const bgId = `outlook-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#28A8EA" />
          <stop offset="100%" stopColor="#0078D4" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <rect x="9.5" y="6.8" width="9.2" height="10.4" rx="1.5" fill="#FFFFFF" fillOpacity="0.92" />
      <path d="M9.7 8.4 14.1 11.4 18.5 8.4" stroke="#0078D4" strokeWidth="1.2" strokeLinecap="round" />
      <rect x="4.8" y="8.2" width="7.6" height="7.6" rx="1.6" fill="#005DB0" />
      <circle cx="8.6" cy="12" r="2" stroke="#FFFFFF" strokeWidth="1.35" />
    </svg>
  );
}

export function Microsoft365LogoIcon({className = 'h-4 w-4'}: IconProps) {
  const uid = useId();
  const bgId = `m365-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#33373E" />
          <stop offset="100%" stopColor="#202329" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.22"
        strokeWidth="0.7"
      />
      <rect x="6" y="6" width="5.3" height="5.3" rx="1" fill="#F25022" />
      <rect x="12.7" y="6" width="5.3" height="5.3" rx="1" fill="#7FBA00" />
      <rect x="6" y="12.7" width="5.3" height="5.3" rx="1" fill="#00A4EF" />
      <rect x="12.7" y="12.7" width="5.3" height="5.3" rx="1" fill="#FFB900" />
    </svg>
  );
}

export function ICloudLogoIcon({className = 'h-4 w-4'}: IconProps) {
  const uid = useId();
  const bgId = `icloud-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#5AC8FA" />
          <stop offset="100%" stopColor="#007AFF" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <path
        d="M8.1 16.4h8.1a3.2 3.2 0 0 0 .38-6.38 4.2 4.2 0 0 0-8.05-.92 3.35 3.35 0 0 0-.43 7.3Z"
        fill="#FFFFFF"
      />
    </svg>
  );
}

export function HostingerLogoIcon({className = 'h-4 w-4'}: IconProps) {
  const uid = useId();
  const bgId = `host-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#7C3AED" />
          <stop offset="100%" stopColor="#5B21B6" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <path d="M8.2 7.2v9.6h2.2v-3.9h3.2v3.9h2.2V7.2h-2.2v3.7h-3.2V7.2H8.2Z" fill="#FFFFFF" />
    </svg>
  );
}

export function DualMonitorAppIcon({
  active = false,
  className = 'h-5 w-5',
}: IconProps & {active?: boolean}) {
  const uid = useId();
  const bgId = `dual-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor={active ? '#3FBAFF' : '#4F5D77'} />
          <stop offset="100%" stopColor={active ? '#0A84FF' : '#2D3647'} />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <rect x="5.6" y="7.1" width="5.7" height="9.8" rx="1.4" fill="#FFFFFF" />
      <rect x="12.7" y="7.1" width="5.7" height="9.8" rx="1.4" fill="#FFFFFF" fillOpacity="0.92" />
    </svg>
  );
}

export function CalculatorAppIcon({
  active = false,
  className = 'h-5 w-5',
}: IconProps & {active?: boolean}) {
  const uid = useId();
  const bgId = `calc-bg-${uid}`;
  const orangeId = `calc-orange-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor={active ? '#535865' : '#464B56'} />
          <stop offset="100%" stopColor="#22242B" />
        </linearGradient>
        <linearGradient id={orangeId} x1="16" y1="10.2" x2="16" y2="18.6" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#FFA61E" />
          <stop offset="100%" stopColor="#EB6B0A" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <rect
        x="5.4"
        y="5.2"
        width="13.2"
        height="3.6"
        rx="1.2"
        fill="#171A20"
        stroke="white"
        strokeOpacity="0.14"
        strokeWidth="0.5"
      />
      <rect x="5.4" y="10.2" width="3.7" height="3.7" rx="1.05" fill="#B8BEC9" />
      <rect x="10.15" y="10.2" width="3.7" height="3.7" rx="1.05" fill="#B8BEC9" />
      <rect x="5.4" y="14.9" width="3.7" height="3.7" rx="1.05" fill="#B8BEC9" />
      <rect x="10.15" y="14.9" width="3.7" height="3.7" rx="1.05" fill="#B8BEC9" />
      <rect x="14.9" y="10.2" width="3.7" height="8.4" rx="1.2" fill={`url(#${orangeId})`} />
    </svg>
  );
}

export function YouTubeMusicAppIcon({
  playing = false,
  className = 'h-6 w-6',
}: IconProps & {playing?: boolean}) {
  const uid = useId();
  const bgId = `ytm-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#FF2E2E" />
          <stop offset="100%" stopColor="#C70A0E" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      {playing ? (
        <>
          <rect x="7.2" y="10.5" width="2.4" height="6.8" rx="1.2" fill="#FFFFFF" />
          <rect x="10.8" y="6.8" width="2.4" height="10.5" rx="1.2" fill="#FFFFFF" />
          <rect x="14.4" y="11.6" width="2.4" height="5.7" rx="1.2" fill="#FFFFFF" />
        </>
      ) : (
        <>
          <circle cx="12" cy="12" r="5.6" stroke="#FFFFFF" strokeOpacity="0.95" strokeWidth="1.5" />
          <path d="M10.4 9.35 15.1 12l-4.7 2.65V9.35Z" fill="#FFFFFF" />
        </>
      )}
    </svg>
  );
}

export function CloudSyncAppIcon({
  connected = false,
  className = 'h-5 w-5',
}: IconProps & {connected?: boolean}) {
  const uid = useId();
  const bgId = `cloud-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor={connected ? '#38D56F' : '#4A4F5A'} />
          <stop offset="100%" stopColor={connected ? '#139B42' : '#272A31'} />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <path
        d="M8.1 16.3h8.1a3.1 3.1 0 0 0 .35-6.18 4.05 4.05 0 0 0-7.75-.88 3.25 3.25 0 0 0-.7 7.06Z"
        fill="#FFFFFF"
      />
      {connected ? (
        <path
          d="M12 10.6v3.6m0 0-1.5-1.5M12 14.2l1.5-1.5"
          stroke="#139B42"
          strokeWidth="1.45"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      ) : (
        <path
          d="M6.8 6.8 17.2 17.2"
          stroke="#272A31"
          strokeWidth="1.9"
          strokeLinecap="round"
        />
      )}
    </svg>
  );
}

export function SettingsAppIcon({
  active = false,
  className = 'h-5 w-5',
}: IconProps & {active?: boolean}) {
  const uid = useId();
  const bgId = `settings-bg-${uid}`;
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <defs>
        <linearGradient id={bgId} x1="12" y1="1.5" x2="12" y2="22.5" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor={active ? '#3FBAFF' : '#717887'} />
          <stop offset="100%" stopColor={active ? '#0A84FF' : '#3F444F'} />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="21" height="21" rx="5.5" fill={`url(#${bgId})`} />
      <rect
        x="1.85"
        y="1.85"
        width="20.3"
        height="20.3"
        rx="5.15"
        stroke="white"
        strokeOpacity="0.28"
        strokeWidth="0.7"
      />
      <path
        fillRule="evenodd"
        clipRule="evenodd"
        d="M10.95 5.9h2.1l.35 1.55c.4.14.77.33 1.12.56l1.46-.65 1.48 1.48-.65 1.46c.23.35.42.72.56 1.12l1.55.35v2.1l-1.55.35a4.8 4.8 0 0 1-.56 1.12l.65 1.46-1.48 1.48-1.46-.65c-.35.23-.72.42-1.12.56l-.35 1.55h-2.1l-.35-1.55a4.8 4.8 0 0 1-1.12-.56l-1.46.65-1.48-1.48.65-1.46a4.8 4.8 0 0 1-.56-1.12l-1.55-.35v-2.1l1.55-.35c.14-.4.33-.77.56-1.12l-.65-1.46 1.48-1.48 1.46.65c.35-.23.72-.42 1.12-.56l.35-1.55ZM12 14.1a2.1 2.1 0 1 0 0-4.2 2.1 2.1 0 0 0 0 4.2Z"
        fill="#FFFFFF"
      />
    </svg>
  );
}

