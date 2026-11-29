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

