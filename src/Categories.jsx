import React, {useState} from 'react';
import {Pencil, Plus, Trash2} from 'lucide-react';
import {supabase} from './supabase';

export async function loadTaxonomy() {
  const [categories, subcategories] = await Promise.all([
    supabase.from('product_categories').select('id,name,active').order('name'),
    supabase.from('product_subcategories').select('id,category_id,name,active').order('name'),
  ]);
  if (categories.error || subcategories.error) throw categories.error || subcategories.error;
  return {categories: categories.data || [], subcategories: subcategories.data || []};
}

export default function Categories({taxonomy, refresh}) {
  const [category, setCategory] = useState('');
  const [name, setName] = useState('');
  const [editing, setEditing] = useState(null);
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  const categories = taxonomy.categories.filter(item => item.active);
  const selected = categories.find(item => item.id === category);
  const rows = category ? taxonomy.subcategories.filter(item => item.category_id === category && item.active) : categories;
  const save = async event => {
    event.preventDefault();
    const value = name.trim();
    if (!value || busy) return;
    setBusy(true); setMessage('');
    try {
      const table = category ? 'product_subcategories' : 'product_categories';
      const payload = category ? {name:value, category_id:category} : {name:value};
      const query = editing ? supabase.from(table).update(payload).eq('id', editing) : supabase.from(table).insert(payload);
      const {error} = await query;
      if (error) throw error;
      await refresh(); setName(''); setEditing(null);
    } catch (error) { console.error('Falha ao salvar categoria:', error); setMessage(error.code === '23505' ? 'Já existe uma opção com esse nome.' : 'Não foi possível salvar. Verifique a conexão e as permissões.'); }
    finally { setBusy(false); }
  };
  const remove = async row => {
    if (!window.confirm(`Remover “${row.name}” das opções disponíveis?`)) return;
    setBusy(true); setMessage('');
    try {
      const table = category ? 'product_subcategories' : 'product_categories';
      const {error} = await supabase.from(table).update({active:false}).eq('id',row.id);
      if (error) throw error;
      await refresh(); if(editing===row.id){setEditing(null);setName('');}
    } catch (error) { console.error('Falha ao remover categoria:', error); setMessage('Não foi possível remover a opção.'); }
    finally { setBusy(false); }
  };
  return <main className="page"><div className="page-title"><div><p className="eyebrow blue">CONFIGURAÇÕES DO CATÁLOGO</p><h1>Categorias e subcategorias</h1><p>Organize as opções usadas no cadastro de produtos.</p></div></div>
    <section className="catalog-card taxonomy-card"><label>Categoria <select value={category} onChange={event=>{setCategory(event.target.value);setEditing(null);setName('');setMessage('')}}><option value="">Todas as categorias</option>{categories.map(item=><option key={item.id} value={item.id}>{item.name}</option>)}</select></label>
      <h2>{selected ? `Subcategorias de ${selected.name}` : 'Categorias'}</h2>
      <form className="taxonomy-form" onSubmit={save}><label htmlFor="taxonomy-name">{selected?'Nome da subcategoria':'Nome da categoria'}</label><div><input id="taxonomy-name" maxLength={120} required value={name} onChange={event=>setName(event.target.value)} placeholder={selected?'Ex.: Reta':'Ex.: Dobradiças'}/><button className="primary compact" disabled={busy}><Plus size={16}/>{editing?'Salvar':'Adicionar'}</button>{editing&&<button type="button" className="secondary" onClick={()=>{setEditing(null);setName('')}}>Cancelar</button>}</div></form>
      {message&&<p className="error" role="alert">{message}</p>}
      <div className="taxonomy-list">{rows.length===0?<p>Nenhuma opção cadastrada.</p>:rows.map(row=><div key={row.id}><span>{row.name}</span><div className="product-actions"><button type="button" title="Editar" aria-label={`Editar ${row.name}`} onClick={()=>{setEditing(row.id);setName(row.name)}}><Pencil size={17}/></button><button type="button" title="Remover" aria-label={`Remover ${row.name}`} className="danger" disabled={busy} onClick={()=>remove(row)}><Trash2 size={17}/></button></div></div>)}</div>
    </section></main>;
}
