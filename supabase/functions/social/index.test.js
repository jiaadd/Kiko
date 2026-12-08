// Source only. Do not execute against production or during the no-run implementation phase.
import {validateBody,decodeJPEG,createHandler} from './index.js';
const id='10000000-0000-4000-8000-000000000001';
const assert=(condition,message)=>{if(!condition)throw new Error(message);};
function rejects(body){let caught=false;try{validateBody(body);}catch{caught=true;}assert(caught,'Expected request rejection');}
Deno.test('rejects membership, storage and attestation fields supplied by clients',()=>{
 for(const field of ['sender_id','user_id','image_path','_image_hash','_media_validated','_upload_path'])rejects({action:'send_message',id,conversation_id:id,body:'Hello',[field]:id});
 rejects({action:'messages',conversation_id:'another-user'});
});
Deno.test('enforces bounded cursors, required booleans, profile controls and text',()=>{
 rejects({action:'messages',conversation_id:id,limit:21});
 rejects({action:'messages',conversation_id:id,cursor:{timestamp:'tomorrow',id}});
 rejects({action:'block',author_id:id,value:'false'});
 rejects({action:'profile_update',display_name:'A\nB',bio:''});
 rejects({action:'send_message',id,conversation_id:id,body:'  '});
 rejects({action:'send_message',id,conversation_id:id,body:'x'.repeat(2001)});
 assert(validateBody({action:'send_message',id,conversation_id:id,body:'Hello'}).id===id,'Stable ID preserved');
});
Deno.test('rejects non-JPEG and oversized media before networking',()=>{
 for(const value of ['', 'AAAA','data:image/jpeg;base64,/9j/2Q==','A'.repeat(1398108)]){let rejected=false;try{decodeJPEG(value);}catch{rejected=true;}assert(rejected,'Invalid image accepted');}
});
Deno.test('invalid key and session disclose no upstream diagnostics or storage request',async()=>{
 const env=name=>({SUPABASE_URL:'https://example.supabase.co',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:'sb_publishable_test'}),SUPABASE_SECRET_KEYS:JSON.stringify({default:'sb_secret_test'})}[name]);
 const calls=[];const handler=createHandler({env,fetcher:async(url)=>{calls.push(String(url));return new Response(JSON.stringify({message:'secret diagnostics',email:'private@example.invalid'}),{status:401});}});
 const response=await handler(new Request('https://example.invalid',{method:'POST',headers:{apikey:'sb_publishable_test','content-type':'application/json',authorization:'Bearer e30.e30.abc'},body:JSON.stringify({action:'unread'})}));
 assert(response.status===401,'Unauthorized status');const data=await response.text();assert(!data.includes('secret')&&!data.includes('private@'),'Leaked diagnostics');assert(calls.length===1&&calls[0].endsWith('/auth/v1/user'),'Storage/RPC invoked before auth');
});
Deno.test('cover uses strict public fields, fixed cover path and private signing bucket',async()=>{
 const jpeg=btoa(String.fromCharCode(255,216,255,255,217));
 rejects({action:'cover_update',id});
 for(const field of ['cover_url','_profile_cover_path','_upload_path','_image_hash','_media_validated','conversation_id'])rejects({action:'cover_update',id,image_base64:jpeg,[field]:'forged'});
 rejects({action:'cover_prepare',id,image_base64:jpeg});
 rejects({action:'cover_update',id,image_base64:'A'.repeat(1398108)});
 const session='20000000-0000-4000-8000-000000000002';
 const token=`e30.${btoa(JSON.stringify({sub:id,session_id:session,exp:Date.now()/1000+600})).replaceAll('+','-').replaceAll('/','_').replaceAll('=','')}.abc`;
 const env=name=>({SUPABASE_URL:'https://example.supabase.co',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:'sb_publishable_test'}),SUPABASE_SECRET_KEYS:JSON.stringify({default:'sb_secret_test'})}[name]);
 const actions=[],paths=[];
 const handler=createHandler({env,fetcher:async(url,options)=>{
 const path=new URL(url).pathname;paths.push(path);
 if(path==='/auth/v1/user')return Response.json({id});
 if(path==='/rest/v1/rpc/social_action'){
 const request=JSON.parse(options.body);actions.push(request.p_action);
 assert(request.p_user_id===id&&request.p_session_id===session,'Identity not server derived');
 assert(/^[a-f0-9]{64}$/.test(request.p_payload._image_hash),'Image hash missing');
 if(request.p_action==='cover_prepare')return Response.json({_upload_path:`${id}/cover/${id}.jpg`});
 assert(request.p_action==='cover_commit'&&request.p_payload._media_validated===true,'Commit not attested');
 return Response.json({profile:{id,cover_url:null,_profile_cover_path:`${id}/cover/${id}.jpg`,friend_count:2}});
 }
 if(path===`/storage/v1/object/kiko-social/${id}/cover/${id}.jpg`){assert(options.headers['x-upsert']==='false','Cover upsert allowed');assert(options.body instanceof Uint8Array,'Image not uploaded as bytes');return new Response(null,{status:200});}
 if(path===`/storage/v1/object/sign/kiko-social/${id}/cover/${id}.jpg`){assert(JSON.parse(options.body).expiresIn===60,'Cover TTL changed');return Response.json({signedURL:`/object/sign/kiko-social/${id}/cover/${id}.jpg?token=test`});}
 throw new Error(`Unexpected route ${path}`);
 }});
 const response=await handler(new Request('https://example.invalid',{method:'POST',headers:{apikey:'sb_publishable_test','content-type':'application/json',authorization:`Bearer ${token}`},body:JSON.stringify({action:'cover_update',id,image_base64:jpeg})}));
 assert(response.status===200,'Cover update failed');const data=await response.json();
 assert(actions.join(',')==='cover_prepare,cover_commit','Cover authorization sequence changed');
 assert(data.profile.cover_url.startsWith('https://example.supabase.co/storage/v1/object/sign/kiko-social/'),'Wrong signing bucket');
 assert(!('_profile_cover_path' in data.profile)&&data.profile.friend_count===2,'Private path leaked or count changed');
 assert(!paths.some(p=>p.includes('/kiko-videos/')),'Profile cover used video bucket');
});
