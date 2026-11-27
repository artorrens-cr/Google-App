import {useId} from 'react';

interface IconProps {
  className?: string;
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

export function WhatsAppAppIcon({
  badgeNumber,
  className = 'h-5 w-5',
}: {
  badgeNumber: string;
  className?: string;
}) {
  const uid = useId();
  const bgId = `wa-bg-${uid}`;
  return (
    <div className={`relative inline-flex shrink-0 ${className}`}>
      <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className="h-full w-full">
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
      <span
        className="pointer-events-none absolute -right-1 -bottom-0.5 flex h-3.5 min-w-[14px] items-center justify-center rounded-full border border-white/25 bg-[#191b1f] px-0.5 text-[8.5px] font-bold leading-none text-white tabular-nums shadow-sm"
        aria-hidden="true"
      >
        {badgeNumber}
      </span>
    </div>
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
