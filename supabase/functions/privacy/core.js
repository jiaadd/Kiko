import {documents} from './documents.js';
import {supportText} from './support.js';
import {mediaCreditsText} from './media-credits.js';

// Intentionally public legal and support text only. No credentials, database, or user data.
export function handlePrivacy(request) {
  const headers = {
    'Content-Type': 'text/plain; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'Content-Security-Policy': "default-src 'none'; frame-ancestors 'none'",
    'Referrer-Policy': 'no-referrer',
  };
  if (!['GET', 'HEAD'].includes(request.method)) {
    return new Response('Method not allowed.\n', {status: 405, headers: {...headers, Allow: 'GET, HEAD'}});
  }
  const path = new URL(request.url).pathname;
  const match = /^\/(?:functions\/v1\/)?privacy(?:\/(terms|support|media-credits))?\/?$/.exec(path);
  if (!match) return new Response(request.method === 'HEAD' ? null : 'Document not found.\n', {status: 404, headers});
  const text = match[1] === 'media-credits' ? mediaCreditsText : match[1] === 'support' ? supportText : documents[match[1] === 'terms' ? 'terms' : 'privacy'];
  return new Response(request.method === 'HEAD' ? null : text, {status: 200, headers});
}
