import { createHandler } from '../commerce/core.js';
import { appleService } from '../commerce/apple.js';
Deno.serve(createHandler({notifications:true,apple:()=>appleService(name=>Deno.env.get(name))}));
