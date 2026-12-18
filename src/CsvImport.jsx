import React, {useRef,useState} from 'react';
import {Upload,X} from 'lucide-react';
import {supabase} from './supabase';

function parseCsv(text) {
  const rows=[]; let row=[],value='',quoted=false;
  text=text.replace(/^\uFEFF/,'');
  for(let i=0;i<text.length;i++){
    const c=text[i];
    if(quoted){if(c==='"'&&text[i+1]==='"'){value+='"';i++}else if(c==='"')quoted=false;else value+=c}
    else if(c==='"'&&value==='')quoted=true;
    else if(c===';'){row.push(value);value=''}
    else if(c==='\n'||c==='\r'){if(c==='\r'&&text[i+1]==='\n')i++;row.push(value);if(row.some(x=>x.trim()))rows.push(row);row=[];value=''}
    else value+=c;
  }
  if(quoted)throw new Error('Há um campo entre aspas que não foi fechado.');
  row.push(value);if(row.some(x=>x.trim()))rows.push(row);
  if(!rows.length)throw new Error('O arquivo está vazio.');
  const headers=rows.shift().map(x=>x.trim().toLowerCase());
  const required=['codigo_produto','categoria','subcategoria','descricao','unidade'];
  if(new Set(headers).size!==headers.length||required.some(x=>!headers.includes(x)))throw new Error('Confira os cabeçalhos do CSV; código, categoria, subcategoria, descrição e unidade são obrigatórios.');
  return rows.map((values,index)=>{if(values.length!==headers.length)throw new Error(`A linha ${index+2} possui uma quantidade incorreta de colunas.`);return Object.fromEntries(headers.map((h,i)=>[h,values[i].trim()]))});
}
const norm=value=>String(value||'').trim().toLocaleLowerCase('pt-BR');
export default function CsvImport({taxonomy,onClose,onImported}){
  const ref=useRef(),[rows,setRows]=useState([]),[error,setError]=useState(''),[busy,setBusy]=useState(false),[defaultUnit,setDefaultUnit]=useState('');
  const read=async event=>{try{const file=event.target.files?.[0];if(!file)return;const parsed=parseCsv(await file.text());if(!parsed.length)throw new Error('O arquivo não contém produtos.');setRows(parsed);setError('')}catch(err){setRows([]);setError(err.message)}event.target.value=''};
  const seen=new Set();
  const problems=rows.map(row=>{
    const issues=[];const code=norm(row.codigo_produto);if(!code)issues.push('Código legado ausente');else if(seen.has(code))issues.push('Código legado repetido');else seen.add(code);
    if(!row.descricao)issues.push('Descrição ausente');if(!row.unidade)issues.push('Unidade pendente');
    for(const key of ['forca_n','medida_mm'])if(row[key]&&!/^\d+(?:[.,]\d+)?$/.test(row[key]))issues.push(key==='forca_n'?'Força inválida':'Medida inválida');
    const cat=taxonomy.categories.find(c=>c.active&&norm(c.name)===norm(row.categoria));
    if(!cat)issues.push('Categoria não encontrada ou arquivada');else if(!taxonomy.subcategories.some(s=>s.active&&s.category_id===cat.id&&norm(s.name)===norm(row.subcategoria)))issues.push('Subcategoria não encontrada ou arquivada');
    return issues;
  });
  const invalid=problems.filter(p=>p.length).length, missing=rows.filter(r=>!r.unidade).length;
  const save=async()=>{if(busy||invalid||!rows.length)return;setBusy(true);setError('');try{const {data,error:rpcError}=await supabase.rpc('import_jd_products',{items:rows});if(rpcError)throw rpcError;onImported(data);onClose()}catch(err){console.error('Falha ao importar produtos:',err);setError(err.message||'Não foi possível confirmar a importação. Confira o catálogo antes de tentar novamente.')}finally{setBusy(false)}};
  return <div className="modal-backdrop"><section className="modal import-modal" role="dialog" aria-modal="true" aria-labelledby="import-title"><button type="button" className="close-modal" aria-label="Fechar" onClick={onClose} disabled={busy}><X size={20}/></button><p className="eyebrow blue">IMPORTAR PRODUTOS</p><h2 id="import-title">Importar CSV de produtos</h2><p className="muted">Revise as linhas antes de salvar. Os novos códigos serão gerados pelo banco.</p>{error&&<p className="error" role="alert">{error}</p>}
    {!rows.length?<button type="button" className="drop-zone" onClick={()=>ref.current?.click()}><Upload size={28}/><strong>Selecionar arquivo CSV</strong><span>UTF-8, separado por ponto e vírgula (;)</span></button>:<><p><strong>{rows.length}</strong> produtos · {invalid?`${invalid} com pendências`:'Todos prontos para importar'}</p>{missing>0&&<div className="import-unit-fix"><label htmlFor="default-unit">Unidade para preencher os {missing} campos vazios</label><div><select id="default-unit" value={defaultUnit} onChange={e=>setDefaultUnit(e.target.value)}><option value="">Selecione</option>{['Unidade','Par','Kit','Caixa','Barra'].map(x=><option key={x}>{x}</option>)}</select><button type="button" className="secondary" disabled={!defaultUnit} onClick={()=>setRows(current=>current.map(row=>row.unidade?row:{...row,unidade:defaultUnit}))}>Preencher vazios</button></div><small>Use apenas se a mesma unidade se aplicar a todos os campos vazios. Também é possível ajustar cada linha abaixo.</small></div>}
    <div className="preview-table"><table><thead><tr><th>Linha</th><th>Código antigo</th><th>Categoria / subcategoria</th><th>Descrição</th><th>Unidade</th><th>Situação</th></tr></thead><tbody>{rows.map((row,index)=><tr key={index}><td>{index+2}</td><td>{row.codigo_produto}</td><td>{row.categoria} / {row.subcategoria}</td><td>{row.descricao}</td><td><select aria-label={`Unidade da linha ${index+2}`} value={row.unidade} onChange={e=>setRows(current=>current.map((item,i)=>i===index?{...item,unidade:e.target.value}:item))}><option value="">Selecione</option>{row.unidade&&!['Unidade','Par','Kit','Caixa','Barra'].includes(row.unidade)&&<option>{row.unidade}</option>}{['Unidade','Par','Kit','Caixa','Barra'].map(x=><option key={x}>{x}</option>)}</select></td><td>{problems[index].length?problems[index].join('; '):'Pronto'}</td></tr>)}</tbody></table></div><div className="modal-actions"><button type="button" className="secondary" onClick={()=>ref.current?.click()} disabled={busy}>Trocar arquivo</button><button type="button" className="primary compact" disabled={busy||!!invalid} onClick={save}>{busy?'Importando...':`Importar ${rows.length} produtos`}</button></div></>}
    <input ref={ref} type="file" accept=".csv,text/csv" hidden onChange={read}/></section></div>;
}
