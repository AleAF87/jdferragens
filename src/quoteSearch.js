export const normalize=value=>String(value||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toUpperCase().replace(/[\s\-_.\/]+/g,'');
export const identifiers=product=>[product.code,product.sku,product.barcode].filter(Boolean);
export const exactCode=(value,product)=>identifiers(product).some(id=>{const a=normalize(value),b=normalize(id);return a===b||(/^\d+$/.test(a)&&/^\d+$/.test(b)&&a.replace(/^0+(?=\d)/,'')===b.replace(/^0+(?=\d)/,''))});
export const matchesProduct=(value,product)=>{const query=normalize(value);return Boolean(query)&&[product.name,...identifiers(product)].some(x=>normalize(x).includes(query))};
export const matchesCustomer=(value,customer)=>{const query=normalize(value);return Boolean(query)&&[customer.name,customer.cpf,customer.cnpj].some(x=>normalize(x).includes(query))};
