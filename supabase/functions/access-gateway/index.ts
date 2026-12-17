import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-supabase-api-version, traceparent, tracestate, baggage",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Max-Age": "86400",
};
const respond = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, "Content-Type": "application/json" },
});
const digits = (v: unknown) => String(v ?? "").replace(/\D/g, "");
const validEmail = (v: unknown) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(String(v ?? ""));

Deno.serve(async req => {
  if (req.method === "OPTIONS") return new Response(null, {status:204,headers:cors});
  if (req.method !== "POST") return respond({error:"Método não permitido."},405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const adminKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const admin = createClient(url, adminKey, {auth:{persistSession:false}});
  const actionClient = createClient(url, anon, {auth:{persistSession:false}});
  let payload: any;
  try { payload = await req.json(); } catch { return respond({error:"Requisição inválida."},400); }

  const authorizeAdministrator = async () => {
    const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
    if (!token) return { response: respond({error:"Autenticação necessária."},401) };
    const {data:authData,error:authError}=await actionClient.auth.getUser(token);
    if(authError || !authData.user) return { response: respond({error:"Sessão inválida ou expirada."},401) };
    const {data:profile,error:profileError}=await admin.from("profiles")
      .select("id,full_name,role,access_level,active")
      .eq("id",authData.user.id).maybeSingle();
    if(profileError) return { response: respond({error:"Não foi possível validar as permissões."},500) };
    const level=Number(profile?.access_level);
    if(!profile || profile.active!==true || profile.access_level===null || !Number.isInteger(level) || level>10) {
      return { response: respond({error:"Acesso restrito a superuser e administrador."},403) };
    }
    return { user:authData.user, profile };
  };

  if (payload.action === "my-access") {
    const access=await authorizeAdministrator();
    if("response" in access) return access.response;
    return respond({access_level:access.profile.access_level,full_name:access.profile.full_name,role:access.profile.role});
  }

  if (payload.action === "list-users") {
    const access=await authorizeAdministrator();
    if("response" in access) return access.response;
    const page=Math.max(1,Math.min(1000,Number.parseInt(String(payload.page??"1"),10)||1));
    const perPage=50;
    const {data:authData,error:authError}=await admin.auth.admin.listUsers({page,perPage});
    if(authError) return respond({error:"Não foi possível consultar os usuários."},500);
    const authUsers=authData.users??[];
    const ids=authUsers.map(user=>user.id);
    const [profileResult,requestResult]=ids.length?await Promise.all([
      admin.from("profiles").select("id,full_name,role,access_level,active").in("id",ids),
      admin.from("access_requests").select("auth_user_id,full_name,requested_type,status,created_at").in("auth_user_id",ids),
    ]):[{data:[],error:null},{data:[],error:null}];
    if(profileResult.error || requestResult.error) return respond({error:"Não foi possível carregar os perfis dos usuários."},500);
    const profiles=new Map((profileResult.data??[]).map(row=>[row.id,row] as const));
    const requests=new Map((requestResult.data??[]).map(row=>[row.auth_user_id,row] as const));
    const users=authUsers.map(user=>{
      const profile=profiles.get(user.id),request=requests.get(user.id);
      return {
        id:user.id,email:user.email??null,email_confirmed_at:user.email_confirmed_at??null,
        created_at:user.created_at??null,full_name:profile?.full_name??request?.full_name??user.user_metadata?.full_name??null,
        role:profile?.role??null,access_level:profile?.access_level??null,active:profile?.active??null,
        requested_type:request?.requested_type??null,request_status:request?.status??null,
      };
    });
    return respond({users,page,has_more:authUsers.length===perPage});
  }

  if (payload.action === "resend-email-verification") {
    const access=await authorizeAdministrator();
    if("response" in access) return access.response;
    const userId=String(payload.user_id??"");
    if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
      return respond({error:"Usuário inválido."},400);
    }
    const {data:userData,error:userError}=await admin.auth.admin.getUserById(userId);
    const target=userData?.user;
    if(userError || !target?.email) return respond({error:"Não foi possível localizar o e-mail deste usuário."},404);
    if(target.email_confirmed_at) return respond({error:"Este e-mail já está verificado."},409);
    const {error:resendError}=await actionClient.auth.resend({type:"signup",email:target.email});
    if(resendError) return respond({error:"Não foi possível reenviar a confirmação. Verifique a configuração de e-mail do Supabase."},502);
    return respond({success:true});
  }

  if (payload.action === "check-cpf") {
    const cpf = digits(payload.cpf);
    if (cpf.length !== 11) return respond({available:false,message:"Digite os 11 números do CPF."},400);
    const {data,error}=await admin.from("access_requests").select("id,status").eq("cpf",cpf).maybeSingle();
    if(error) return respond({error:"Não foi possível verificar o CPF agora."},500);
    return respond(data
      ? {available:false,message:data.status==="pendente"?"Este CPF já possui uma solicitação pendente.":"Já existe uma solicitação de acesso para este CPF."}
      : {available:true});
  }

  if (payload.action === "submit") {
    const d=payload.data ?? {};
    const cpf=digits(d.cpf), phone=String(d.telefone??"").trim();
    const tipo=String(d.tipo??"");
    if(cpf.length!==11 || !String(d.nome??"").trim() || !validEmail(d.email) ||
       !/^\d{4}-\d{2}-\d{2}$/.test(String(d.nascimento??"")) ||
       String(d.senha??"").length<8 || d.senha!==d.confirmacao ||
       !["cliente","revendedor","administrativo"].includes(tipo) ||
       !d.privacidadeAceita || !d.pessoal?.cep || !d.pessoal?.logradouro ||
       !d.pessoal?.bairro || !d.pessoal?.uf || !d.pessoal?.cidade ||
       (!d.pessoal?.semNumero && !d.pessoal?.numero)) {
      return respond({error:"Confira os campos obrigatórios e a senha (mínimo de 8 caracteres)."},400);
    }
    const email=String(d.email).trim().toLowerCase();
    const {data:found}=await admin.from("access_requests").select("id").eq("cpf",cpf).maybeSingle();
    if(found) return respond({error:"Já existe uma solicitação para este CPF."},409);
    const {data:userData,error:userError}=await admin.auth.admin.createUser({
      email,password:d.senha,email_confirm:false,user_metadata:{full_name:String(d.nome).trim(),cpf}
    });
    if(userError || !userData.user) return respond({error:"Não foi possível iniciar o cadastro. Verifique se o e-mail já está em uso."},409);

    const address=(a:any)=>({
      cep:digits(a.cep),logradouro:String(a.logradouro??"").trim(),numero:String(a.numero??"").trim(),
      sem_numero:!!a.semNumero,bairro:String(a.bairro??"").trim(),complemento:String(a.complemento??"").trim(),
      uf:String(a.uf??"").trim(),cidade:String(a.cidade??"").trim()
    });
    const hasCompany=tipo==="revendedor" || (tipo==="cliente" && !!d.empresa);
    const companyCnpj=hasCompany?digits(d.cnpj):null;
    if(hasCompany && companyCnpj?.length!==14) {
      await admin.auth.admin.deleteUser(userData.user.id);
      return respond({error:"Informe um CNPJ válido com 14 números."},400);
    }
    const {error:insertError}=await admin.from("access_requests").insert({
      auth_user_id:userData.user.id,cpf,full_name:String(d.nome).trim(),birth_date:d.nascimento,email,phone,
      requested_type:tipo,personal_address:address(d.pessoal),company_cnpj:companyCnpj,
      company_name:hasCompany?String(d.razao??"").trim():null,
      company_trade_name:hasCompany?String(d.fantasia??"").trim():null,
      company_address:hasCompany?address(d.enderecoEmpresa):null,
      privacy_policy_version:"v1",status:"pendente"
    });
    if(insertError) {
      await admin.auth.admin.deleteUser(userData.user.id);
      if(insertError.code==="23505") return respond({error:"Já existe uma solicitação para este CPF."},409);
      return respond({error:"Falha ao gravar solicitação. Confira a migração aplicada no Supabase."},500);
    }
    return respond({success:true,message:"Solicitação enviada. Aguarde a análise da equipe."},201);
  }

  if (payload.action === "login") {
    const cpf=digits(payload.cpf), password=String(payload.password??"");
    if(cpf.length!==11 || !password) return respond({code:"INVALID_INPUT",error:"Informe o CPF completo e a senha."},400);
    const {data,error:requestError}=await admin.from("access_requests").select("email,status").eq("cpf",cpf).maybeSingle();
    if(requestError) return respond({code:"ACCESS_CHECK_FAILED",error:"N\u00e3o foi poss\u00edvel verificar a situa\u00e7\u00e3o do acesso. Tente novamente."},500);
    if(!data) return respond({code:"INVALID_CREDENTIALS",error:"CPF ou senha incorretos."},401);

    const {data:loginData,error:loginError}=await actionClient.auth.signInWithPassword({email:data.email,password});
    if(loginError) {
      const authCode=String((loginError as any).code??"").toLowerCase();
      const authMessage=String(loginError.message??"").toLowerCase();
      if(authCode==="email_not_confirmed" || authMessage.includes("email not confirmed")) {
        return respond({code:"EMAIL_NOT_CONFIRMED",error:"O e-mail ainda n\u00e3o foi confirmado. Pe\u00e7a ao administrador o reenvio do link e confirme o endere\u00e7o antes de entrar."},401);
      }
      if(Number((loginError as any).status)>=500) {
        return respond({code:"AUTH_UNAVAILABLE",error:"O servi\u00e7o de autentica\u00e7\u00e3o est\u00e1 temporariamente indispon\u00edvel. Tente novamente."},503);
      }
      return respond({code:"INVALID_CREDENTIALS",error:"CPF ou senha incorretos."},401);
    }
    if(!loginData.session) return respond({code:"INVALID_CREDENTIALS",error:"CPF ou senha incorretos."},401);
    if(data.status==="pendente") return respond({code:"ACCESS_PENDING",error:"A senha est\u00e1 correta, mas sua solicita\u00e7\u00e3o ainda aguarda aprova\u00e7\u00e3o do administrador."},403);
    if(data.status!=="aprovada") return respond({code:"ACCESS_NOT_APPROVED",error:"Sua solicita\u00e7\u00e3o n\u00e3o est\u00e1 aprovada. Fale com o administrador."},403);
    return respond({session:loginData.session});
  }

  return respond({error:"Ação inválida."},400);
});
