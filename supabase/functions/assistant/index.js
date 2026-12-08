import {createHandler} from './core.js';
import {providerService} from './provider.js';
Deno.serve(createHandler({provider:()=>providerService(n=>Deno.env.get(n))}));
