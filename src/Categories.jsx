import React, {useState} from 'react';
import {ChevronRight, Folder, FolderOpen, Layers, Pencil, Plus, Search, Archive, ArchiveRestore, X} from 'lucide-react';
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
  const categories=taxonomy.categories;
  const selected=categories.find(item=>item.id===selectedId);
  const subcategories=taxonomy.subcategories.filter(item=>item.category_id===selectedId);
  const filtered=categories.filter(item=>item.name.toLocaleLowerCase('pt-BR').includes(query.trim().toLocaleLowerCase('pt-BR')));
  const count=id=>taxonomy.subcategories.filter(item=>item.category_id===id).length;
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
    } catch(error){console.error('Falha ao salvar opção:',error);setMessage(error.code==='23505'?'Já existe uma opção com esse nome. Se estiver arquivada, você pode reativá-la.':'Não foi possível salvar. Verifique a conexão e as permissões.')}
    finally{setBusy(false)}
  };
  const toggleArchive=async(type,row)=>{
    const activate=!row.active;
    const explanation=type==='category'&&!activate&&count(row.id)?' Suas subcategorias também deixam de aparecer nos selects enquanto a categoria estiver arquivada.':'';
    if(!activate&&!window.confirm(`Arquivar “${row.name}”? Ela não aparecerá em novos cadastros.${explanation}\n\nOs produtos já cadastrados manterão essa informação.`))return;
    setBusy(true);setMessage('');
    try{const table=type==='category'?'product_categories':'product_subcategories';const {error}=await supabase.from(table).update({active:activate}).eq('id',row.id);if(error)throw error;await refresh();if(form?.id===row.id)cancel()}
    catch(error){console.error('Falha ao atualizar opção:',error);setMessage('Não foi possível atualizar a opção.')}
    finally{setBusy(false)}
  };
  return <main className="page taxonomy-page">
    <div className="page-title"><div><p className="eyebrow blue">CONFIGURAÇÕES DO CATÁLOGO</p><h1>Categorias e subcategorias</h1><p>Organize seus produtos em grupos fáceis de encontrar.</p></div><button className="primary compact" onClick={()=>start('category')}><Plus size={17}/> Nova categoria</button></div>
    {message&&!form&&<p className="error" role="alert">{message}</p>}
    <div className="taxonomy-workspace">
      <section className="taxonomy-panel" aria-label="Categorias"><div className="taxonomy-panel-heading"><h2>Categorias <span>{categories.length}</span></h2><p>Selecione uma categoria para ver suas subcategorias.</p></div><div className="taxonomy-search"><Search size={17}/><input aria-label="Buscar categoria" placeholder="Buscar categoria..." value={query} onChange={e=>setQuery(e.target.value)}/></div>
        <div className="taxonomy-category-list">{filtered.length?filtered.map(item=><button type="button" key={item.id} className={`taxonomy-category ${selectedId===item.id?'selected':''} ${!item.active?'archived':''}`} onClick={()=>{setSelectedId(item.id);cancel()}}><span className="taxonomy-category-icon"><Folder size={18}/></span><span className="taxonomy-category-label"><strong>{item.name}</strong><small>{!item.active&&<span className="taxonomy-archive-label">Arquivada · </span>}{count(item.id)} {count(item.id)===1?'subcategoria':'subcategorias'}</small></span><ChevronRight size={17}/></button>):<p className="taxonomy-empty-list">{query?'Nenhuma categoria encontrada.':'Nenhuma categoria cadastrada. Comece adicionando uma categoria.'}</p>}</div>
      </section>
      <section className="taxonomy-panel taxonomy-detail" aria-label="Subcategorias">{selected?<><div className="taxonomy-detail-head"><div className="taxonomy-detail-title"><span className="taxonomy-detail-icon"><FolderOpen size={22}/></span><div><span className="taxonomy-kicker">CATEGORIA SELECIONADA</span><h2 className={!selected.active?"taxonomy-archived-name":""}>{selected.name}{!selected.active&&<span className="taxonomy-archive-badge">Arquivada</span>}</h2></div></div><div className="product-actions"><button type="button" title="Editar categoria" aria-label={`Editar categoria ${selected.name}`} onClick={()=>start('category',selected)}><Pencil size={17}/></button><button type="button" title={selected.active?"Arquivar categoria":"Reativar categoria"} aria-label={`${selected.active?"Arquivar":"Reativar"} categoria ${selected.name}`} className="taxonomy-archive-action" disabled={busy} onClick={()=>toggleArchive('category',selected)}>{selected.active?<Archive size={17}/>:<ArchiveRestore size={17}/>}<span>{selected.active?"Arquivar":"Reativar"}</span></button></div></div>
        <div className="taxonomy-subheading"><div><h3>Subcategorias <span>{subcategories.length}</span></h3><p>{selected.active?"Opções disponíveis e arquivadas nesta categoria.":"Categoria arquivada: suas subcategorias não aparecem nos selects."}</p></div><button className="secondary" disabled={!selected.active} onClick={()=>start('subcategory')}><Plus size={16}/> Nova subcategoria</button></div>
        {subcategories.length?<div className="taxonomy-sub-list">{subcategories.map(item=><div key={item.id}><span className={`taxonomy-sub-name ${!item.active?"taxonomy-archived-name":""}`}><Layers size={16}/><span>{item.name}</span>{!item.active&&<span className="taxonomy-archive-badge">Arquivada</span>}</span><div className="product-actions"><button type="button" title="Editar subcategoria" aria-label={`Editar subcategoria ${item.name}`} onClick={()=>start('subcategory',item)}><Pencil size={17}/></button><button type="button" title={item.active?"Arquivar subcategoria":"Reativar subcategoria"} aria-label={`${item.active?"Arquivar":"Reativar"} subcategoria ${item.name}`} className="taxonomy-archive-action" disabled={busy} onClick={()=>toggleArchive('subcategory',item)}>{item.active?<Archive size={17}/>:<ArchiveRestore size={17}/>}<span>{item.active?"Arquivar":"Reativar"}</span></button></div></div>)}</div>:<div className="taxonomy-empty"><Layers size={25}/><strong>Nenhuma subcategoria ainda</strong><p>Adicione a primeira opção para {selected.name}.</p><button className="secondary" disabled={!selected.active} onClick={()=>start('subcategory')}><Plus size={16}/> Nova subcategoria</button></div>}
      </>:<div className="taxonomy-empty taxonomy-prompt"><span className="taxonomy-detail-icon"><FolderOpen size={25}/></span><strong>Escolha uma categoria</strong><p>Selecione uma categoria na lista para visualizar e administrar suas subcategorias.</p></div>}</section>
    </div>
    {form&&<div className="modal-backdrop"><form className="modal taxonomy-modal" role="dialog" aria-modal="true" aria-labelledby="taxonomy-modal-title" onSubmit={save}><button type="button" className="close-modal" aria-label="Fechar" onClick={cancel}><X size={20}/></button><p className="eyebrow blue">{form.type==='category'?'CATEGORIA':'SUBCATEGORIA'}</p><h2 id="taxonomy-modal-title">{form.id?'Editar':'Nova'} {form.type==='category'?'categoria':'subcategoria'}</h2><p className="muted">{form.type==='subcategory'?`Categoria: ${selected?.name||''}`:'Informe um nome para organizar seus produtos.'}</p><label htmlFor="taxonomy-name">Nome</label><input id="taxonomy-name" autoFocus maxLength={120} required value={name} onChange={e=>setName(e.target.value)} placeholder={form.type==='category'?'Ex.: Dobradiças':'Ex.: Reta'}/>{message&&<p className="error" role="alert">{message}</p>}<div className="modal-actions"><button type="button" className="secondary" onClick={cancel}>Cancelar</button><button className="primary compact" disabled={busy}>{busy?'Salvando...':'Salvar'}</button></div></form></div>}
  </main>;
}
