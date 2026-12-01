import 'dotenv/config';
import express, {type Request, type Response} from 'express';
import {GoogleGenAI} from '@google/genai';
import fs from 'node:fs';
import path from 'node:path';

const PORT = Number(process.env.PORT) || 3000;
const IS_PRODUCTION = process.env.NODE_ENV === 'production';

const ALLOWED_AUDIO_MIME_TYPES = new Set([
  'audio/ogg',
  'audio/opus',
  'audio/mpeg',
  'audio/mp3',
  'audio/mp4',
  'audio/m4a',
  'audio/x-m4a',
  'audio/aac',
  'audio/wav',
  'audio/x-wav',
  'audio/webm',
  'audio/flac',
]);

function normalizeAudioMimeType(rawMime?: string): string {
  const base = (rawMime || '').toLowerCase().split(';')[0].trim();
  if (!base) return 'audio/ogg';
  if (base === 'audio/opus' || base === 'application/ogg') return 'audio/ogg';
  if (base === 'audio/x-m4a' || base === 'audio/m4a') return 'audio/mp4';
  if (base === 'audio/mp3') return 'audio/mpeg';
  if (base === 'audio/x-wav') return 'audio/wav';
  if (ALLOWED_AUDIO_MIME_TYPES.has(base)) return base;
  if (base.startsWith('audio/')) return base;
  return 'audio/ogg';
}

interface TranscribeRequestBody {
  audioBase64?: unknown;
  mimeType?: unknown;
  contactName?: unknown;
}

async function startServer() {
  const app = express();

  app.use((req, res, next) => {
    if (req.path.startsWith('/api/')) {
      res.setHeader('Access-Control-Allow-Origin', '*');
      res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
      res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
      if (req.method === 'OPTIONS') {
        res.status(204).end();
        return;
      }
    }
    next();
  });

  app.use(express.json({limit: '25mb'}));

  app.get('/api/health', (_req: Request, res: Response) => {
    res.json({ok: true});
  });

  app.post('/api/transcribe', async (req: Request, res: Response) => {
    try {
      const body = (req.body || {}) as TranscribeRequestBody;
      const rawInput = typeof body.audioBase64 === 'string' ? body.audioBase64.trim() : '';
      if (!rawInput) {
        res.status(400).json({error: 'Falta el audio para transcribir.'});
        return;
      }

      let extractedMime = typeof body.mimeType === 'string' ? body.mimeType : '';
      let base64Data = rawInput;
      const dataUrlMatch = /^data:([^;]+);base64,(.+)$/is.exec(rawInput);
      if (dataUrlMatch) {
        extractedMime = extractedMime || dataUrlMatch[1];
        base64Data = dataUrlMatch[2].replace(/\s+/g, '');
      } else {
        base64Data = rawInput.replace(/\s+/g, '');
      }

      if (base64Data.length < 32) {
        res.status(400).json({error: 'El archivo de audio está vacío o es inválido.'});
        return;
      }

      if (base64Data.length > 26 * 1024 * 1024) {
        res.status(413).json({error: 'El audio supera el límite máximo permitido (20 MB).'});
        return;
      }

      const apiKey = (process.env.GEMINI_API_KEY || '').trim();
      if (!apiKey) {
        res.status(503).json({error: 'Servicio de transcripción no configurado en el servidor.'});
        return;
      }

      const mimeType = normalizeAudioMimeType(extractedMime);
      const ai = new GoogleGenAI({
        apiKey,
        httpOptions: {headers: {'User-Agent': 'aistudio-build'}},
      });

      const response = await ai.models.generateContent({
        model: 'gemini-3.5-transcribe',
        contents: [
          {
            role: 'user',
            parts: [
              {
                inlineData: {
                  mimeType,
                  data: base64Data,
                },
              },
              {
                text: 'Transcribe esta nota de voz de WhatsApp de forma fiel y exacta en su idioma original, manteniendo puntuación natural. Devuelve únicamente el texto transcrito sin encabezados ni comentarios adicionales.',
              },
            ],
          },
        ],
      });

      const transcript = (response.text || '').trim();
      if (!transcript) {
        res.status(422).json({error: 'No se detectó voz comprensible en el audio.'});
        return;
      }

      res.json({text: transcript, mimeType});
    } catch (error) {
      const message =
        error instanceof Error ? error.message : 'Error inesperado al transcribir el audio.';
      console.error('Transcribe error:', message);
      res.status(500).json({error: 'No se pudo transcribir la nota de voz. Inténtalo de nuevo.'});
    }
  });

  if (!IS_PRODUCTION) {
    const {createServer: createViteServer} = await import('vite');
    const vite = await createViteServer({
      server: {middlewareMode: true},
      appType: 'spa',
    });
    app.use(vite.middlewares);
  } else {
    const distDir = path.resolve(process.cwd(), 'dist');
    const indexPath = path.join(distDir, 'index.html');
    app.use(express.static(distDir));
    app.get('*', (_req: Request, res: Response) => {
      if (fs.existsSync(indexPath)) {
        res.sendFile(indexPath);
      } else {
        res.status(404).send('Build not found');
      }
    });
  }

  app.listen(PORT, '0.0.0.0', () => {
    console.log(`WhatsApp + server listening on http://0.0.0.0:${PORT}`);
  });
}

void startServer();
