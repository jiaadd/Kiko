// The one-time, hash-pinned image import is closed. No administrative actions remain.
Deno.serve(() => new Response(JSON.stringify({code:'closed'}), {
  status:410,
  headers:{'content-type':'application/json','cache-control':'no-store'}
}));
