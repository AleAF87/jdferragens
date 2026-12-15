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
    if(cpf.length!==11 || !password) return respond({error:"CPF ou senha inválidos."},400);
    const {data,error}=await admin.from("access_requests").select("email,status").eq("cpf",cpf).maybeSingle();
    if(error || !data || data.status!=="aprovada") return respond({error:"CPF ou senha inválidos, ou acesso ainda não aprovado."},401);
    const {data:session,error:loginError}=await actionClient.auth.signInWithPassword({email:data.email,password});
    if(loginError || !session.session) return respond({error:"CPF ou senha inválidos, ou acesso ainda não aprovado."},401);
    return respond({session:session.session});
  }

  return respond({error:"Ação inválida."},400);
});
