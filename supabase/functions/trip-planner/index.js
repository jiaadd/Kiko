import {createHandler} from './core.js';
import {tripProvider} from './provider.js';
Deno.serve(createHandler({provider:()=>tripProvider(n=>Deno.env.get(n))}));
