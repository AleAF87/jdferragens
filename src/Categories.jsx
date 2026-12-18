import React, {useState} from 'react';
import {ChevronRight, Folder, FolderOpen, Layers, Pencil, Plus, Search, Trash2, X} from 'lucide-react';
import {supabase} from './supabase';

export async function loadTaxonomy() {
  const [categories, subcategories] = await Promise.all([
    supabase.from('product_categories').select('id,name,active').order('name'),
    supabase.from('product_subcategories').select('id,category_id,name,active').order('name'),
  ]);
  if (categories.error || subcategories.error) throw categories.error || subcategories.error;
  return {categories:categories.data || [], subcategories:subcategories.data || []};
}

export default function Categories({taxonomy, refresh}) {
  const [selectedId,setSelectedId]=useState(''), [query,setQuery]=useState(''), [form,setForm]=useState(null), [name,setName]=useState(''), [message,setMessage]=useState(''), [busy,setBusy]=useState(false);
  const categories=taxonomy.categories.filter(item=>item.active);
  const selected=categories.find(item=>item.id===selectedId);
  const subcategories=taxonomy.subcategories.filter(item=>item.active&&item.category_id===selectedId);
  const filtered=categories.filter(item=>item.name.toLocaleLowerCase('pt-BR').includes(query.trim().toLocaleLowerCase('pt-BR')));
  const count=id=>taxonomy.subcategories.filter(item=>item.active&&item.category_id===id).length;
  const start=(type,row=null)=>{setForm({type,id:row?.id||null});setName(row?.name||'');setMessage('')};
  const cancel=()=>{setForm(null);setName('');setMessage('')};
  const save=async event=>{
    event.preventDefault();const value=name.trim();if(!value||busy||!form)return;
    setBusy(true);setMessage('');
    try {
      const table=form.type==='subcategory'?'product_subcategories':'product_categories';
      const payload=form.type==='subcategory'?{name:value,category_id:selectedId}:{name:value};
      const operation=form.id?supabase.from(table).update(payload).eq('id',form.id):supabase.from(table).insert(payload);
      const {error}=await operation;if(error)throw error;await refresh();cancel();
    } catch(error){console.error('Falha ao salvar opção:',error);setMessage(error.code==='23505'?'Já existe uma opção com esse nome.':'Não foi possível salvar. Verifique a conexão e as permissões.')}
    finally{setBusy(false)}
  };
  const remove=async(type,row)=>{
    const description=type==='category'&&count(row.id)?' Suas subcategorias também deixarão de aparecer nas opções.':'';
    if(!window.confirm(`Remover “${row.name}” das opções dos campos de seleção?${description}\n\nOs produtos já cadastrados manterão essa informação.`))return;
    setBusy(true);setMessage('');
    try{const table=type==='category'?'product_categories':'product_subcategories';const {error}=await supabase.from(table).update({active:false}).eq('id',row.id);if(error)throw error;await refresh();if(type==='category'&&selectedId===row.id)setSelectedId('');if(form?.id===row.id)cancel()}
    catch(error){console.error('Falha ao remover opção:',error);setMessage('Não foi possível remover a opção.')}
    finally{setBusy(false)}
  };
  return <main className="page taxonomy-page">
    <div className="page-title"><div><p className="eyebrow blue">CONFIGURAÇÕES DO CATÁLOGO</p><h1>Categorias e subcategorias</h1><p>Organize seus produtos em grupos fáceis de encontrar.</p></div><button className="primary compact" onClick={()=>start('category')}><Plus size={17}/> Nova categoria</button></div>
    {message&&!form&&<p className="error" role="alert">{message}</p>}
    <div className="taxonomy-workspace">
      <section className="taxonomy-panel" aria-label="Categorias"><div className="taxonomy-panel-heading"><h2>Categorias <span>{categories.length}</span></h2><p>Selecione uma categoria para ver suas subcategorias.</p></div><div className="taxonomy-search"><Search size={17}/><input aria-label="Buscar categoria" placeholder="Buscar categoria..." value={query} onChange={e=>setQuery(e.target.value)}/></div>
        <div className="taxonomy-category-list">{filtered.length?filtered.map(item=><button type="button" key={item.id} className={`taxonomy-category ${selectedId===item.id?'selected':''}`} onClick={()=>{setSelectedId(item.id);cancel()}}><span className="taxonomy-category-icon"><Folder size={18}/></span><span className="taxonomy-category-label"><strong>{item.name}</strong><small>{count(item.id)} {count(item.id)===1?'subcategoria':'subcategorias'}</small></span><ChevronRight size={17}/></button>):<p className="taxonomy-empty-list">{query?'Nenhuma categoria encontrada.':'Nenhuma categoria cadastrada. Comece adicionando uma categoria.'}</p>}</div>
      </section>
      <section className="taxonomy-panel taxonomy-detail" aria-label="Subcategorias">{selected?<><div className="taxonomy-detail-head"><div className="taxonomy-detail-title"><span className="taxonomy-detail-icon"><FolderOpen size={22}/></span><div><span className="taxonomy-kicker">CATEGORIA SELECIONADA</span><h2>{selected.name}</h2></div></div><div className="product-actions"><button type="button" title="Editar categoria" aria-label={`Editar categoria ${selected.name}`} onClick={()=>start('category',selected)}><Pencil size={17}/></button><button type="button" title="Remover categoria" aria-label={`Remover categoria ${selected.name}`} className="danger" disabled={busy} onClick={()=>remove('category',selected)}><Trash2 size={17}/></button></div></div>
        <div className="taxonomy-subheading"><div><h3>Subcategorias <span>{subcategories.length}</span></h3><p>Opções disponíveis dentro desta categoria.</p></div><button className="secondary" onClick={()=>start('subcategory')}><Plus size={16}/> Nova subcategoria</button></div>
        {subcategories.length?<div className="taxonomy-sub-list">{subcategories.map(item=><div key={item.id}><span className="taxonomy-sub-name"><Layers size={16}/>{item.name}</span><div className="product-actions"><button type="button" title="Editar subcategoria" aria-label={`Editar subcategoria ${item.name}`} onClick={()=>start('subcategory',item)}><Pencil size={17}/></button><button type="button" title="Remover subcategoria" aria-label={`Remover subcategoria ${item.name}`} className="danger" disabled={busy} onClick={()=>remove('subcategory',item)}><Trash2 size={17}/></button></div></div>)}</div>:<div className="taxonomy-empty"><Layers size={25}/><strong>Nenhuma subcategoria ainda</strong><p>Adicione a primeira opção para {selected.name}.</p><button className="secondary" onClick={()=>start('subcategory')}><Plus size={16}/> Nova subcategoria</button></div>}
      </>:<div className="taxonomy-empty taxonomy-prompt"><span className="taxonomy-detail-icon"><FolderOpen size={25}/></span><strong>Escolha uma categoria</strong><p>Selecione uma categoria na lista para visualizar e administrar suas subcategorias.</p></div>}</section>
    </div>
    {form&&<div className="modal-backdrop"><form className="modal taxonomy-modal" role="dialog" aria-modal="true" aria-labelledby="taxonomy-modal-title" onSubmit={save}><button type="button" className="close-modal" aria-label="Fechar" onClick={cancel}><X size={20}/></button><p className="eyebrow blue">{form.type==='category'?'CATEGORIA':'SUBCATEGORIA'}</p><h2 id="taxonomy-modal-title">{form.id?'Editar':'Nova'} {form.type==='category'?'categoria':'subcategoria'}</h2><p className="muted">{form.type==='subcategory'?`Categoria: ${selected?.name||''}`:'Informe um nome para organizar seus produtos.'}</p><label htmlFor="taxonomy-name">Nome</label><input id="taxonomy-name" autoFocus maxLength={120} required value={name} onChange={e=>setName(e.target.value)} placeholder={form.type==='category'?'Ex.: Dobradiças':'Ex.: Reta'}/>{message&&<p className="error" role="alert">{message}</p>}<div className="modal-actions"><button type="button" className="secondary" onClick={cancel}>Cancelar</button><button className="primary compact" disabled={busy}>{busy?'Salvando...':'Salvar'}</button></div></form></div>}
  </main>;
}
