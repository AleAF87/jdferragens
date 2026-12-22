import {createClient} from 'https://esm.sh/@supabase/supabase-js@2';
const cors={'Access-Control-Allow-Origin':Deno.env.get('ALLOWED_ORIGIN')??'*','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'};
const response=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json'}});
const sha1=async(value:string)=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-1',new TextEncoder().encode(value)))).map(x=>x.toString(16).padStart(2,'0')).join('');
Deno.serve(async req=>{
  if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
  if(req.method!=='POST')return response({error:'Método inválido.'},405);
  const url=Deno.env.get('SUPABASE_URL')!,anon=Deno.env.get('SUPABASE_ANON_KEY')!,service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const token=req.headers.get('Authorization')?.replace(/^Bearer\s+/i,'');if(!token)return response({error:'Autenticação necessária.'},401);
  const client=createClient(url,anon,{auth:{persistSession:false}}),admin=createClient(url,service,{auth:{persistSession:false}});
  const {data:user,error:userError}=await client.auth.getUser(token);if(userError||!user.user)return response({error:'Sessão inválida ou expirada.'},401);
  const {data:profile,error:profileError}=await admin.from('profiles').select('active,access_level').eq('id',user.user.id).maybeSingle();
  if(profileError)return response({error:'Não foi possível verificar as permissões.'},500);
  if(!profile||profile.active!==true||profile.access_level===null||!Number.isInteger(profile.access_level)||profile.access_level>10)return response({error:'Acesso restrito a administradores.'},403);
  let sourceId:string,mode:string,data:Record<string,unknown>,images:Array<{source_id?:string,file_key?:string,is_primary:boolean}>,form:FormData;
  try{
    form=await req.formData();sourceId=String(form.get('product_id')??'');mode=String(form.get('mode')??'');data=JSON.parse(String(form.get('data')??'{}'));images=JSON.parse(String(form.get('images')??'[]'));
    if(!['create','edit','duplicate'].includes(mode)||(mode!=='create'&&!/^[0-9a-f-]{36}$/i.test(sourceId))||!data||Array.isArray(data)||typeof data!=='object'||!Array.isArray(images)||images.length>20)throw Error('Dados inválidos.');
    if(images.length&&images.filter(x=>x.is_primary===true).length!==1)throw Error('Selecione uma foto principal.');
    const keys=new Set<string>();let bytesTotal=0;
    for(const image of images){if(!image||typeof image.is_primary!=='boolean'||Boolean(image.source_id)===Boolean(image.file_key))throw Error('Foto inválida.');const identifier=image.source_id||image.file_key!;if(keys.has(identifier))throw Error('Foto repetida.');keys.add(identifier);
      if(image.source_id){if(mode==='create'||!/^[0-9a-f-]{36}$/i.test(image.source_id))throw Error('Foto de origem inválida.');continue}
      const file=form.get(image.file_key!);if(!(file instanceof File)||!file.size||file.size>10*1024*1024)throw Error('Cada imagem deve ter até 10 MB.');bytesTotal+=file.size;if(bytesTotal>40*1024*1024)throw Error('O total das imagens deve ser de até 40 MB.');
      const b=new Uint8Array(await file.slice(0,12).arrayBuffer());const valid=(b[0]===0xff&&b[1]===0xd8&&b[2]===0xff)||(b[0]===0x89&&b[1]===0x50&&b[2]===0x4e&&b[3]===0x47)||(b[0]===0x52&&b[1]===0x49&&b[2]===0x46&&b[3]===0x46&&b[8]===0x57&&b[9]===0x45&&b[10]===0x42&&b[11]===0x50);if(!valid)throw Error('Use imagens JPEG, PNG ou WebP.');
    }
  }catch(err){return response({error:err instanceof Error?err.message:'Dados inválidos.'},400)}
  const cloud=Deno.env.get('CLOUDINARY_CLOUD_NAME'),key=Deno.env.get('CLOUDINARY_API_KEY'),secret=Deno.env.get('CLOUDINARY_API_SECRET');
  if(images.some(x=>x.file_key)&&(!cloud||!key||!secret))return response({error:'O envio de fotos ainda não foi configurado.'},503);
  const uploaded:string[]=[],gallery:Array<Record<string,unknown>>=[];
  const cleanup=async()=>{if(!cloud||!key||!secret)return;for(const publicId of uploaded)try{const time=Math.floor(Date.now()/1000).toString(),sig=await sha1(`public_id=${publicId}&timestamp=${time}${secret}`),body=new FormData();body.set('public_id',publicId);body.set('timestamp',time);body.set('api_key',key);body.set('signature',sig);const result=await fetch(`https://api.cloudinary.com/v1_1/${encodeURIComponent(cloud)}/image/destroy`,{method:'POST',body});if(!result.ok)console.error('Falha na limpeza de imagem:',publicId)}catch(err){console.error('Falha na limpeza de imagem:',publicId,err)}};
  try{for(const image of images){if(image.source_id){gallery.push({source_id:image.source_id,is_primary:image.is_primary});continue}const file=form.get(image.file_key!) as File,timestamp=Math.floor(Date.now()/1000).toString(),publicId=`jd-ferragens/produtos/${crypto.randomUUID()}`;uploaded.push(publicId);const signature=await sha1(`asset_folder=jd-ferragens/produtos&public_id=${publicId}&timestamp=${timestamp}${secret}`),body=new FormData();body.set('file',file);body.set('api_key',key!);body.set('timestamp',timestamp);body.set('public_id',publicId);body.set('asset_folder','jd-ferragens/produtos');body.set('signature',signature);const result=await fetch(`https://api.cloudinary.com/v1_1/${encodeURIComponent(cloud!)}/image/upload`,{method:'POST',body});const json=await result.json();if(!result.ok||json.public_id!==publicId||typeof json.secure_url!=='string')throw Error('Falha ao enviar uma imagem.');gallery.push({image_url:json.secure_url,image_public_id:publicId,is_primary:image.is_primary})}}catch(err){console.error('Falha no envio das fotos:',err);await cleanup();return response({error:'Não foi possível enviar as fotos. Confira sua conexão.'},502)}
  const {data:created,error}=await admin.rpc('save_product_gallery_from_server',{p_mode:mode,p_id:sourceId||null,p_data:data,p_images:gallery},{headers:{Authorization:"Bearer "+token}});
  if(error){console.error('Falha ao salvar produto:',error);if(!error.code||error.code.startsWith('PGRST')||String(error.code).startsWith('5'))return response({error:'Não foi possível confirmar a gravação. Confira a lista antes de tentar novamente.'},502);await cleanup();return response({error:error.code==='23505'?'Já existe um produto com esse SKU.':error.message||'Não foi possível salvar o produto.'},400)}
  // O produto já foi salvo; falhas de limpeza permanecem na fila.
  let cleanupWarning='';
  for(let index=0;index<20;index++){
    const {data:publicId,error:claimError}=await admin.rpc('claim_cloudinary_deletion');
    if(claimError){console.error('Falha ao consultar fila de imagens:',claimError);cleanupWarning='Produto salvo, mas não foi possível verificar a exclusão de fotos no Cloudinary.';break}
    if(!publicId)break;
    let success=false,reason='Cloudinary não configurado.';
    if(cloud&&key&&secret)try{
      const time=Math.floor(Date.now()/1000).toString(),body=new FormData();
      body.set('public_id',publicId);body.set('timestamp',time);body.set('api_key',key);body.set('invalidate','true');
      body.set('signature',await sha1(`invalidate=true&public_id=${publicId}&timestamp=${time}${secret}`));
      const result=await fetch(`https://api.cloudinary.com/v1_1/${encodeURIComponent(cloud)}/image/destroy`,{method:'POST',body,signal:AbortSignal.timeout(15000)});
      const json=await result.json();success=result.ok&&['ok','not found'].includes(json.result);reason=success?'':`Cloudinary: ${json.error?.message||json.result||result.status}`;
    }catch(err){reason=err instanceof Error?err.message:'Falha de conexão.'}
    const {error:finishError}=await admin.rpc('finish_cloudinary_deletion',{p_public_id:publicId,p_success:success,p_error:reason||null});
    if(finishError){console.error('Falha ao atualizar fila de imagens:',finishError);cleanupWarning='Produto salvo, mas a confirmação da exclusão da foto ficou pendente.';break}
    if(!success){console.error('Exclusão de foto pendente:',publicId,reason);cleanupWarning='Produto salvo. A exclusão da foto no Cloudinary ficou pendente e será tentada novamente.';break}
  }
  return response({product:created?.[0],warning:cleanupWarning||undefined});
});
