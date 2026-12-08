import {validateBody,createHandler} from './index.js';
const id='10000000-0000-4000-8000-000000000001';
const peer='10000000-0000-4000-8000-000000000002';
const session='20000000-0000-4000-8000-000000000001';
const assert=(value,message)=>{if(!value)throw new Error(message);};
function rejects(body){let rejected=false;try{validateBody(body);}catch{rejected=true;}assert(rejected,'Expected input rejection');}
Deno.test('accepts own friends paging and bounded private remarks including clear',()=>{
 assert(validateBody({action:'friends',limit:1,cursor:null}).limit===1,'Friends paging rejected');
 for(const remark of ['Travel buddy','', '🙂'.repeat(40)])assert(validateBody({action:'friend_remark_update',author_id:peer,remark}).remark===remark,'Remark not preserved');
 for(const remark of [null,3,'x'.repeat(41),'A\nB','A\u0085B'])rejects({action:'friend_remark_update',author_id:peer,remark});
 for(const field of ['user_id','owner_id','display_name','_remark'])rejects({action:'friend_remark_update',author_id:peer,remark:'Private',[field]:id});
 rejects({action:'friend_remark_update',author_id:peer});
 rejects({action:'friends',author_id:peer});
});
function fixture(result){
 const calls=[];
 const env=name=>({SUPABASE_URL:'https://example.supabase.co',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:'sb_publishable_test'}),SUPABASE_SECRET_KEYS:JSON.stringify({default:'sb_secret_test'})}[name]);
 const token=`e30.${btoa(JSON.stringify({sub:id,session_id:session,exp:Date.now()/1000+600})).replaceAll('+','-').replaceAll('/','_').replaceAll('=','')}.abc`;
 const handler=createHandler({env,fetcher:async(url,options)=>{
  const path=new URL(url).pathname;calls.push({path,payload:options.body&&typeof options.body==='string'?JSON.parse(options.body):null});
  if(path==='/auth/v1/user')return Response.json({id});
  if(path==='/rest/v1/rpc/social_action')return Response.json(result);
  if(path.startsWith('/storage/v1/object/sign/kiko-videos/'))return Response.json({signedURL:path.replace('/storage/v1','')+'?token=test'});
  throw new Error('Unexpected upstream route');
 }});
 return {calls,send:body=>handler(new Request('https://example.invalid',{method:'POST',headers:{apikey:'sb_publishable_test','content-type':'application/json',authorization:`Bearer ${token}`},body:JSON.stringify(body)}))};
}
Deno.test('remark RPC identity is verified and peer name stays a separate field',async()=>{
 const f=fixture({profile:{id:peer,display_name:'Public Name',remark:'Private buddy',is_friend:true}});
 const response=await f.send({action:'friend_remark_update',author_id:peer,remark:'Private buddy'});
 assert(response.status===200,'Remark action unavailable');
 const data=await response.json();assert(data.profile.display_name==='Public Name'&&data.profile.remark==='Private buddy','Public name/remark boundary lost');
 const rpc=f.calls.find(c=>c.path==='/rest/v1/rpc/social_action').payload;
 assert(rpc.p_user_id===id&&rpc.p_session_id===session&&rpc.p_payload.author_id===peer,'Identity not derived from verified session');
});
Deno.test('profile photo galleries sign each ordered image without disclosing private paths',async()=>{
 const path1=`${peer}/images/a.jpg`,path2=`${peer}/images/b.jpg`;
 const f=fixture({items:[{id:peer,media_type:'image',image_urls:[],_image_paths:[path1,path2],_video_path:null,video_url:null}],next_cursor:null});
 const response=await f.send({action:'profile_videos',author_id:peer});const data=await response.json();
 assert(response.status===200,'Profile unavailable');const item=data.items[0];
 assert(item.image_urls.length===2&&item.image_urls[0].includes('/a.jpg?')&&item.image_urls[1].includes('/b.jpg?'),'Gallery URLs lost or reordered');
 assert(!JSON.stringify(data).includes('_image_paths')&&item.video_url===null,'Private path leaked or fake video assigned');
 assert(f.calls.filter(c=>c.path.includes('/object/sign/')).every(c=>c.payload.expiresIn===60),'Gallery expiry changed');
});
Deno.test('unavailable profile photo tombstones sign no media',async()=>{
 const f=fixture({items:[{id:peer,available:false}],next_cursor:null});
 const response=await f.send({action:'profile_videos',author_id:peer});assert(response.status===200,'Tombstone unavailable');
 assert(f.calls.every(c=>!c.path.includes('/object/sign/')),'Tombstone signed hidden media');
});
