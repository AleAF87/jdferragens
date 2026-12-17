import React, {useCallback, useEffect, useState} from 'react';
import {CheckCircle2, Mail, RefreshCw, Search, ShieldCheck, Users as UsersIcon} from 'lucide-react';
import {supabase} from './supabase';
import './users.css';

const PAGE_SIZE = 50;

export default function UsersPage(){
  const [users,setUsers]=useState([]),[page,setPage]=useState(1),[query,setQuery]=useState('');
  const [loading,setLoading]=useState(true),[sending,setSending]=useState(''),[message,setMessage]=useState(null),[hasMore,setHasMore]=useState(false);

  const loadUsers=useCallback(async(currentPage=page)=>{
    setLoading(true);setMessage(null);
    try{
      const {data,error}=await supabase.functions.invoke('access-gateway',{body:{action:'list-users',page:currentPage}});
      if(data?.error)throw new Error(data.error);
      if(error)throw new Error(error.message||'Falha ao consultar usuários.');
      setUsers(data.users||[]);setHasMore(Boolean(data.has_more));
    }catch(error){console.error('Falha ao carregar usuários:',error);setMessage({type:'error',text:error.message||'Não foi possível carregar os usuários.'});setUsers([])}
    finally{setLoading(false)}
  },[page]);

  useEffect(()=>{loadUsers(page)},[page,loadUsers]);

  const resend=async(user)=>{
    setSending(user.id);setMessage(null);
    try{
      const {data,error}=await supabase.functions.invoke('access-gateway',{body:{action:'resend-email-verification',user_id:user.id}});
      if(data?.error)throw new Error(data.error);
      if(error)throw new Error(error.message||'Não foi possível reenviar a confirmação.');
      await loadUsers(page);
      setMessage({type:'success',text:`E-mail de verificação reenviado para ${user.email}.`});
    }catch(error){console.error('Falha ao reenviar verificação de e-mail:',error);setMessage({type:'error',text:error.message||'Não foi possível reenviar a confirmação.'})}
    finally{setSending('')}
  };

  const visible=users.filter(user=>`${user.full_name||''} ${user.email||''} ${user.role||''}`.toLocaleLowerCase('pt-BR').includes(query.toLocaleLowerCase('pt-BR')));
  return <main className="page users-page">
    <div className="page-title"><div><p className="eyebrow blue">ADMINISTRAÇÃO</p><h1>Usuários</h1><p>Consulte os acessos e reenvie a confirmação de e-mail quando necessário.</p></div><button className="secondary" onClick={()=>loadUsers(page)} disabled={loading}><RefreshCw size={17}/> Atualizar</button></div>
    <section className="users-summary"><div className="users-summary-icon"><UsersIcon size={20}/></div><div><strong>{users.length}</strong><span>usuários nesta página</span></div><div className="users-summary-note"><ShieldCheck size={17}/> Área restrita a superuser e administrador</div></section>
    {message&&<div className={`users-message ${message.type}`} role="status">{message.type==='success'?<CheckCircle2 size={18}/>:<Mail size={18}/>}<span>{message.text}</span></div>}
    <section className="catalog-card users-card"><div className="users-toolbar"><div className="search-box"><Search size={18}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="Buscar por nome, e-mail ou papel"/></div><span>{loading?'Carregando…':`${visible.length} exibidos`}</span></div>
      <div className="table-wrap"><table className="data-table"><thead><tr><th>Usuário</th><th>Papel / nível</th><th>Status</th><th>Cadastro</th><th>Ação</th></tr></thead><tbody>
        {loading?<tr><td colSpan="5" className="users-empty">Carregando usuários…</td></tr>:visible.length===0?<tr><td colSpan="5" className="users-empty">{message?.type==='error'?'Não foi possível carregar os dados.':'Nenhum usuário encontrado.'}</td></tr>:visible.map(user=>{
          const verified=Boolean(user.email_confirmed_at);
          return <tr key={user.id}><td><div className="users-identity"><strong>{user.full_name||'Nome não informado'}</strong><small>{user.email||'E-mail indisponível'}</small></div></td><td><span className="users-role">{user.role||'Sem perfil'}</span><small className="users-level">{Number.isInteger(user.access_level)?`Nível ${user.access_level}`:'Nível não definido'}</small></td><td><span className={verified?'users-status verified':'users-status pending'}>{verified?'Verificado':'Pendente'}</span></td><td>{user.created_at?new Date(user.created_at).toLocaleDateString('pt-BR'):'—'}</td><td>{verified?<span className="users-verified"><CheckCircle2 size={16}/> E-mail verificado</span>:<button className="secondary users-resend" onClick={()=>resend(user)} disabled={Boolean(sending)||!user.email}>{sending===user.id?'Enviando…':<><Mail size={16}/> Verificar e-mail</>}</button>}</td></tr>
        })}
      </tbody></table></div>
      <div className="users-pagination"><span>Página {page}</span><div><button className="secondary" disabled={page===1||loading} onClick={()=>setPage(value=>Math.max(1,value-1))}>Anterior</button><button className="secondary" disabled={!hasMore||loading} onClick={()=>setPage(value=>value+1)}>Próxima</button></div></div>
    </section>
  </main>;
}
