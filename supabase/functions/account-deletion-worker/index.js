import {createWorkerHandler} from '../account-deletion/worker.js';
Deno.serve(createWorkerHandler());
