import { createHandler } from './core.js';
import { appleService } from './apple.js';
Deno.serve(createHandler({apple:()=>appleService(name=>Deno.env.get(name))}));
