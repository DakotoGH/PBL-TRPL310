(() => {
  'use strict';

  const FIREBASE_API_KEY = 'AIzaSyAwkWLkKzJJlDjWq7_-oikiYtyXmefAO7U';
  const SESSION_KEY = 'v_edumatch_admin_session';
  const GENERIC_LOGIN_ERROR = 'Email atau kata sandi salah.';
  const loginView = document.getElementById('login-view');
  const appView = document.getElementById('app-view');
  const loginForm = document.getElementById('login-form');
  const loginError = document.getElementById('login-error');
  const toastElement = document.getElementById('toast');
  const deleteDialog = document.getElementById('delete-dialog');
  const deleteForm = document.getElementById('delete-form');
  const state = { session: null, data: null, page: 'dashboard', selectedProgram: null, filter: 'pending', search: '', deletingId: null, busy: false, emailVisible: false, pendingBoothAction: null };
  let toastTimer;

  function readSession() {
    try {
      return JSON.parse(sessionStorage.getItem(SESSION_KEY) || 'null');
    } catch (_) {
      return null;
    }
  }

  function saveSession(session) {
    state.session = session;
    sessionStorage.setItem(SESSION_KEY, JSON.stringify(session));
  }

  function clearSession() {
    state.session = null;
    state.emailVisible = false;
    sessionStorage.removeItem(SESSION_KEY);
    const emailElement = document.getElementById('admin-email-side');
    if (emailElement) emailElement.hidden = true;
    const emailToggle = document.getElementById('admin-email-toggle');
    if (emailToggle) {
      emailToggle.setAttribute('aria-pressed', 'false');
      emailToggle.setAttribute('aria-label', 'Tampilkan email admin');
      emailToggle.title = 'Tampilkan email admin';
      emailToggle.dataset.visible = 'false';
    }
  }

  function escapeHtml(value) {
    return String(value ?? '').replace(/[&<>"']/g, (character) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[character]);
  }

  function showToast(message, isError = false) {
    toastElement.textContent = message;
    toastElement.classList.toggle('error', isError);
    toastElement.classList.add('visible');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toastElement.classList.remove('visible'), 3200);
  }

  function showLogin(message = '') {
    loginView.hidden = false;
    appView.hidden = true;
    loginError.textContent = message;
  }

  function showApp() {
    loginView.hidden = true;
    appView.hidden = false;
  }

  async function signIn(email, password) {
    let response;
    try {
      response = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${encodeURIComponent(FIREBASE_API_KEY)}`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email, password, returnSecureToken: true }),
      });
    } catch (_) {
      throw new Error('Server autentikasi belum bisa dihubungi. Coba lagi.');
    }
    const result = await response.json();
    if (!response.ok) {
      throw new Error(GENERIC_LOGIN_ERROR);
    }
    return { idToken: result.idToken, email: result.email || email };
  }

  async function createAdminLoginTicket(idToken) {
    let response;
    try {
      response = await fetch('/api/admin/login-ticket', {
        method: 'POST',
        headers: { 'Accept': 'application/json', 'Content-Type': 'application/json', 'Authorization': `Bearer ${idToken}` },
        body: JSON.stringify({}),
      });
    } catch (_) {
      throw new Error('Server API belum bisa dihubungi. Coba lagi.');
    }
    let payload;
    try { payload = await response.json(); } catch (_) { throw new Error(GENERIC_LOGIN_ERROR); }
    if (!response.ok || !payload?.data?.ticket) {
      if (response.status === 401 || response.status === 403) throw new Error(GENERIC_LOGIN_ERROR);
      throw new Error(payload?.error?.message || 'Login belum bisa diproses. Coba lagi.');
    }
    return payload.data.ticket;
  }

  async function refreshSession() {
    if (!state.session?.refreshToken) throw new Error('Sesi login berakhir. Masuk kembali.');
    const response = await fetch(`https://securetoken.googleapis.com/v1/token?key=${encodeURIComponent(FIREBASE_API_KEY)}`, {
      method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'refresh_token', refresh_token: state.session.refreshToken }),
    });
    const result = await response.json();
    if (!response.ok) throw new Error('Sesi login berakhir. Masuk kembali.');
    saveSession({ ...state.session, idToken: result.id_token, refreshToken: result.refresh_token, expiresAt: Date.now() + Number(result.expires_in || 3600) * 1000 });
  }

  async function apiRequest(path, options = {}, retry = true) {
    if (!state.session?.adminSession && !state.session?.idToken) {
      throw new Error(GENERIC_LOGIN_ERROR);
    }
    if (!state.session.adminSession && Date.now() > state.session.expiresAt - 60000) await refreshSession();
    const headers = new Headers(options.headers || {});
    headers.set('Accept', 'application/json');
    if (state.session.adminSession) {
      headers.set('X-Admin-Session', state.session.adminSession);
    } else {
      headers.set('Authorization', `Bearer ${state.session.idToken}`);
    }
    if (options.body && !headers.has('Content-Type')) headers.set('Content-Type', 'application/json');
    let response;
    try {
      response = await fetch(path, { ...options, headers });
    } catch (_) {
      throw new Error('Server API belum bisa dihubungi. Pastikan PHP API sedang berjalan.');
    }
    if (response.status === 401 && retry && !state.session.adminSession) {
      await refreshSession();
      return apiRequest(path, options, false);
    }
    let payload;
    try { payload = await response.json(); } catch (_) { throw new Error('Respons server tidak terbaca.'); }
    if (!response.ok) {
      if (response.status === 401 || response.status === 403) {
        clearSession();
        showLogin(GENERIC_LOGIN_ERROR);
        throw new Error(GENERIC_LOGIN_ERROR);
      }
      throw new Error(payload?.error?.message || `Permintaan gagal (${response.status}).`);
    }
    return payload.data;
  }

  async function verifyAdmin() {
    if (!state.session?.adminSession) {
      const account = await apiRequest('/api/me');
      if (account?.role !== 'admin') {
        clearSession();
        throw new Error(GENERIC_LOGIN_ERROR);
      }
    }
    await loadDashboard();
    if (!state.session) throw new Error(GENERIC_LOGIN_ERROR);
    showApp();
  }

  async function loadDashboard() {
    setLoading(true);
    try {
      state.data = await apiRequest('/api/admin/dashboard');
      renderDashboard();
      renderWorks();
      renderBooths();
      document.getElementById('dashboard-error').hidden = true;
    } catch (error) {
      const message = error.message || 'Data admin gagal dimuat.';
      const errorBox = document.getElementById('dashboard-error');
      errorBox.textContent = message;
      errorBox.hidden = false;
      const worksMessage = document.getElementById('works-message');
      worksMessage.textContent = message;
      worksMessage.className = 'notice error-notice';
      worksMessage.hidden = false;
      if (!state.data) {
        document.getElementById('dashboard-booths-caption').textContent = 'Data booth belum dapat dimuat.';
        document.getElementById('dashboard-booths').innerHTML = '<div class="empty-state">Periksa koneksi database dan konfigurasi API, lalu muat ulang data.</div>';
        document.getElementById('recent-works').innerHTML = '<div class="empty-state">Data karya belum dapat dimuat.</div>';
        document.getElementById('works-list').innerHTML = '<div class="empty-state">Daftar karya belum dapat dimuat.</div>';
      }
      if (message.includes('Masuk kembali') || message.includes('Sesi login')) showLogin(message);
    } finally {
      setLoading(false);
    }
  }

  function setLoading(isLoading) {
    state.busy = isLoading;
    document.getElementById('refresh-button').disabled = isLoading;
    if (isLoading && !state.data) {
      document.getElementById('dashboard-booths-caption').textContent = 'Memuat data booth…';
      document.getElementById('dashboard-booths').innerHTML = '<div class="loading">Memuat kapasitas booth…</div>';
      document.getElementById('works-list').innerHTML = '<div class="loading">Memuat daftar karya…</div>';
    }
  }

  function formatDate(value) {
    if (!value) return 'Tanggal belum tersedia';
    const date = new Date(String(value).replace(' ', 'T'));
    return Number.isNaN(date.getTime()) ? String(value) : new Intl.DateTimeFormat('id-ID', { dateStyle: 'medium', timeStyle: 'short' }).format(date);
  }

  function getBooth(boothKey) {
    return state.data?.booths?.find((booth) => booth.key === boothKey);
  }

  function getMatchingBooths(program) {
    const normalize = (value) => String(value || '').toLowerCase().replace(/\s+/g, ' ').trim();
    const aliases = ['teknologi rekayasa perangkat lunak', 'teknik rekayasa perangkat lunak', 'trpl'];
    return (state.data?.booths || []).filter((booth) => {
      const target = normalize(booth.study_program);
      const actual = normalize(program);
      return target === actual || (aliases.includes(target) && aliases.includes(actual));
    });
  }

  function canonicalStudyProgram(program) {
    const normalize = (value) => String(value || '').toLowerCase().replace(/\s+/g, ' ').trim();
    const value = normalize(program);
    if (['teknologi rekayasa perangkat lunak', 'teknik rekayasa perangkat lunak', 'trpl'].includes(value)) {
      return 'Teknologi Rekayasa Perangkat Lunak';
    }
    return (state.data?.study_programs || []).find((item) => normalize(item.name) === value)?.name || String(program || '').trim();
  }

  function renderDashboard() {
    const data = state.data;
    if (!data) return;
    const metrics = data.metrics || {};
    document.getElementById('stat-total').textContent = metrics.total ?? 0;
    document.getElementById('stat-pending').textContent = metrics.pending ?? 0;
    document.getElementById('stat-approved').textContent = metrics.approved ?? 0;
    const boothCapacity = Number(metrics.booth_capacity || 0);
    document.getElementById('stat-booths').textContent = `${metrics.booth_occupied ?? 0}/${boothCapacity}`;
    document.getElementById('stat-booths-caption').textContent = boothCapacity ? `Terpakai dari ${boothCapacity} slot` : 'Belum ada booth dibuat';
    const pendingCount = metrics.pending ?? 0;
    const pendingIndicator = document.getElementById('pending-nav-count');
    pendingIndicator.hidden = pendingCount < 1;
    pendingIndicator.title = pendingCount > 0 ? `${pendingCount} karya menunggu ditinjau` : '';
    document.getElementById('pending-tab-count').textContent = pendingCount;
    const email = data.admin?.email || state.session?.email || '';
    renderAdminIdentity(email);
    const boothCount = (data.booths || []).length;
    document.getElementById('dashboard-booths-caption').textContent = boothCount
      ? 'Pilih program studi untuk melihat dan mengelola ruang booth.'
      : 'Saat ini belum ada booth. Pilih program studi untuk membuat booth pertama.';
    document.getElementById('dashboard-booths').innerHTML = (data.study_programs || []).map((program) => programCard(program)).join('') || '<div class="empty-state">Program studi belum tersedia.</div>';
    const recent = (data.works || []).slice(0, 5);
    document.getElementById('recent-works').innerHTML = recent.length ? recent.map((work) => `<div class="recent-item"><div class="recent-main"><strong>${escapeHtml(work.title)}</strong><small>${escapeHtml(work.study_program || 'Program studi belum diisi')} · ${escapeHtml(formatDate(work.created_at))}</small></div>${statusBadge(work.status)}</div>`).join('') : '<div class="empty-state">Belum ada karya di dalam sistem.</div>';
  }

  function renderAdminIdentity(email) {
    const emailElement = document.getElementById('admin-email-side');
    const toggle = document.getElementById('admin-email-toggle');
    document.getElementById('admin-name-side').textContent = 'Admin';
    document.getElementById('admin-avatar').textContent = 'A';
    emailElement.textContent = String(email || '').trim();
    state.emailVisible = false;
    emailElement.hidden = true;
    toggle.hidden = !emailElement.textContent;
    toggle.dataset.visible = 'false';
    toggle.setAttribute('aria-pressed', 'false');
    toggle.setAttribute('aria-label', 'Tampilkan email admin');
    toggle.title = 'Tampilkan email admin';
  }

  function statusBadge(status) {
    const value = String(status || 'unknown').toLowerCase();
    const approved = value === 'approved';
    const pending = ['pending', 'submitted', 'waiting', 'in_review', 'menunggu'].some((word) => value.includes(word));
    const label = approved ? 'DISETUJUI' : pending ? 'PERLU DITINJAU' : value.replace(/[_-]/g, ' ').toUpperCase();
    return `<span class="status-pill ${approved ? 'approved' : pending ? '' : 'other'}">${escapeHtml(label)}</span>`;
  }

  function programCard(program) {
    const occupied = Number(program.occupied || 0);
    const capacity = Number(program.capacity || 0);
    const boothCount = Number(program.booth_count || 0);
    const percent = Math.min(100, capacity ? (occupied / capacity) * 100 : 0);
    const capacityMarkup = capacity
      ? `<div class="program-occupancy"><strong>${occupied}</strong><span> / ${capacity} slot terpakai</span></div><div class="progress"><span class="${occupied >= capacity ? 'full' : ''}" style="width:${percent}%"></span></div>`
      : '<p class="program-empty">Belum ada booth saat ini. Klik untuk membuat booth pertama.</p>';
    const footnote = capacity ? `${Math.max(0, capacity - occupied)} slot tersedia` : 'Buka untuk membuat booth pertama';
    return `<button class="program-card" type="button" data-program="${escapeHtml(program.name)}" aria-label="Kelola booth ${escapeHtml(program.name)}"><span class="program-card-head"><strong>${escapeHtml(program.name)}</strong><span class="program-room-count">${boothCount} booth</span></span>${capacityMarkup}<span class="program-card-foot"><span>${footnote}</span><span class="program-arrow" aria-hidden="true">→</span></span></button>`;
  }

  function renderBooths() {
    const list = document.getElementById('booths-list');
    const programs = state.data?.study_programs || [];
    list.classList.toggle('booth-detail-view', Boolean(state.selectedProgram));
    if (!state.selectedProgram) {
      list.innerHTML = programs.map((program) => programCard(program)).join('') || '<div class="empty-state">Program studi belum tersedia.</div>';
      return;
    }

    const program = programs.find((item) => item.name === state.selectedProgram);
    if (!program) {
      state.selectedProgram = null;
      list.classList.remove('booth-detail-view');
      list.innerHTML = programs.map((item) => programCard(item)).join('');
      return;
    }

    const rooms = program.rooms || [];
    const roomCards = rooms.map((room) => {
      const occupied = Number(room.occupied || 0);
      const capacity = Number(room.capacity || 16);
      const percent = Math.min(100, capacity ? occupied / capacity * 100 : 0);
      const assignedWorks = (state.data.works || []).filter((work) => work.booth_key === room.key);
      const workList = assignedWorks.length
        ? assignedWorks.map((work) => `<li title="${escapeHtml(work.title)}">${escapeHtml(work.title)} <small>${escapeHtml(String(work.status || '').toLowerCase() === 'approved' ? 'Disetujui' : 'Menunggu tinjauan')}</small></li>`).join('')
        : '<li>Belum ada karya ditempatkan</li>';
      return `<article class="booth-card room-card"><div class="booth-top"><h3>Ruang ${room.room_number}</h3><span class="booth-index">${occupied >= capacity ? 'Penuh' : `${capacity - occupied} slot`}</span></div><div class="slot-count">${occupied}<span> / ${capacity} slot</span></div><div class="progress"><span class="${occupied >= capacity ? 'full' : ''}" style="width:${percent}%"></span></div><div class="booth-meta"><span>${occupied >= capacity ? 'Kapasitas penuh' : `${capacity - occupied} slot tersedia`}</span><span>${Math.round(percent)}%</span></div><ul class="booth-works">${workList}</ul><div class="room-actions"><button class="button delete-booth" type="button" data-booth-action="delete" data-booth-key="${escapeHtml(room.key)}">Hapus booth</button></div></article>`;
    }).join('');
    const occupancyLabel = program.capacity ? `${program.occupied}/${program.capacity} slot terpakai` : 'Belum ada booth';
    list.innerHTML = `<div class="booth-detail-heading"><div><button class="back-link" type="button" data-booth-action="back">← Semua program studi</button><h2>${escapeHtml(program.name)}</h2><p>${rooms.length} booth · ${occupancyLabel}</p></div><button class="button primary" type="button" data-booth-action="create">+ Tambah Booth</button></div>${roomCards ? `<div class="room-grid">${roomCards}</div>` : '<div class="empty-state room-empty"><strong>Belum ada booth untuk program ini</strong><span>Tambahkan booth agar karya dapat ditempatkan dan disetujui.</span></div>'}`;
  }

  function openCreateBoothConfirmation(programName) {
    if (!programName) return showToast('Program studi booth belum dipilih.', true);
    state.pendingBoothAction = { type: 'create', programName };
    document.getElementById('booth-confirm-title').textContent = 'Tambah booth baru?';
    document.getElementById('booth-confirm-message').textContent = `Apakah Anda yakin ingin menambahkan booth untuk ${programName}? Setiap booth menampung maksimal 16 karya.`;
    const warning = document.getElementById('booth-confirm-warning');
    warning.hidden = true;
    warning.textContent = '';
    const confirmButton = document.getElementById('confirm-booth-action');
    confirmButton.disabled = false;
    confirmButton.textContent = 'Ya, tambah booth';
    document.getElementById('booth-confirm-dialog').showModal();
  }

  function openDeleteBoothConfirmation(boothKey) {
    const room = state.data?.booths?.find((item) => item.key === boothKey);
    if (!room) return showToast('Booth tidak ditemukan. Muat ulang data booth.', true);
    const occupied = Number(room.occupied || 0);
    state.pendingBoothAction = { type: 'delete', boothKey, blocked: occupied > 0 };
    document.getElementById('booth-confirm-title').textContent = `Hapus Ruang ${room.room_number}?`;
    document.getElementById('booth-confirm-message').textContent = occupied > 0
      ? `Ruang ${room.room_number} dari ${room.study_program} masih berisi ${occupied} karya.`
      : `Apakah Anda yakin ingin menghapus Ruang ${room.room_number} dari ${room.study_program}?`;
    const warning = document.getElementById('booth-confirm-warning');
    warning.textContent = occupied > 0
      ? 'Booth yang masih berisi karya tidak dapat dihapus. Hapus karya yang menempatinya terlebih dahulu dari menu Kelola Karya.'
      : 'Booth yang dihapus tidak dapat dipulihkan. Karya tidak akan ikut terhapus.';
    warning.hidden = false;
    const confirmButton = document.getElementById('confirm-booth-action');
    confirmButton.disabled = occupied > 0;
    confirmButton.textContent = occupied > 0 ? 'Booth masih terpakai' : 'Ya, hapus booth';
    document.getElementById('booth-confirm-dialog').showModal();
  }

  function posterMarkup(work) {
    const path = String(work.poster_path || '').trim();
    if (!path) return '<div class="work-poster poster-placeholder">Belum ada poster</div>';
    const source = /^https?:\/\//i.test(path) ? path : `/api/media?path=${encodeURIComponent(path.replace(/^\//, ''))}`;
    return `<img class="work-poster" src="${escapeHtml(source)}" alt="Poster ${escapeHtml(work.title)}" loading="lazy" onerror="this.outerHTML='<div class=&quot;work-poster poster-placeholder&quot;>Poster tidak tersedia</div>'" />`;
  }

  function isPending(work) {
    return String(work.status || '').toLowerCase() !== 'approved';
  }

  function workCard(work) {
    const booth = getBooth(work.booth_key);
    const workProgram = String(work.study_program || '').trim();
    const matchedBooths = getMatchingBooths(workProgram);
    const alreadyApproved = String(work.status || '').toLowerCase() === 'approved';
    const availableBooths = matchedBooths.filter((room) => Number(room.occupied) < Number(room.capacity) || room.key === work.booth_key);
    const selectedBooth = availableBooths.find((room) => room.key === work.booth_key);
    const options = `<option value="" disabled ${selectedBooth ? '' : 'selected'}>Pilih booth</option>${matchedBooths.map((room) => {
      const roomFull = Number(room.occupied) >= Number(room.capacity) && room.key !== work.booth_key;
      const label = `Ruang ${room.room_number} · ${room.occupied}/${room.capacity}${roomFull ? ' · Penuh' : ''}`;
      return `<option value="${escapeHtml(room.key)}" ${selectedBooth?.key === room.key ? 'selected' : ''} ${roomFull ? 'disabled' : ''}>${escapeHtml(label)}</option>`;
    }).join('')}`;
    const hasNoRoom = matchedBooths.length === 0;
    const allRoomsFull = matchedBooths.length > 0 && availableBooths.length === 0;
    const disabledApproval = availableBooths.length === 0;
    const boothManageButton = workProgram && (hasNoRoom || allRoomsFull)
      ? `<button class="button secondary" data-action="open-booths" data-program="${escapeHtml(canonicalStudyProgram(workProgram))}">${hasNoRoom ? 'Buat booth' : 'Tambah booth'}</button>`
      : '';
    const action = !alreadyApproved
      ? `<div class="work-actions">${availableBooths.length ? `<select data-booth-for="${escapeHtml(work.id)}" aria-label="Pilih ruang booth untuk ${escapeHtml(work.title)}">${options}</select>` : ''}<button class="button approve" data-action="approve" data-id="${escapeHtml(work.id)}" ${disabledApproval ? 'disabled' : ''}>Setujui & tempatkan</button>${boothManageButton}<button class="button delete-work" data-action="delete" data-id="${escapeHtml(work.id)}">Hapus</button></div>${!workProgram ? '<p class="form-error">Program studi karya belum diisi. Periksa data karya sebelum menyetujui.</p>' : hasNoRoom ? '<p class="form-error">Belum ada booth untuk program studi ini. Buat booth sebelum menyetujui karya.</p>' : allRoomsFull ? '<p class="form-error">Semua booth program studi ini penuh. Tambahkan booth baru sebelum menyetujui karya.</p>' : ''}`
      : `<div class="work-actions"><span class="work-meta"><span>Booth: ${escapeHtml(booth?.study_program || 'Belum ditempatkan')}${booth ? ` · Ruang ${booth.room_number}` : ''}</span></span><button class="button delete-work" data-action="delete" data-id="${escapeHtml(work.id)}">Hapus Karya</button></div>`;
    const tags = (work.tags || []).slice(0, 8).map((tag) => `<span>${escapeHtml(tag)}</span>`).join('');
    return `<article class="work-card" data-work-id="${escapeHtml(work.id)}">${posterMarkup(work)}<div class="work-body"><div class="work-head"><h3>${escapeHtml(work.title)}</h3>${statusBadge(work.status)}</div><p class="work-description">${escapeHtml(work.description || 'Belum ada deskripsi karya.')}</p><div class="work-meta"><span>${escapeHtml(work.study_program || 'Program studi belum diisi')}</span><span>${escapeHtml(work.category || 'Lainnya')}</span><span>${escapeHtml(work.owner_name || 'Pengguna')}${work.owner_email ? ` · ${escapeHtml(work.owner_email)}` : ''}</span><span>${escapeHtml(formatDate(work.created_at))}</span></div>${tags ? `<div class="work-tags">${tags}</div>` : ''}${action}</div></article>`;
  }

  function renderWorks() {
    if (!state.data) return;
    const query = state.search.toLowerCase().trim();
    const filtered = (state.data.works || []).filter((work) => {
      const statusMatches = state.filter === 'all' || (state.filter === 'approved' ? String(work.status).toLowerCase() === 'approved' : isPending(work));
      const text = `${work.title} ${work.study_program} ${work.owner_name} ${work.owner_email}`.toLowerCase();
      return statusMatches && (!query || text.includes(query));
    });
    document.getElementById('works-list').innerHTML = filtered.length ? filtered.map(workCard).join('') : '<div class="empty-state">Tidak ada karya yang cocok dengan pilihan ini.</div>';
  }

  function navigate(view) {
    state.page = view;
    document.querySelectorAll('.page').forEach((page) => page.classList.toggle('active-page', page.id === `${view}-page`));
    document.querySelectorAll('.nav-item').forEach((button) => button.classList.toggle('active', button.dataset.view === view));
    document.getElementById('page-crumb').textContent = view === 'works' ? 'Kelola Karya' : view === 'booths' ? 'Kelola Booth' : 'Dashboard';
    if (view === 'works') renderWorks();
    if (view === 'booths') renderBooths();
  }

  async function createBooth(programName) {
    if (!programName) return showToast('Program studi booth belum dipilih.', true);
    try {
      const booth = await apiRequest('/api/admin/booths', {
        method: 'POST',
        body: JSON.stringify({ study_program: programName }),
      });
      state.selectedProgram = programName;
      showToast(`Booth Ruang ${booth.room_number} berhasil dibuat.`);
      await loadDashboard();
      navigate('booths');
    } catch (error) {
      showToast(error.message || 'Booth gagal dibuat.', true);
    }
  }

  async function deleteBooth(boothKey) {
    try {
      await apiRequest(`/api/admin/booths/${encodeURIComponent(boothKey)}`, { method: 'DELETE' });
      showToast('Booth berhasil dihapus. Karya tidak ikut terhapus.');
      await loadDashboard();
      navigate('booths');
    } catch (error) {
      showToast(error.message || 'Booth gagal dihapus.', true);
    }
  }

  async function approveWork(workId) {
    const selector = document.querySelector(`[data-booth-for="${CSS.escape(workId)}"]`);
    const boothKey = selector?.value;
    if (!boothKey) return showToast('Pilih booth yang sesuai dulu.', true);
    try {
      await apiRequest(`/api/admin/works/${encodeURIComponent(workId)}/approve`, { method: 'POST', body: JSON.stringify({ booth_key: boothKey }) });
      showToast('Karya disetujui dan berhasil ditempatkan ke booth.');
      await loadDashboard();
    } catch (error) { showToast(error.message, true); }
  }

  function openDeleteDialog(workId) {
    state.deletingId = workId;
    document.getElementById('delete-reason').value = '';
    deleteDialog.showModal();
  }

  async function deleteWork(reason) {
    if (!state.deletingId) return;
    const button = document.getElementById('confirm-delete');
    button.disabled = true;
    button.textContent = 'Menghapus…';
    try {
      await apiRequest(`/api/works/${encodeURIComponent(state.deletingId)}`, { method: 'DELETE', body: JSON.stringify({ reason }) });
      deleteDialog.close();
      state.deletingId = null;
      showToast('Karya dihapus dan slot booth sudah tersedia kembali.');
      await loadDashboard();
    } catch (error) { showToast(error.message, true); }
    finally { button.disabled = false; button.textContent = 'Hapus Karya'; }
  }

  async function redeemAdminTicket(ticket, fallbackEmail = '') {
    const response = await fetch('/api/admin/redeem-ticket', {
      method: 'POST',
      headers: { 'Accept': 'application/json', 'Content-Type': 'application/json' },
      body: JSON.stringify({ ticket }),
    });
    let payload;
    try { payload = await response.json(); } catch (_) { throw new Error(GENERIC_LOGIN_ERROR); }
    const data = payload?.data;
    if (!response.ok || !data?.session_token) throw new Error(GENERIC_LOGIN_ERROR);
    saveSession({
      adminSession: data.session_token,
      expiresAt: Date.now() + Number(data.expires_in || 28800) * 1000,
      email: data.admin?.email || fallbackEmail,
    });
    await verifyAdmin();
  }

  async function endSession() {
    if (state.session?.adminSession) {
      try {
        await fetch('/api/admin/logout', {
          method: 'POST',
          headers: { 'X-Admin-Session': state.session.adminSession },
        });
      } catch (_) {
        // The local session is cleared even if the server cannot be reached.
      }
    }
    clearSession();
    showLogin();
  }

  loginForm.addEventListener('submit', async (event) => {
    event.preventDefault();
    const submitButton = loginForm.querySelector('button[type="submit"]');
    submitButton.disabled = true;
    submitButton.textContent = 'Memeriksa akun…';
    loginError.textContent = '';
    try {
      const form = new FormData(loginForm);
      const credentials = await signIn(
        String(form.get('email') || '').trim(),
        String(form.get('password') || ''),
      );
      const ticket = await createAdminLoginTicket(credentials.idToken);
      await redeemAdminTicket(ticket, credentials.email);
    } catch (error) {
      clearSession();
      showLogin(error.message || 'Login gagal. Periksa koneksi lalu coba lagi.');
    } finally {
      submitButton.disabled = false;
      submitButton.textContent = 'Masuk sebagai Admin';
    }
  });

  document.getElementById('logout-button').addEventListener('click', endSession);
  document.getElementById('booth-confirm-form').addEventListener('submit', (event) => {
    event.preventDefault();
    const action = state.pendingBoothAction;
    if (!action || (action.type === 'delete' && action.blocked)) return;
    document.getElementById('booth-confirm-dialog').close();
    state.pendingBoothAction = null;
    if (action.type === 'create') createBooth(action.programName);
    if (action.type === 'delete') deleteBooth(action.boothKey);
  });
  document.getElementById('cancel-booth-confirm').addEventListener('click', () => {
    state.pendingBoothAction = null;
    document.getElementById('booth-confirm-dialog').close();
  });
  document.getElementById('booth-confirm-dialog').addEventListener('close', () => {
    state.pendingBoothAction = null;
  });
  document.getElementById('admin-email-toggle').addEventListener('click', () => {
    const emailElement = document.getElementById('admin-email-side');
    if (!emailElement.textContent) return;
    state.emailVisible = !state.emailVisible;
    emailElement.hidden = !state.emailVisible;
    const toggle = document.getElementById('admin-email-toggle');
    toggle.dataset.visible = String(state.emailVisible);
    toggle.setAttribute('aria-pressed', String(state.emailVisible));
    toggle.setAttribute('aria-label', state.emailVisible ? 'Sembunyikan email admin' : 'Tampilkan email admin');
    toggle.title = state.emailVisible ? 'Sembunyikan email admin' : 'Tampilkan email admin';
  });
  document.getElementById('refresh-button').addEventListener('click', () => loadDashboard());
  document.getElementById('work-search').addEventListener('input', (event) => { state.search = event.target.value; renderWorks(); });
  document.querySelectorAll('.nav-item').forEach((button) => button.addEventListener('click', () => {
    if (button.dataset.view === 'booths') state.selectedProgram = null;
    navigate(button.dataset.view);
  }));
  document.querySelectorAll('[data-go]').forEach((button) => button.addEventListener('click', () => {
    if (button.dataset.go === 'booths') state.selectedProgram = null;
    navigate(button.dataset.go);
  }));
  document.getElementById('dashboard-booths').addEventListener('click', (event) => {
    const card = event.target.closest('[data-program]');
    if (!card) return;
    state.selectedProgram = card.dataset.program;
    navigate('booths');
  });
  document.getElementById('booths-list').addEventListener('click', (event) => {
    const card = event.target.closest('[data-program]');
    if (card) {
      state.selectedProgram = card.dataset.program;
      renderBooths();
      return;
    }
    const actionButton = event.target.closest('[data-booth-action]');
    const action = actionButton?.dataset.boothAction;
    if (action === 'back') {
      state.selectedProgram = null;
      renderBooths();
    } else if (action === 'create') {
      openCreateBoothConfirmation(state.selectedProgram);
    } else if (action === 'delete') {
      openDeleteBoothConfirmation(actionButton.dataset.boothKey);
    }
  });
  document.querySelectorAll('.filter-tab').forEach((button) => button.addEventListener('click', () => {
    state.filter = button.dataset.filter;
    document.querySelectorAll('.filter-tab').forEach((tab) => tab.classList.toggle('active', tab === button));
    renderWorks();
  }));
  document.getElementById('works-list').addEventListener('click', (event) => {
    const button = event.target.closest('[data-action]');
    if (!button || button.disabled) return;
    if (button.dataset.action === 'approve') approveWork(button.dataset.id);
    if (button.dataset.action === 'delete') openDeleteDialog(button.dataset.id);
    if (button.dataset.action === 'open-booths') {
      state.selectedProgram = canonicalStudyProgram(button.dataset.program);
      navigate('booths');
    }
  });
  document.getElementById('cancel-delete').addEventListener('click', () => deleteDialog.close());
  deleteForm.addEventListener('submit', (event) => {
    event.preventDefault();
    const reason = document.getElementById('delete-reason').value.trim();
    if (!reason) return showToast('Alasan penghapusan wajib diisi.', true);
    deleteWork(reason);
  });

  state.session = readSession();
  const handoffTicket = new URLSearchParams(window.location.hash.slice(1)).get('ticket');
  if (handoffTicket) {
    window.history.replaceState(null, '', `${window.location.pathname}${window.location.search}`);
    state.session = null;
    sessionStorage.removeItem(SESSION_KEY);
    const submitButton = loginForm.querySelector('button[type="submit"]');
    submitButton.disabled = true;
    submitButton.textContent = 'Mengamankan sesi admin…';
    redeemAdminTicket(handoffTicket).catch((error) => {
      clearSession();
      showLogin(error.message || GENERIC_LOGIN_ERROR);
    }).finally(() => {
      submitButton.disabled = false;
      submitButton.textContent = 'Masuk sebagai Admin';
    });
  } else if (state.session?.adminSession || (state.session?.idToken && state.session?.refreshToken)) {
    verifyAdmin().catch((error) => { clearSession(); showLogin(error.message || GENERIC_LOGIN_ERROR); });
  }
})();
