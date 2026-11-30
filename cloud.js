/* Reconstruir_CREA-RS — login e sincronização manual. Requer Supabase JS v2 e supabase/config.js */
(() => {
  const LOCAL_KEY = 'crea_rs_vistorias_demo_v1';
  let client = null, currentUser = null, currentProfile = null;
  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  function notice(message, error=false) { const box=$('cloudMessage'); if(box){box.textContent=message;box.className='notice '+(error?'error':'');} }
  function installPanel(){
    const panel=document.createElement('section'); panel.className='card cloud-card'; panel.id='cloudPanel';
    panel.innerHTML=`<div class="cardhead"><div><h2>Conta e sincronização</h2><p class="muted small">A sincronização é manual. Faça login online para validar conta e permissões.</p></div><span id="cloudState" class="badge warning">Desconectado</span></div>
    <form id="cloudLogin" class="cloud-login"><label>E-mail institucional<input id="cloudEmail" type="email" autocomplete="username" required></label><label>Senha<input id="cloudPassword" type="password" autocomplete="current-password" required></label><button class="primary" type="submit">Entrar</button></form>
    <div class="cloud-actions"><button id="cloudLogout" class="secondary hidden" type="button">Sair</button><button id="syncNow" class="primary" type="button" disabled>Sincronizar pendências</button></div><p id="cloudMessage" class="notice">Backend ainda não configurado.</p>`;
    const dashboard=$('dashboard'); dashboard.insertBefore(panel,dashboard.querySelector('.metrics'));
  }
  function readDrafts(){try{return JSON.parse(localStorage.getItem(LOCAL_KEY)||'[]')}catch{return[]}}
  function writeDrafts(records){localStorage.setItem(LOCAL_KEY,JSON.stringify(records));}
  async function refreshSession(){
    if(!client)return;
    const {data:{session},error}=await client.auth.getSession(); if(error)throw error;
    currentUser=session?.user||null;
    currentProfile=null;
    if(currentUser){const {data,error:pe}=await client.from('profiles').select('id,organization_id,full_name,role,active').eq('id',currentUser.id).maybeSingle();if(pe)throw pe;if(!data||!data.active){await client.auth.signOut();currentUser=null;throw new Error('Perfil não cadastrado ou desativado. Procure o administrador.');}currentProfile=data;}
    $('cloudLogin').classList.toggle('hidden',!!currentUser);$('cloudLogout').classList.toggle('hidden',!currentUser);$('syncNow').disabled=!currentUser;
    $('cloudState').textContent=currentUser?`${currentProfile.full_name} · ${currentProfile.role}`:'Desconectado';$('cloudState').className='badge '+(currentUser?'success':'warning');
    if(currentUser)notice('Sessão autenticada. A sincronização só ocorre ao clicar no botão.');
  }
  async function sync(){
    if(!client||!currentUser){notice('Faça login online antes de sincronizar.',true);return;}
    const records=readDrafts().filter(r=>!r.serverReportId);
    if(!records.length){notice('Não há rascunhos locais pendentes.');return;}
    $('syncNow').disabled=true;notice(`Enviando ${records.length} registro(s)... Não feche a página.`);
    try{
      const {data,error}=await client.rpc('sync_inspections',{payload:records});if(error)throw error;
      const outcomes=data?.results||[];const all=readDrafts();
      outcomes.forEach(o=>{const rec=all.find(r=>r.localId===o.localId);if(!rec)return;rec.syncResult=o.result;rec.syncMessage=o.message||'';if(o.result==='synced'){rec.serverReportId=o.reportId;rec.reportCode=o.reportCode;rec.propertyId=o.propertyId;rec.propertyCode=o.propertyCode;rec.status=o.status;rec.syncedAt=data.syncedAt;}});
      writeDrafts(all);window.dispatchEvent(new CustomEvent('cloud-sync-complete'));
      const ok=outcomes.filter(x=>x.result==='synced').length, dup=outcomes.filter(x=>x.result==='possible_duplicate').length;
      notice(`Sincronização concluída: ${ok} enviado(s), ${dup} possível(is) duplicado(s). Os duplicados foram preservados localmente.`);
      if(dup)alert('Há imóveis possivelmente duplicados. Os dados locais foram preservados. Gere relatório complementar após a análise da ocorrência.');
    }catch(e){notice('Falha de sincronização: '+(e.message||e).toString()+' — os dados locais foram mantidos.',true);}
    finally{$('syncNow').disabled=!currentUser;}
  }
  async function boot(){
    installPanel();
    const cfg=window.RECONSTRUIR_SUPABASE;
    if(!cfg||!cfg.url||cfg.url.includes('SEU-PROJETO')||!cfg.publishableKey||cfg.publishableKey.includes('SUA_CHAVE')){notice('Configuração ausente. Copie supabase/config.example.js para supabase/config.js e informe URL e chave pública do projeto.',true);return;}
    if(!window.supabase?.createClient){notice('Biblioteca Supabase não carregou. Verifique conexão com internet.',true);return;}
    client=window.supabase.createClient(cfg.url,cfg.publishableKey,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}});
    $('cloudLogin').addEventListener('submit',async e=>{e.preventDefault();const {error}=await client.auth.signInWithPassword({email:$('cloudEmail').value.trim(),password:$('cloudPassword').value});if(error){notice(error.message,true);return;}try{await refreshSession();}catch(err){notice(err.message,true);}});
    $('cloudLogout').addEventListener('click',async()=>{await client.auth.signOut();await refreshSession();notice('Sessão encerrada.');});$('syncNow').addEventListener('click',sync);
    client.auth.onAuthStateChange((_event)=>setTimeout(()=>refreshSession().catch(e=>notice(e.message,true)),0));
    try{await refreshSession();}catch(e){notice(e.message,true);}
  }
  document.addEventListener('DOMContentLoaded',boot);
})();
