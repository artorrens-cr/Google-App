export function OdooLogoIcon({className = 'h-4 w-4'}: {className?: string}) {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      aria-hidden="true"
      className={className}
    >
      <circle
        cx="12"
        cy="12"
        r="6.75"
        stroke="#A46698"
        strokeWidth="4.5"
      />
    </svg>
  );
}

export function TeamsLogoIcon({className = 'h-4 w-4'}: {className?: string}) {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      aria-hidden="true"
      className={className}
    >
      {/* Back-right person */}
      <circle cx="17.8" cy="7.4" r="2.1" fill="#7B83EB" />
      <path
        d="M14.8 10.6c0-.55.45-1 1-1h3.3c.94 0 1.7.76 1.7 1.7v3.2a2.6 2.6 0 0 1-2.6 2.6h-1.4v-6.5h-2Z"
        fill="#7B83EB"
      />
      {/* Center-right person */}
      <circle cx="12.7" cy="6.1" r="2.65" fill="#5059C9" />
      <path
        d="M8.7 10.2c0-.72.58-1.3 1.3-1.3h5.1c1.1 0 2 .9 2 2v4.4a3.6 3.6 0 0 1-3.6 3.6h-1.2a3.6 3.6 0 0 1-3.6-3.6v-5.1Z"
        fill="#5059C9"
      />
      {/* Front-left T badge */}
      <rect
        x="2.2"
        y="6.4"
        width="11.2"
        height="11.2"
        rx="2.3"
        fill="#4B53BC"
        stroke="#0F172A"
        strokeOpacity="0.35"
        strokeWidth="0.6"
      />
      <path
        d="M5.15 9.45h5.3v1.35H8.55v4.45H7.05V10.8h-1.9V9.45Z"
        fill="#FFFFFF"
      />
    </svg>
  );
}

export function GmailLogoIcon({className = 'h-4 w-4'}: {className?: string}) {
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <path d="M3 7.5V17a2 2 0 0 0 2 2h2.2V11.2L3 7.5Z" fill="#4285F4" />
      <path d="M21 7.5V17a2 2 0 0 1-2 2h-2.2V11.2L21 7.5Z" fill="#34A853" />
      <path d="M16.8 11.2V5.8l3.1-2.3A1.5 1.5 0 0 1 21 7.5l-4.2 3.7Z" fill="#FBBC05" />
      <path d="M7.2 11.2V5.8L4.1 3.5A1.5 1.5 0 0 0 3 7.5l4.2 3.7Z" fill="#C5221F" />
      <path d="M7.2 5.8 12 9.4l4.8-3.6v5.4L12 14.8l-4.8-3.6V5.8Z" fill="#EA4335" />
    </svg>
  );
}

export function OutlookLogoIcon({className = 'h-4 w-4'}: {className?: string}) {
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <rect x="8.5" y="4" width="12.5" height="16" rx="2" fill="#0A2767" />
      <path d="M8.5 7.5 15 11.5 21 7.5V6a2 2 0 0 0-2-2h-8.5a2 2 0 0 0-2 2v1.5Z" fill="#28A8EA" />
      <rect x="2.5" y="6.5" width="11" height="11" rx="2.2" fill="#0078D4" />
      <circle cx="8" cy="12" r="2.7" stroke="#FFFFFF" strokeWidth="1.6" />
    </svg>
  );
}

export function Microsoft365LogoIcon({className = 'h-4 w-4'}: {className?: string}) {
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <rect x="3" y="3" width="8.2" height="8.2" rx="1.2" fill="#F25022" />
      <rect x="12.8" y="3" width="8.2" height="8.2" rx="1.2" fill="#7FBA00" />
      <rect x="3" y="12.8" width="8.2" height="8.2" rx="1.2" fill="#00A4EF" />
      <rect x="12.8" y="12.8" width="8.2" height="8.2" rx="1.2" fill="#FFB900" />
    </svg>
  );
}

export function ICloudLogoIcon({className = 'h-4 w-4'}: {className?: string}) {
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <path
        d="M7.2 18.2h10.1a4.2 4.2 0 0 0 .5-8.37 5.5 5.5 0 0 0-10.55-1.2A4.4 4.4 0 0 0 7.2 18.2Z"
        fill="#38BDF8"
      />
    </svg>
  );
}

export function HostingerLogoIcon({className = 'h-4 w-4'}: {className?: string}) {
  return (
    <svg viewBox="0 0 24 24" fill="none" aria-hidden="true" className={className}>
      <rect x="3" y="3" width="18" height="18" rx="4" fill="#673DE6" />
      <path
        d="M8.2 7.2v9.6h2.2v-3.9h3.2v3.9h2.2V7.2h-2.2v3.7h-3.2V7.2H8.2Z"
        fill="#FFFFFF"
      />
    </svg>
  );
}

