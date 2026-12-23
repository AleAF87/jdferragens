import React, {useEffect, useState} from 'react';
import {Clock3, Save} from 'lucide-react';
import {supabase} from './supabase';
import './settings-page.css';

export default function SettingsPage() {
  const [days, setDays] = useState('');
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');

  useEffect(() => {
    let active = true;
    (async () => {
      try {
        const {data, error: failure} = await supabase.rpc('jd_reservation_settings_get');
        if (failure) throw failure;
        if (!data?.length) throw new Error('Configuração não encontrada.');
        if (active) setDays(data[0].alert_days == null ? '' : String(data[0].alert_days));
      } catch (err) {
        console.error('Falha ao carregar configuração de reserva:', err);
        if (active) setError('Não foi possível carregar a configuração. Confira a atualização do banco e suas permissões.');
      } finally { if (active) setLoading(false); }
    })();
    return () => { active = false; };
  }, []);

  const save = async event => {
    event.preventDefault();
    if (saving || loading || error) return;
    const value = Number(days);
    if (!Number.isInteger(value) || value < 1 || value > 3650) {
      setMessage('Informe um número inteiro entre 1 e 3650 dias.');
      return;
    }
    setSaving(true); setMessage('');
    try {
      const {error: failure} = await supabase.rpc('jd_reservation_settings_set', {p_alert_days: value});
      if (failure) throw failure;
      setMessage('Prazo de alerta salvo.');
    } catch (err) {
      console.error('Falha ao salvar configuração de reserva:', err);
      setMessage('Não foi possível salvar o prazo. Tente novamente.');
    } finally { setSaving(false); }
  };

  return <main className="page settings-page">
    <div className="page-title"><div><p className="eyebrow blue">ADMINISTRAÇÃO</p><h1>Configurações</h1><p>Preferências para o funcionamento do sistema.</p></div></div>
    <section className="settings-card"><div className="settings-heading"><span><Clock3 size={21}/></span><div><h2>Alerta de reservas</h2><p>Defina o prazo contado a partir da data do orçamento.</p></div></div>
      {error ? <p className="error" role="alert">{error}</p> : <form onSubmit={save}><label htmlFor="reservation-days">Prazo para alerta <span>(dias)</span></label><input id="reservation-days" type="number" min="1" max="3650" step="1" required value={days} disabled={loading||saving} onChange={event=>{setDays(event.target.value);setMessage('')}} placeholder="Informe o número de dias"/><p className="muted">O prazo serve para indicar a idade da reserva. As peças permanecem reservadas até o cancelamento pelo administrador.</p><p className="muted">O contador aparecerá na página de orçamentos quando ela estiver disponível.</p>{message&&<p role="status">{message}</p>}<button className="primary compact" disabled={loading||saving}><Save size={16}/>{saving?'Salvando...':'Salvar configuração'}</button></form>}
    </section>
  </main>;
}
