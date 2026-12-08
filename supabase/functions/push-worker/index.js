import {createWorker} from '../push/worker.js';
Deno.serve(createWorker());
