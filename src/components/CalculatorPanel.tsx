import {useEffect, useState} from 'react';
import {Check, Copy, X} from 'lucide-react';

interface CalculatorPanelProps {
  isOpen: boolean;
  onClose: () => void;
}

const ROWS: string[][] = [
  ['AC', '±', '%', '÷'],
  ['7', '8', '9', '×'],
  ['4', '5', '6', '-'],
  ['1', '2', '3', '+'],
  ['0', '.', '⌫', '='],
];

function formatNumber(val: number): string {
  if (Number.isInteger(val) && Math.abs(val) < 1e12) {
    return String(val);
  }
  return Number(val.toPrecision(10)).toString();
}

export function CalculatorPanel({isOpen, onClose}: CalculatorPanelProps) {
  const [display, setDisplay] = useState('0');
  const [accumulator, setAccumulator] = useState<number | null>(null);
  const [pendingOp, setPendingOp] = useState<string | null>(null);
  const [shouldReset, setShouldReset] = useState(false);
  const [copied, setCopied] = useState(false);

  const applyPending = (rhsValue: number, op: string | null, lhsValue: number | null): number => {
    if (op === null || lhsValue === null) return rhsValue;
    switch (op) {
      case '+':
        return lhsValue + rhsValue;
      case '-':
        return lhsValue - rhsValue;
      case '×':
        return lhsValue * rhsValue;
      case '÷':
        return rhsValue === 0 ? 0 : lhsValue / rhsValue;
      default:
        return rhsValue;
    }
  };

  const handleKey = (key: string) => {
    if (key === 'AC') {
      setDisplay('0');
      setAccumulator(null);
      setPendingOp(null);
      setShouldReset(false);
      return;
    }
    if (key === '±') {
      const n = parseFloat(display);
      if (!Number.isNaN(n) && n !== 0) setDisplay(formatNumber(-n));
      return;
    }
    if (key === '%') {
      const n = parseFloat(display);
      if (!Number.isNaN(n)) setDisplay(formatNumber(n / 100));
      return;
    }
    if (key === '⌫') {
      if (shouldReset) return;
      setDisplay((prev) => (prev.length > 1 ? prev.slice(0, -1) : '0'));
      return;
    }
    if (key === '.') {
      if (shouldReset) {
        setDisplay('0.');
        setShouldReset(false);
      } else if (!display.includes('.')) {
        setDisplay((prev) => prev + '.');
      }
      return;
    }
    if (['+', '-', '×', '÷'].includes(key)) {
      const rhs = parseFloat(display) || 0;
      const result = applyPending(rhs, pendingOp, accumulator);
      setAccumulator(result);
      setDisplay(formatNumber(result));
      setPendingOp(key);
      setShouldReset(true);
      return;
    }
    if (key === '=') {
      const rhs = parseFloat(display) || 0;
      const result = applyPending(rhs, pendingOp, accumulator);
      setAccumulator(result);
      setDisplay(formatNumber(result));
      setPendingOp(null);
      setShouldReset(true);
      return;
    }

    // Digit
    if (shouldReset || display === '0') {
      setDisplay(key);
      setShouldReset(false);
    } else if (display.length < 14) {
      setDisplay((prev) => prev + key);
    }
  };

  useEffect(() => {
    if (!isOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) return;
      if (/^[0-9]$/.test(e.key)) handleKey(e.key);
      else if (e.key === '.') handleKey('.');
      else if (e.key === '+') handleKey('+');
      else if (e.key === '-') handleKey('-');
      else if (e.key === '*') handleKey('×');
      else if (e.key === '/') {
        e.preventDefault();
        handleKey('÷');
      } else if (e.key === 'Enter' || e.key === '=') handleKey('=');
      else if (e.key === 'Backspace') handleKey('⌫');
      else if (e.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  });

  if (!isOpen) return null;

  const handleCopy = async () => {
    try {
      await navigator.clipboard.writeText(display);
      setCopied(true);
      setTimeout(() => setCopied(false), 1500);
    } catch {
      // Ignore clipboard failure
    }
  };

  return (
    <div
      className="fixed top-16 right-6 z-40 w-64 rounded-xl border border-slate-800 bg-slate-900 p-3.5 shadow-2xl"
      role="dialog"
      aria-label="Calculadora"
    >
      <div className="mb-2.5 flex items-center justify-between">
        <span className="text-xs font-semibold text-slate-300">Calculadora</span>
        <div className="flex items-center gap-1">
          <button
            type="button"
            onClick={handleCopy}
            className="rounded p-1 text-slate-400 hover:bg-slate-800 hover:text-slate-100"
            title="Copiar resultado"
            aria-label="Copiar resultado"
          >
            {copied ? <Check className="h-3.5 w-3.5 text-emerald-400" /> : <Copy className="h-3.5 w-3.5" />}
          </button>
          <button
            type="button"
            onClick={onClose}
            className="rounded p-1 text-slate-400 hover:bg-slate-800 hover:text-slate-100"
            aria-label="Cerrar calculadora"
          >
            <X className="h-3.5 w-3.5" />
          </button>
        </div>
      </div>

      <div className="mb-3 rounded-lg border border-slate-800 bg-slate-950 px-3 py-2.5 text-right font-mono text-2xl font-medium text-slate-100 tabular-nums">
        <span className="block truncate">{display}</span>
      </div>

      <div className="space-y-2">
        {ROWS.map((row, rIdx) => (
          <div key={rIdx} className="grid grid-cols-4 gap-2">
            {row.map((key) => {
              const isOp = ['÷', '×', '-', '+', '='].includes(key);
              const isFn = ['AC', '±', '%', '⌫'].includes(key);
              const isActiveOp = isOp && pendingOp === key;

              return (
                <button
                  key={key}
                  type="button"
                  onClick={() => handleKey(key)}
                  className={`h-9 rounded-lg text-sm font-semibold transition-colors ${
                    isActiveOp
                      ? 'bg-amber-500 text-white'
                      : isOp
                        ? 'bg-blue-600 text-white hover:bg-blue-500'
                        : isFn
                          ? 'bg-slate-700 text-slate-100 hover:bg-slate-600'
                          : 'bg-slate-800 text-slate-100 hover:bg-slate-700'
                  }`}
                >
                  {key}
                </button>
              );
            })}
          </div>
        ))}
      </div>
    </div>
  );
}
