import {createClient} from 'https://esm.sh/@supabase/supabase-js@2';

const cors={'Access-Control-Allow-Origin':Deno.env.get('ALLOWED_ORIGIN')??'*','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'};
const response=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json'}});
const sha1=async(value:string)=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-1',new TextEncoder().encode(value)))).map(x=>x.toString(16).padStart(2,'0')).join('');

Deno.serve(async req=>{
  if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
  if(req.method!=='POST')return response({error:'Método inválido.'},405);
  const url=Deno.env.get('SUPABASE_URL')!,anon=Deno.env.get('SUPABASE_ANON_KEY')!,service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const token=req.headers.get('Authorization')?.replace(/^Bearer\s+/i,'');
  if(!token)return response({error:'Autenticação necessária.'},401);
  const client=createClient(url,anon,{auth:{persistSession:false}}),admin=createClient(url,service,{auth:{persistSession:false}});
  const {data:user,error:userError}=await client.auth.getUser(token);
  if(userError||!user.user)return response({error:'Sessão inválida ou expirada.'},401);
  const {data:profile,error:profileError}=await admin.from('profiles').select('active,access_level').eq('id',user.user.id).maybeSingle();
  if(profileError)return response({error:'Não foi possível verificar as permissões.'},500);
  if(!profile||profile.active!==true||profile.access_level===null||!Number.isInteger(profile.access_level)||profile.access_level>10)return response({error:'Acesso restrito a administradores.'},403);
  let file:File|null=null,sourceId:string,mode:string,imageAction:string,data:Record<string,unknown>;
  try{const form=await req.formData();const input=form.get('photo');file=input instanceof File&&input.size?input:null;sourceId=String(form.get('product_id')??'');mode=String(form.get('mode')??'');imageAction=String(form.get('image_action')??'keep');data=JSON.parse(String(form.get('data')??'{}'));if(!['create','edit','duplicate'].includes(mode)||!['keep','remove','replace'].includes(imageAction)||(mode!=='create'&&!/^[0-9a-f-]{36}$/i.test(sourceId))||!data||Array.isArray(data)||typeof data!=='object'||(imageAction==='replace')!==!!file)throw Error('Dados inv\u00e1lidos.');if(file){if(file.size>10*1024*1024)throw Error('Selecione uma imagem de at\u00e9 10 MB.');const bytes=new Uint8Array(await file.slice(0,12).arrayBuffer());const valid=(bytes[0]===0xff&&bytes[1]===0xd8&&bytes[2]===0xff)||(bytes[0]===0x89&&bytes[1]===0x50&&bytes[2]===0x4e&&bytes[3]===0x47)||(bytes[0]===0x52&&bytes[1]===0x49&&bytes[2]===0x46&&bytes[3]===0x46&&bytes[8]===0x57&&bytes[9]===0x45&&bytes[10]===0x42&&bytes[11]===0x50);if(!valid)throw Error('Use uma imagem JPEG, PNG ou WebP.')}}catch(error){return response({error:error instanceof Error?error.message:'Arquivo inv\u00e1lido.'},400)}
  const cloud=Deno.env.get('CLOUDINARY_CLOUD_NAME'),key=Deno.env.get('CLOUDINARY_API_KEY'),secret=Deno.env.get('CLOUDINARY_API_SECRET');
  let imageUrl='',publicId='';
  if(file){if(!cloud||!key||!secret)return response({error:'O envio de fotos ainda n\u00e3o foi configurado.'},503);const timestamp=Math.floor(Date.now()/1000).toString();publicId=`jd-ferragens/produtos/${crypto.randomUUID()}`;const signature=await sha1(`asset_folder=jd-ferragens/produtos&public_id=${publicId}&timestamp=${timestamp}${secret}`);const upload=new FormData();upload.set('file',file);upload.set('api_key',key);upload.set('timestamp',timestamp);upload.set('public_id',publicId);upload.set('asset_folder','jd-ferragens/produtos');upload.set('signature',signature);try{const result=await fetch(`https://api.cloudinary.com/v1_1/${encodeURIComponent(cloud)}/image/upload`,{method:'POST',body:upload});const json=await result.json();if(!result.ok||json.public_id!==publicId||typeof json.secure_url!=='string')throw Error('Cloudinary n\u00e3o confirmou o envio.');imageUrl=json.secure_url}catch(error){console.error('Falha no envio da foto:',error);return response({error:'N\u00e3o foi poss\u00edvel enviar a foto. Tente novamente.'},502)}}
  const {data:created,error:createError}=await admin.rpc('save_jd_product_from_server',{p_mode:mode,p_id:sourceId||null,p_data:data,p_image_action:imageAction,p_image_url:imageUrl||null,p_image_public_id:publicId||null});
  if(createError){
    console.error('Falha ao criar produto com foto:',createError);
    // Em falhas de rede ou servidor o resultado pode ser desconhecido: não
    // remover a imagem, pois o produto pode ter sido gravado com essa URL.
    if(!createError.code || createError.code==='PGRST000' || createError.code==='PGRST001' || createError.code==='PGRST002' || String(createError.code).startsWith('5')){
      console.error('Resultado de cadastro incerto; imagem mantida para conferência:',publicId);
      return response({error:'Não foi possível confirmar o cadastro. Confira a lista de produtos antes de tentar novamente.'},502);
    }
    if(file && cloud && key && secret) try{const time=Math.floor(Date.now()/1000).toString(),sig=await sha1(`public_id=${publicId}&timestamp=${time}${secret}`),body=new FormData();body.set('public_id',publicId);body.set('timestamp',time);body.set('api_key',key);body.set('signature',sig);const deleted=await fetch(`https://api.cloudinary.com/v1_1/${encodeURIComponent(cloud)}/image/destroy`,{method:'POST',body});if(!deleted.ok)console.error('Falha na limpeza de imagem:',publicId)}catch(err){console.error('Falha na limpeza de imagem:',publicId,err)}
    return response({error:createError.code==='23505'?'Já existe um produto com esse SKU.':createError.message||'Não foi possível cadastrar o produto.'},400);
  }
  return response({product:created?.[0]});
});
