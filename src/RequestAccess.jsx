import React, {useEffect, useRef, useState} from 'react';
import {Link} from 'react-router-dom';
import {Eye, EyeOff} from 'lucide-react';
import './request-access.css';
import {supabase,supabaseReady} from './supabase';

const digits = value => value.replace(/\D/g, '');
const formatPhone = value => {
  const d=digits(value).slice(0,11);
  if(d.length<=2)return d;
  const ddd=d.slice(0,2), subscriber=d.slice(2);
  return `(${ddd}) ${subscriber.length>8?subscriber.slice(0,5)+'-'+subscriber.slice(5):subscriber.length>4?subscriber.slice(0,4)+'-'+subscriber.slice(4):subscriber}`;
};
function Address({title, value, onChange, setLoading}) {
  const number = useRef(null);
  const [states, setStates] = useState([]);
  const [cities, setCities] = useState([]);
  const [message, setMessage] = useState('');
  const change = (key, val) => onChange({...value, [key]: val});
  useEffect(() => { fetch('https://servicodados.ibge.gov.br/api/v1/localidades/estados?orderBy=nome').then(r=>r.json()).then(setStates).catch(()=>setMessage('Não foi possível carregar os estados.')); }, []);
  useEffect(() => { if (!value.uf) { setCities([]); return; } fetch('https://servicodados.ibge.gov.br/api/v1/localidades/estados/'+value.uf+'/municipios?orderBy=nome').then(r=>r.json()).then(setCities).catch(()=>setMessage('Não foi possível carregar as cidades.')); }, [value.uf]);
  const lookup = async () => {
    const cep = digits(value.cep || '');
    if (cep.length !== 8) { setMessage('Informe um CEP com 8 números.'); return; }
    setLoading(true); setMessage('');
    try {
      const response = await fetch('https://viacep.com.br/ws/'+cep+'/json/');
      if (!response.ok) throw Error();
      const result = await response.json();
      if (result.erro) { setMessage('CEP não encontrado. Preencha o endereço manualmente.'); return; }
      onChange({...value, cep, logradouro:result.logradouro || '', bairro:result.bairro || '', uf:result.uf || '', cidade:result.localidade || ''});
      setTimeout(()=>number.current?.focus(), 0);
    } catch { setMessage('Não foi possível buscar o CEP. Preencha o endereço manualmente.'); }
    finally { setLoading(false); }
  };
  return <fieldset><legend>{title}</legend><div className="access-grid">
    <label>CEP <input required inputMode="numeric" maxLength={8} value={value.cep || ''} onChange={e=>change('cep',digits(e.target.value).slice(0,8))} onBlur={lookup}/></label>
    <label>Logradouro <input required value={value.logradouro || ''} onChange={e=>change('logradouro',e.target.value)}/></label>
    <label>Número <input ref={number} required={!value.semNumero} disabled={!!value.semNumero} value={value.numero || ''} onChange={e=>change('numero',e.target.value)}/></label>
    <label className="access-check"><input type="checkbox" checked={!!value.semNumero} onChange={e=>onChange({...value,semNumero:e.target.checked,numero:e.target.checked?'':value.numero})}/> Sem número</label>
    <label>Bairro <input required value={value.bairro || ''} onChange={e=>change('bairro',e.target.value)}/></label>
    <label>Complemento <input value={value.complemento || ''} onChange={e=>change('complemento',e.target.value)}/></label>
    <label>Estado <select required value={value.uf || ''} onChange={e=>onChange({...value,uf:e.target.value,cidade:''})}><option value="">Selecione</option>{states.map(s=><option key={s.id} value={s.sigla}>{s.nome}</option>)}</select></label>
    <label>Cidade <select required value={value.cidade || ''} onChange={e=>change('cidade',e.target.value)}><option value="">Selecione</option>{value.cidade && !cities.some(c=>c.nome===value.cidade) && <option value={value.cidade}>{value.cidade}</option>}{cities.map(c=><option key={c.id} value={c.nome}>{c.nome}</option>)}</select></label>
  </div>{message && <p role="status">{message}</p>}</fieldset>;
}
export default function RequestAccess() {
  const [form,setForm]=useState({tipo:'cliente',empresa:false, pessoal:{}, enderecoEmpresa:{}});
  const [loading,setLoading]=useState(false), [cpfLoading,setCpfLoading]=useState(false), [message,setMessage]=useState('');
  const [cpfStatus,setCpfStatus]=useState('locked');
  const set=(key,val)=>setForm(f=>({...f,[key]:val}));
  const company=form.tipo==='revendedor' || (form.tipo==='cliente' && form.empresa);
  const checkCpf=async()=>{
    if(form.cpf?.length!==11)return;
    if(!supabaseReady||!supabase){console.error('Verificacao do CPF indisponivel: cliente Supabase nao configurado.');return;}
    const cpf=form.cpf;setCpfLoading(true);setCpfStatus('checking');setMessage('');
    try{
      const {data,error}=await supabase.functions.invoke('access-gateway',{body:{action:'check-cpf',cpf}});
      if(error)throw error;
      if(form.cpf!==cpf)return;
      if(typeof data?.available!=='boolean')throw new Error('Resposta inesperada na consulta do CPF.');
      setCpfStatus(data.available?'available':'registered');
    }catch(error){console.error('Falha ao verificar CPF:',error);setCpfStatus('locked');setMessage('');}
    finally{setCpfLoading(false);}
  };
  return <main className="access-page"><section className="access-card">
    <Link to="/login">← Voltar ao login</Link><h1>Solicitar acesso</h1><p>Sua solicitação será analisada antes da liberação do acesso.</p>
    <form onSubmit={async e=>{e.preventDefault();setMessage('');if(!supabaseReady||!supabase){setMessage('O serviço de acesso está indisponível. Tente novamente mais tarde.');return;}if(form.senha!==form.confirmacao){setMessage('As senhas não coincidem.');return;}try{const {data,error}=await supabase.functions.invoke('access-gateway',{body:{action:'submit',data:{...form,privacidadeAceita:true}}});if(error||data?.error){setMessage(data?.error||'Não foi possível enviar a solicitação. Tente novamente.');return;}setMessage(data.message||'Solicitação enviada.');}catch{setMessage('Não foi possível conectar ao serviço de acesso. Verifique a configuração do Supabase e tente novamente.');}}}>
      <fieldset><legend>Dados pessoais</legend><div className="access-grid">
        <label>CPF <input required inputMode="numeric" pattern="[0-9]{11}" maxLength={11} value={form.cpf||''} onChange={e=>{const cpf=digits(e.target.value).slice(0,11);setForm({tipo:'cliente',empresa:false,pessoal:{},enderecoEmpresa:{},cpf});setCpfStatus('locked');setMessage('');}} onBlur={checkCpf}/></label>
        {cpfStatus==='available' && <>
        <label>Nome completo <input required autoComplete="name" value={form.nome||''} onChange={e=>set('nome',e.target.value)}/></label>
        <label>Tipo de acesso <select value={form.tipo} onChange={e=>set('tipo',e.target.value)}><option value="cliente">Cliente</option><option value="revendedor">Revendedor</option><option value="administrativo">Equipe administrativa</option></select></label>
        <label>Data de nascimento <input required type="date" max={new Date().toLocaleDateString('en-CA')} value={form.nascimento||''} onChange={e=>set('nascimento',e.target.value)}/></label>
        <label>E-mail <input required type="email" autoComplete="email" value={form.email||''} onChange={e=>set('email',e.target.value)}/></label>
        <label>Celular / WhatsApp <input required type="tel" inputMode="numeric" autoComplete="tel" placeholder="(11) 99999-9999" pattern="\([0-9]{2}\) [0-9]{4,5}-[0-9]{4}" title="Digite um DDD com 2 dígitos e um número com 8 ou 9 dígitos." value={form.telefone||''} onChange={e=>set('telefone',formatPhone(e.target.value))}/></label>
        </>}
      </div></fieldset>
      {cpfStatus==='available' && <>
      <Address title="Endereço pessoal" value={form.pessoal} onChange={v=>set('pessoal',v)} setLoading={setLoading}/>
      {form.tipo==='cliente' && <label className="access-check"><input type="checkbox" checked={form.empresa} onChange={e=>set('empresa',e.target.checked)}/> Possuo empresa</label>}
      {company && <><fieldset><legend>Dados da empresa</legend><div className="access-grid">
        <label>CNPJ <input required inputMode="numeric" pattern="[0-9]{14}" maxLength={14} value={form.cnpj||''} onChange={e=>set('cnpj',digits(e.target.value).slice(0,14))}/></label>
        <label>Razão social <input required value={form.razao||''} onChange={e=>set('razao',e.target.value)}/></label>
        <label>Nome fantasia <input value={form.fantasia||''} onChange={e=>set('fantasia',e.target.value)}/></label>
      </div></fieldset><Address title="Endereço da empresa" value={form.enderecoEmpresa} onChange={v=>set('enderecoEmpresa',v)} setLoading={setLoading}/></>}
      <fieldset><legend>Senha de acesso</legend><div className="access-grid"><label>Senha <span className="password-field"><input type={form.showPassword?'text':'password'} required minLength={8} autoComplete="new-password" value={form.senha||''} onChange={e=>set('senha',e.target.value)}/><button type="button" className="password-toggle" aria-label={form.showPassword?'Ocultar senha':'Mostrar senha'} onClick={()=>set('showPassword',!form.showPassword)}>{form.showPassword?<EyeOff size={18}/>:<Eye size={18}/>}</button></span></label><label>Confirmar senha <span className="password-field"><input type={form.showConfirmPassword?'text':'password'} required minLength={8} autoComplete="new-password" value={form.confirmacao||''} onChange={e=>set('confirmacao',e.target.value)}/><button type="button" className="password-toggle" aria-label={form.showConfirmPassword?'Ocultar confirmação da senha':'Mostrar confirmação da senha'} onClick={()=>set('showConfirmPassword',!form.showConfirmPassword)}>{form.showConfirmPassword?<EyeOff size={18}/>:<Eye size={18}/>}</button></span></label></div></fieldset>
      <label className="access-check"><input type="checkbox" required/> Li e aceito a política de privacidade (versão v1).</label>
      <p>A política de privacidade será disponibilizada antes da abertura dos cadastros.</p>
      {message && <p role="alert">{message}</p>}<button className="primary">Solicitar acesso</button>
      </>}
      {cpfStatus==='registered' && <p role="status">CPF já cadastrado, contate o administrador.</p>}
    </form></section>{(loading||cpfLoading) && <div className="access-overlay" role="status" aria-live="polite"><div className="access-spinner"/><strong>{cpfLoading?'Buscando CPF...':'Buscando CEP...'}</strong></div>}</main>;
}
