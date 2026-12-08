import test from 'node:test';
import assert from 'node:assert/strict';
import {validateBody} from '../functions/community/index.js';
const id='a1111111-1111-4111-8111-111111111111';
for(const body of [
 {action:'climb_catalog'},
 {action:'climb_feed',source:'feed',following:false,limit:20},
 {action:'climb_feed',source:'feed',topic_id:'outdoor',author_id:id},
 {action:'climb_summary'},
 {action:'climb_summary',author_id:id},
 {action:'climb_profile',age:27},
 {action:'climb_profile',age:null},
 {action:'climb_progress_start',lesson_id:'footwork',session_id:id},
 {action:'climb_progress',lesson_id:'footwork',session_id:id,position:8},
]) test(`accept ${JSON.stringify(body)}`,()=>assert.doesNotThrow(()=>validateBody(body)));
for(const body of [
 {action:'climb_catalog',user_id:id},
 {action:'climb_feed',source:'all'},
 {action:'climb_feed',source:'feed',topic_id:'../secret'},
 {action:'climb_feed',source:'feed',author_id:'bad'},
 {action:'climb_feed',source:'feed',limit:100},
 {action:'climb_profile',age:12},
 {action:'climb_profile',age:121},
 {action:'climb_profile',age:'27'},
 {action:'climb_profile',age:20.5},
 {action:'climb_profile',age:27,user_id:id},
 {action:'climb_progress_start',lesson_id:'footwork',session_id:'bad'},
 {action:'climb_progress',lesson_id:'footwork',session_id:id,position:-1},
 {action:'climb_progress',lesson_id:'footwork',session_id:id,position:1.5},
 {action:'climb_progress',lesson_id:'footwork',session_id:id,position:90000},
 {action:'climb_progress',lesson_id:'footwork',session_id:id,position:3,completed:true},
]) test(`reject ${JSON.stringify(body)}`,()=>assert.throws(()=>validateBody(body)));
