import React, {useId} from 'react';
import {AccountColorKey, getAccountColorMeta} from '../types';

interface IconProps {
  className?: string;
}

function MacTile({
  id,
  topColor,
  bottomColor,
  className = 'h-7 w-7',
  children,
}: {
  id: string;
  topColor: string;
  bottomColor: string;
  className?: string;
  children: React.ReactNode;
}) {
  return (
    <svg
      viewBox="0 0 32 32"
      fill="none"
      className={className}
      aria-hidden="true"
    >
      <defs>
        <linearGradient id={`tile-${id}`} x1="16" y1="1.5" x2="16" y2="30.5" gradientUnits="userSpaceOnUse">
          <stop stopColor={topColor} />
          <stop offset="1" stopColor={bottomColor} />
        </linearGradient>
        <linearGradient id={`rim-${id}`} x1="16" y1="1.5" x2="16" y2="30.5" gradientUnits="userSpaceOnUse">
          <stop stopColor="#FFFFFF" stopOpacity="0.34" />
          <stop offset="1" stopColor="#FFFFFF" stopOpacity="0.06" />
        </linearGradient>
      </defs>
      <rect x="1.5" y="1.5" width="29" height="29" rx="7.6" fill={`url(#tile-${id})`} />
      <rect x="1.9" y="1.9" width="28.2" height="28.2" rx="7.2" stroke={`url(#rim-${id})`} strokeWidth="0.8" />
      {children}
    </svg>
  );
}

export function WhatsAppAppIcon({
  className,
  colorKey = 'green',
}: IconProps & {colorKey?: AccountColorKey}) {
  const id = useId();
  const color = getAccountColorMeta(colorKey);
  return (
    <MacTile id={id} topColor={color.topHex} bottomColor={color.bottomHex} className={className}>
      <path
        d="M16 7.4C11.35 7.4 7.6 11.02 7.6 15.49C7.6 17.27 8.2 18.91 9.21 20.24L8.12 24.06L12.11 22.99C13.3 23.62 14.61 23.96 16 23.96C20.65 23.96 24.4 20.34 24.4 15.87C24.4 11.4 20.65 7.4 16 7.4Z"
        fill="#FFFFFF"
      />
      <path
        d="M13.55 12.18C13.34 11.73 13.12 11.72 12.92 11.71L12.39 11.7C12.2 11.7 11.9 11.77 11.64 12.04C11.38 12.32 10.66 12.97 10.66 14.31C10.66 15.65 11.66 16.95 11.8 17.13C11.94 17.31 13.73 20.13 16.57 21.22C18.92 22.13 19.4 21.95 19.91 21.9C20.42 21.85 21.56 21.24 21.79 20.6C22.02 19.96 22.02 19.41 21.95 19.29C21.88 19.18 21.69 19.11 21.41 18.97C21.13 18.83 19.77 18.18 19.51 18.09C19.26 18 19.07 17.95 18.89 18.23C18.7 18.5 18.17 19.11 18.01 19.29C17.85 19.48 17.68 19.5 17.4 19.36C17.12 19.23 16.22 18.93 15.16 18.01C14.33 17.29 13.77 16.4 13.61 16.12C13.45 15.85 13.59 15.7 13.73 15.56C13.86 15.43 14.01 15.23 14.15 15.07C14.29 14.91 14.33 14.79 14.43 14.61C14.52 14.43 14.47 14.27 14.4 14.13C14.33 13.99 13.8 12.71 13.55 12.18Z"
        fill={color.bottomHex}
      />
    </MacTile>
  );
}

export function SettingsAppIcon({
  className,
  active = false,
}: IconProps & {active?: boolean}) {
  const id = useId();
  return (
    <MacTile
      id={id}
      topColor={active ? '#3FB9FF' : '#717887'}
      bottomColor={active ? '#0A84FF' : '#3F4450'}
      className={className}
    >
      <circle cx="16" cy="16" r="3.4" stroke="#FFFFFF" strokeWidth="1.9" />
      <path
        d="M16 8.3V10.4M16 21.6V23.7M8.3 16H10.4M21.6 16H23.7M10.55 10.55L12.05 12.05M19.95 19.95L21.45 21.45M21.45 10.55L19.95 12.05M12.05 19.95L10.55 21.45"
        stroke="#FFFFFF"
        strokeWidth="2"
        strokeLinecap="round"
      />
    </MacTile>
  );
}

export function PrivacyAppIcon({
  className,
  active = false,
}: IconProps & {active?: boolean}) {
  const id = useId();
  return (
    <MacTile
      id={id}
      topColor={active ? '#D17FF9' : '#586073'}
      bottomColor={active ? '#8E32C9' : '#323743'}
      className={className}
    >
      <path
        d="M8.5 16C10.2 12.6 12.9 11 16 11C19.1 11 21.8 12.6 23.5 16C21.8 19.4 19.1 21 16 21C12.9 21 10.2 19.4 8.5 16Z"
        stroke="#FFFFFF"
        strokeWidth="1.8"
        strokeLinejoin="round"
      />
      <circle cx="16" cy="16" r="2.2" fill="#FFFFFF" />
      {active && (
        <line
          x1="9.6"
          y1="22.4"
          x2="22.4"
          y2="9.6"
          stroke="#FFFFFF"
          strokeWidth="2"
          strokeLinecap="round"
        />
      )}
    </MacTile>
  );
}

export function NewChatAppIcon({
  className,
  active = false,
}: IconProps & {active?: boolean}) {
  const id = useId();
  return (
    <MacTile
      id={id}
      topColor={active ? '#38D56F' : '#4E5B6B'}
      bottomColor={active ? '#139B42' : '#2C333D'}
      className={className}
    >
      <path
        d="M16 9.5V22.5M9.5 16H22.5"
        stroke="#FFFFFF"
        strokeWidth="2.4"
        strokeLinecap="round"
      />
    </MacTile>
  );
}

export function QuickRepliesAppIcon({
  className,
  active = false,
}: IconProps & {active?: boolean}) {
  const id = useId();
  return (
    <MacTile
      id={id}
      topColor={active ? '#FFB340' : '#586073'}
      bottomColor={active ? '#E07A00' : '#323743'}
      className={className}
    >
      <path
        d="M17.2 8.8L10.8 17.1H15.6L14.5 23.2L21.2 14.7H16.3L17.2 8.8Z"
        fill="#FFFFFF"
        stroke="#FFFFFF"
        strokeWidth="0.9"
        strokeLinejoin="round"
      />
    </MacTile>
  );
}

export function GlobalSearchAppIcon({
  className,
  active = false,
}: IconProps & {active?: boolean}) {
  const id = useId();
  return (
    <MacTile
      id={id}
      topColor={active ? '#5AC8FA' : '#586073'}
      bottomColor={active ? '#0A84FF' : '#323743'}
      className={className}
    >
      <circle cx="14.5" cy="14.5" r="4.8" stroke="#FFFFFF" strokeWidth="1.9" />
      <path
        d="M18.2 18.2L22.5 22.5"
        stroke="#FFFFFF"
        strokeWidth="2.1"
        strokeLinecap="round"
      />
    </MacTile>
  );
}

