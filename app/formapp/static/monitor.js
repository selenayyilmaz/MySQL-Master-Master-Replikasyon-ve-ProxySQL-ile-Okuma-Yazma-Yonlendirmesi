// İzleme paneli: durumu 3 saniyede bir okur, son 60 gecikme örneğini grafikte tutar.
(() => {
  const url = document.currentScript.dataset.url;
  const $ = id => document.getElementById(id);
  const esc = value => String(value ?? '–').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
  const number = value => Number(value).toLocaleString('tr-TR');
  const history = {};

  const uptime = s =>
    s >= 86400 ? `${Math.floor(s / 86400)} gün`
    : s >= 3600 ? `${Math.floor(s / 3600)} sa ${Math.floor(s % 3600 / 60)} dk`
    : s >= 60 ? `${Math.floor(s / 60)} dk` : `${s} sn`;

  function spark(samples, limit) {
    const top = Math.max(limit * 1.5, ...samples.map(v => v ?? 0));
    const x = i => (i + 60 - samples.length) * 300 / 59;
    const y = v => 42 - v / top * 40;
    let path = '', pen = false;   // gecikme okunamadığında çizgi kesilir
    samples.forEach((v, i) => {
      if (v == null) { pen = false; return; }
      path += `${pen ? 'L' : 'M'}${x(i).toFixed(1)} ${y(v).toFixed(1)}`;
      pen = true;
    });
    return `<svg class="spark" viewBox="0 0 300 44" preserveAspectRatio="none" role="img" aria-label="Son 3 dakikanın replikasyon gecikmesi">
      <path d="M0 ${y(limit)}H300" stroke="#c93c31" stroke-dasharray="4 4" vector-effect="non-scaling-stroke"/>
      <path d="${path}" fill="none" stroke="#0f766e" stroke-width="2" vector-effect="non-scaling-stroke"/></svg>
      <div class="muted small">Son 3 dakika, kesikli çizgi ${limit} sn eşiği</div>`;
  }

  function nodeCard(node, limit) {
    const samples = history[node.name] ??= [];
    samples.push(node.online ? node.lag : null);
    if (samples.length > 60) samples.shift();
    const body = node.online ? `
      <div class="d-flex justify-content-between align-items-end mb-2">
        <div><div class="muted">Replikasyon gecikmesi</div><div class="lag">${node.lag == null ? 'Okunamıyor' : esc(node.lag) + ' sn'}</div></div>
        <span class="tag ${node.replication_ok ? 'good' : 'bad'}">${node.replication_ok ? 'Replikasyon sağlıklı' : 'Replikasyon sorunlu'}</span>
      </div>
      ${spark(samples, limit)}
      <dl class="facts mt-3">
        <dt>Kaynak</dt><dd>${esc(node.source)}</dd>
        <dt>IO / SQL</dt><dd>${esc(node.io)} / ${esc(node.sql)}</dd>
        <dt>read_only</dt><dd>${node.read_only ? 'Açık' : 'Kapalı'}</dd>
        <dt>Çalışma süresi</dt><dd>${uptime(node.uptime)}</dd>
        <dt>Sürüm</dt><dd>MySQL ${esc(node.version)}</dd>
      </dl>
      ${node.replication_error ? `<div class="alert alert-danger mt-3 mb-0">${esc(node.replication_error)}</div>` : ''}`
      : `<div class="alert alert-danger mb-0"><strong>Bağlantı kurulamadı.</strong> ${esc(node.error)}</div>`;
    return `<div class="col-lg-6"><div class="panel h-100"><div class="panel-head">
      <h2><span class="dot ${node.online ? 'good' : 'bad'}"></span>${esc(node.name)} ${node.online ? 'çalışıyor' : 'kapalı'}</h2>
      <span class="muted">${esc(node.role)}, HG${node.hostgroup}, ${esc(node.host)}</span></div>
      <div class="panel-body">${body}</div></div></div>`;
  }

  function render(data) {
    $('nodes').innerHTML = data.nodes.map(node => nodeCard(node, data.lag_limit)).join('');
    const px = data.proxysql;
    if (!px.online) {
      $('split').innerHTML = `<div class="alert alert-danger mb-0"><strong>ProxySQL istatistikleri okunamadı.</strong> ${esc(px.error)}</div>`;
      $('servers').innerHTML = $('digests').innerHTML = '';
      return;
    }
    const write = px.totals[10], read = px.totals[20], cache = px.totals[-1] || 0, total = write + read + cache;
    const percent = value => total ? 100 * value / total : 0;
    const label = value => percent(value).toFixed(1).replace('.', ',');
    $('split').innerHTML = `
      <div class="split mb-2"><i class="hg10" style="width:${percent(write)}%"></i><i class="hg20" style="width:${percent(read)}%"></i><i class="hg-1" style="width:${percent(cache)}%"></i></div>
      <div class="d-flex flex-wrap justify-content-between gap-2">
        <span><span class="dot hg10"></span>HG10, Node 1: <b>${number(write)}</b> sorgu (%${label(write)})</span>
        <span><span class="dot hg20"></span>HG20, okuma (Node 2 + Node 1): <b>${number(read)}</b> sorgu (%${label(read)})</span>
        <span><span class="dot hg-1"></span>Önbellek, veritabanına gitmedi: <b>${number(cache)}</b> sorgu (%${label(cache)})</span></div>`;
    $('servers').innerHTML = px.servers.map(s => `<tr><td>HG${esc(s.hostgroup)}</td><td>${esc(s.srv_host)}</td>
      <td><span class="tag ${s.status === 'ONLINE' ? 'good' : 'bad'}">${esc(s.status)}</span></td>
      <td class="num">${number(s.Queries)}</td><td class="num">${number(s.ConnERR)}</td></tr>`).join('');
    $('digests').innerHTML = px.digests.map(d => {
      const text = d.digest_text.length > 140 ? d.digest_text.slice(0, 140) + '…' : d.digest_text;
      const hg = d.hostgroup === -1 ? 'Önbellek' : `HG${d.hostgroup}`;
      return `<tr><td class="text-nowrap"><span class="dot hg${d.hostgroup}"></span>${hg}</td>
        <td><code class="sql">${esc(text)}</code></td><td class="num">${number(d.count_star)}</td>
        <td class="num">${esc(String(d.avg_ms).replace('.', ','))}</td></tr>`;
    }).join('');
  }

  async function refresh() {
    try {
      const response = await fetch(url);
      if (response.redirected) { location.reload(); return; }   // oturum bitmiş
      if (!response.ok) throw new Error(response.status);
      render(await response.json());
      $('updated').textContent = `Son güncelleme ${new Date().toLocaleTimeString('tr-TR')}, 3 saniyede bir yenilenir`;
    } catch {
      $('updated').textContent = 'Uygulama sunucusuna ulaşılamıyor, yeniden deneniyor…';
    }
    setTimeout(refresh, 3000);
  }
  refresh();
})();
