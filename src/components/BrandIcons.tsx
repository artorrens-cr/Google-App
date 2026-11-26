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
