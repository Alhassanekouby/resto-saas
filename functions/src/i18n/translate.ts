/**
 * Messages du serveur dans la langue de l'utilisateur.
 * Les applications envoient `lang` (fr, en, es, pt) avec chaque appel ;
 * le code écrit ses messages en français et `localized` les traduit au
 * moment de les renvoyer. Sans traduction connue, le français est gardé.
 */
import { CallableRequest, HttpsError } from 'firebase-functions/v2/https';
import { MESSAGES } from './messages';

export const LANGUAGES = ['fr', 'en', 'es', 'pt'] as const;
export type Language = (typeof LANGUAGES)[number];

export function languageOf(data: unknown): Language {
  const lang = (data as { lang?: unknown } | null)?.lang;
  return LANGUAGES.includes(lang as Language) ? (lang as Language) : 'fr';
}

interface Template {
  regex: RegExp;
  order: number[];
  key: string;
}

function escapeRegex(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

// Messages avec valeurs variables : « Remboursement maximum : {0}. » devient
// une expression qui reconnaît « Remboursement maximum : 30000. ».
const TEMPLATES: Template[] = Object.keys(MESSAGES)
  .filter((k) => /\{\d\}/.test(k))
  .map((key) => {
    const order: number[] = [];
    const pattern = key
      .split(/(\{\d\})/)
      .map((part) => {
        const m = /^\{(\d)\}$/.exec(part);
        if (m) {
          order.push(Number(m[1]));
          return '(.+?)';
        }
        return escapeRegex(part);
      })
      .join('');
    return { regex: new RegExp(`^${pattern}$`, 's'), order, key };
  })
  // Les modèles les plus précis (plus de texte fixe) sont essayés d'abord.
  .sort((a, b) => b.key.replace(/\{\d\}/g, '').length - a.key.replace(/\{\d\}/g, '').length);

export function translateMessage(lang: Language, message: string): string {
  if (lang === 'fr') return message;
  const exact = MESSAGES[message];
  if (exact) return exact[lang];
  for (const t of TEMPLATES) {
    const m = t.regex.exec(message);
    if (!m) continue;
    const values: string[] = [];
    t.order.forEach((index, i) => { values[index] = m[i + 1]; });
    return MESSAGES[t.key][lang].replace(/\{(\d)\}/g, (_, d: string) => values[Number(d)] ?? '');
  }
  return message;
}

/** Traduit aussi le détail des erreurs de validation (« champ : message »). */
function translateDetails(lang: Language, details: unknown): unknown {
  if (!details || typeof details !== 'object' || !Array.isArray((details as { details?: unknown }).details)) {
    return details;
  }
  const list = (details as { details: unknown[] }).details.map((d) => {
    if (typeof d !== 'string') return d;
    const i = d.lastIndexOf(' : ');
    return i < 0 ? translateMessage(lang, d) : `${d.slice(0, i)} : ${translateMessage(lang, d.slice(i + 3))}`;
  });
  return { ...(details as object), details: list };
}

/** Enveloppe une Cloud Function : ses erreurs repartent dans la langue de l'appelant. */
export function localized<T>(handler: (request: CallableRequest) => Promise<T>) {
  return async (request: CallableRequest): Promise<T> => {
    try {
      return await handler(request);
    } catch (err) {
      const lang = languageOf(request.data);
      if (err instanceof HttpsError && lang !== 'fr') {
        throw new HttpsError(err.code, translateMessage(lang, err.message), translateDetails(lang, err.details));
      }
      throw err;
    }
  };
}
