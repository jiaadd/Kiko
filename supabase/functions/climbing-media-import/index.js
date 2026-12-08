// The exact-file tutorial import is complete and closed.
Deno.serve(() => Response.json({code:'closed'}, {status:410,headers:{'cache-control':'no-store'}}));
