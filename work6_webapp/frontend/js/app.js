'use strict';

async function api(path, opts = {}) {
  const res = await fetch(path, {
    credentials: 'same-origin',
    headers: { 'Content-Type': 'application/json' },
    ...opts,
  });
  if (res.status === 401 && !location.pathname.endsWith('login.html')) {
    location.href = 'login.html';
    throw new Error('не авторизован');
  }
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || 'HTTP ' + res.status);
  return data;
}

function qs(name) {
  return new URLSearchParams(location.search).get(name);
}

function fmtDate(s) {
  if (!s) return '—';
  const p = String(s).split('-');
  return p.length === 3 ? p[2] + '.' + p[1] + '.' + p[0] : String(s);
}

function fmtMoney(v) {
  if (v === null || v === undefined || v === '') return '—';
  return Number(v).toLocaleString('ru-RU', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}

function fmtBool(v) {
  return v ? 'true' : 'false';
}

const ROLE_LABELS = { admin: 'Администратор', doctor: 'Врач', patient: 'Пациент', guest: 'Гость' };

const canAdd = (role) => role === 'admin';
const canEdit = (role) => role === 'admin';
const canDelete = (role, entity) => role === 'admin' || (role === 'doctor' && entity === 'patients');
const canSetPassport = (role) => role === 'admin' || role === 'doctor';
const canViewPassport = (role) => role === 'admin';
const canRestore = (role) => role === 'admin';

function doctorLabel(d) {
  const f = (d.first_name || '').trim();
  const m = (d.middle_name || '').trim();
  const initials = (f ? f[0] + '.' : '') + (m ? m[0] + '.' : '');
  return d.last_name + (initials ? ' ' + initials : '');
}

const ENTITIES = {
  departments: {
    title: 'Отделения',
    singular: 'Отделение',
    accusative: 'отделение',
    columns: [
      { key: 'id', label: 'ID' },
      { key: 'name', label: 'Наименование' },
    ],
    fields: [
      { key: 'name', label: 'Наименование', type: 'text', required: true, placeholder: 'Например: Кардиология' },
    ],
  },
  doctors: {
    title: 'Врачи',
    singular: 'Врач',
    accusative: 'врача',
    columns: [
      { key: 'id', label: 'ID' },
      { key: 'last_name', label: 'Фамилия' },
      { key: 'first_name', label: 'Имя' },
      { key: 'middle_name', label: 'Отчество' },
      { key: 'spec_id', label: 'Специальность', type: 'ref', ref: 'specializations' },
      { key: 'department_id', label: 'Отделение', type: 'ref', ref: 'departments' },
      { key: 'phone', label: 'Телефон' },
      { key: 'email', label: 'Электронная почта' },
      { key: 'hire_date', label: 'Дата приёма на работу', type: 'date' },
      { key: 'salary', label: 'Зарплата', type: 'money' },
    ],
    fields: [
      { key: 'first_name', label: 'Имя', type: 'text', required: true },
      { key: 'last_name', label: 'Фамилия', type: 'text', required: true },
      { key: 'middle_name', label: 'Отчество', type: 'text' },
      { key: 'spec_id', label: 'Специальность', type: 'select', ref: 'specializations' },
      { key: 'department_id', label: 'Отделение', type: 'select', ref: 'departments' },
      { key: 'phone', label: 'Телефон', type: 'text', placeholder: '+79161234567' },
      { key: 'email', label: 'Электронная почта', type: 'email', placeholder: 'name@example.ru' },
      { key: 'hire_date', label: 'Дата приёма на работу', type: 'date' },
      { key: 'salary', label: 'Зарплата', type: 'number', step: '0.01', min: '0' },
    ],
  },
  patients: {
    title: 'Пациенты',
    singular: 'Пациент',
    accusative: 'пациента',
    columns: [
      { key: 'id', label: 'ID' },
      { key: 'last_name', label: 'Фамилия' },
      { key: 'first_name', label: 'Имя' },
      { key: 'middle_name', label: 'Отчество' },
      { key: 'birth_date', label: 'Дата рождения', type: 'date' },
      { key: 'phone', label: 'Телефон' },
      { key: 'email', label: 'Электронная почта' },
      { key: 'insurance', label: 'Полис ОМС/ДМС' },
      { key: 'doctor_id', label: 'Лечащий врач', type: 'ref', ref: 'doctors' },
    ],
    fields: [
      { key: 'first_name', label: 'Имя', type: 'text', required: true },
      { key: 'last_name', label: 'Фамилия', type: 'text', required: true },
      { key: 'middle_name', label: 'Отчество', type: 'text' },
      { key: 'birth_date', label: 'Дата рождения', type: 'date', required: true },
      { key: 'phone', label: 'Телефон', type: 'text', placeholder: '+79161234567' },
      { key: 'email', label: 'Электронная почта', type: 'email', placeholder: 'name@example.ru' },
      { key: 'insurance', label: 'Полис ОМС/ДМС', type: 'text', placeholder: 'Например: OMS-001234' },
      { key: 'doctor_id', label: 'Лечащий врач', type: 'select', ref: 'doctors' },
    ],
  },
};

function renderHeader(me) {
  const usernameEl = document.getElementById('user-username');
  const roleEl = document.getElementById('user-role');
  const logoutBtn = document.getElementById('logout-btn');
  if (usernameEl) usernameEl.textContent = me.username;
  if (roleEl) {
    roleEl.textContent = ROLE_LABELS[me.role] || me.role;
    roleEl.classList.add('role-' + me.role);
  }
  if (logoutBtn) {
    logoutBtn.addEventListener('click', async () => {
      try {
        await api('/api/logout', { method: 'POST' });
      } catch {
        /* выход идемпотентен */
      }
      location.href = 'login.html';
    });
  }
}

async function initHeader() {
  const me = await api('/api/me');
  window.__me = me;
  renderHeader(me);
  return me;
}

async function loadRefs() {
  const [departments, doctors, specializations] = await Promise.all([
    api('/api/departments'),
    api('/api/doctors'),
    api('/api/specializations'),
  ]);
  return { departments, doctors, specializations };
}

function makeRefMaps(refs) {
  return {
    departments: Object.fromEntries((refs.departments || []).map((d) => [d.id, d.name])),
    specializations: Object.fromEntries((refs.specializations || []).map((s) => [s.id, s.name])),
    doctors: Object.fromEntries((refs.doctors || []).map((d) => [d.id, doctorLabel(d)])),
  };
}

function fillSelect(select, items, labelFn) {
  select.innerHTML = '';
  const none = document.createElement('option');
  none.value = '';
  none.textContent = '— не выбран —';
  select.appendChild(none);
  (items || []).forEach((it) => {
    const opt = document.createElement('option');
    opt.value = it.id;
    opt.textContent = labelFn(it);
    select.appendChild(opt);
  });
}

function cellText(col, row, maps) {
  const v = row[col.key];
  if (v === null || v === undefined || v === '') return '—';
  if (col.type === 'date') return fmtDate(v);
  if (col.type === 'money') return fmtMoney(v);
  if (col.type === 'bool') return fmtBool(v);
  if (col.type === 'ref') {
    const label = maps && maps[col.ref] ? maps[col.ref][v] : undefined;
    return label !== undefined ? label : '#' + v;
  }
  return String(v);
}

function renderTable(table, entity, rows, me, maps) {
  const meta = ENTITIES[entity];
  const columns = meta.columns.slice();
  if (entity === 'patients' && canViewPassport(me.role)) {
    columns.push({ key: 'passport_plain', label: 'Паспорт' });
  }
  if (me.showInactive) columns.push({ key: 'active', label: 'Активен', type: 'bool' });
  if (entity === 'patients') columns.push({ key: '__diags', label: 'Диагнозы' });
  if (canEdit(me.role) || canDelete(me.role, entity)) {
    columns.push({ key: '__actions', label: 'Действия' });
  }

  table.innerHTML = '';

  const thead = document.createElement('thead');
  const headRow = document.createElement('tr');
  columns.forEach((c) => {
    const th = document.createElement('th');
    th.textContent = c.label;
    headRow.appendChild(th);
  });
  thead.appendChild(headRow);
  table.appendChild(thead);

  const tbody = document.createElement('tbody');
  if (!rows.length) {
    const tr = document.createElement('tr');
    const td = document.createElement('td');
    td.colSpan = columns.length;
    td.className = 'empty';
    td.textContent = 'Записи не найдены';
    tr.appendChild(td);
    tbody.appendChild(tr);
  }
  rows.forEach((row) => {
    const tr = document.createElement('tr');
    if (row.active === false) tr.className = 'inactive';
    columns.forEach((c) => {
      const td = document.createElement('td');
      if (c.key === '__actions') {
        td.className = 'actions';
        if (canEdit(me.role)) {
          const a = document.createElement('a');
          a.className = 'btn btn-sm btn-edit';
          a.href = 'edit.html?entity=' + entity + '&id=' + row.id;
          a.textContent = 'Редактировать';
          td.appendChild(a);
        }
        if (canDelete(me.role, entity)) {
          const a = document.createElement('a');
          a.className = 'btn btn-sm btn-delete';
          a.href = 'delete.html?entity=' + entity + '&id=' + row.id;
          a.textContent = 'Удалить';
          td.appendChild(a);
        }
      } else if (c.key === '__diags') {
        const a = document.createElement('a');
        a.className = 'btn btn-sm';
        a.href = 'diagnoses.html?patient=' + row.id;
        a.textContent = 'Показать';
        td.appendChild(a);
      } else {
        td.textContent = cellText(c, row, maps);
      }
      tr.appendChild(td);
    });
    tbody.appendChild(tr);
  });
  table.appendChild(tbody);
}

async function refreshTables(me) {
  const suffix = me.showInactive ? '?include_inactive=true' : '';
  const [deps, docs, pats, refs] = await Promise.all([
    api('/api/departments' + suffix),
    api('/api/doctors' + suffix),
    api('/api/patients' + suffix),
    loadRefs(),
  ]);
  const maps = makeRefMaps(refs);
  renderTable(document.getElementById('table-departments'), 'departments', deps, me, maps);
  renderTable(document.getElementById('table-doctors'), 'doctors', docs, me, maps);
  renderTable(document.getElementById('table-patients'), 'patients', pats, me, maps);
}

async function initIndex() {
  let me;
  try {
    me = await initHeader();
  } catch {
    return;
  }
  me.showInactive = false;

  ['departments', 'doctors', 'patients'].forEach((ent) => {
    const btn = document.querySelector('.add-' + ent);
    if (btn) btn.hidden = !canAdd(me.role);
  });

  const toggle = document.getElementById('toggle-inactive');
  if (canRestore(me.role)) {
    toggle.hidden = false;
    toggle.addEventListener('click', () => {
      me.showInactive = !me.showInactive;
      toggle.textContent = me.showInactive ? 'Скрыть удалённые' : 'Показать удалёные';
      refreshTables(me).catch((e) => alert(e.message));
    });
  }

  try {
    await refreshTables(me);
  } catch (e) {
    alert(e.message);
  }
}

function buildField(f) {
  const label = document.createElement('label');
  label.className = 'field';
  const caption = document.createElement('span');
  caption.textContent = f.label + (f.required ? ' *' : '');
  label.appendChild(caption);

  let input;
  if (f.type === 'select') {
    input = document.createElement('select');
  } else {
    input = document.createElement('input');
    input.type = f.type || 'text';
    if (f.step) input.step = f.step;
    if (f.min !== undefined) input.min = f.min;
  }
  input.name = f.key;
  if (f.required) input.required = true;
  if (f.placeholder) input.placeholder = f.placeholder;
  label.appendChild(input);
  return label;
}

function formControl(form, key) {
  return form.querySelector('[name="' + key + '"]');
}

function fillForm(form, meta, rec) {
  meta.fields.forEach((f) => {
    const el = formControl(form, f.key);
    if (!el) return;
    const v = rec[f.key];
    el.value = v === null || v === undefined ? '' : v;
  });
}

function collectForm(meta, form) {
  const body = {};
  meta.fields.forEach((f) => {
    const el = formControl(form, f.key);
    let v = el ? el.value.trim() : '';
    if (f.type === 'select' || f.type === 'number') {
      v = v === '' ? null : Number(v);
    } else if (v === '') {
      v = null;
    }
    body[f.key] = v;
  });
  return body;
}

function setPassport(id, btn) {
  const raw = prompt('Номер паспорта (10 цифр)');
  if (raw === null) return;
  const passport = raw.trim();
  if (!/^\d{10}$/.test(passport)) {
    alert('Номер паспорта должен состоять из 10 цифр');
    return;
  }
  btn.disabled = true;
  api('/api/patients/' + id + '/passport', {
    method: 'POST',
    body: JSON.stringify({ passport }),
  })
    .then(() => alert('Паспорт сохранён'))
    .catch((e) => alert(e.message))
    .finally(() => {
      btn.disabled = false;
    });
}

async function initEdit() {
  const entity = qs('entity');
  const id = qs('id');
  if (!ENTITIES[entity]) {
    alert('Неизвестная сущность');
    location.href = 'index.html';
    return;
  }
  let me;
  try {
    me = await initHeader();
  } catch {
    return;
  }
  const meta = ENTITIES[entity];
  const form = document.getElementById('edit-form');
  const title = document.getElementById('edit-title');
  const fieldsBox = document.getElementById('form-fields');

  meta.fields.forEach((f) => fieldsBox.appendChild(buildField(f)));

  let refs = null;
  try {
    refs = await loadRefs();
  } catch {
    /* справочники недоступны — select'ы останутся пустыми */
  }
  meta.fields
    .filter((f) => f.type === 'select')
    .forEach((f) => {
      fillSelect(
        formControl(form, f.key),
        refs ? refs[f.ref] : [],
        f.ref === 'doctors' ? doctorLabel : (it) => it.name
      );
    });

  if (id) {
    title.textContent = 'Изменить ' + meta.accusative + ' #' + id;
    let rec;
    try {
      rec = await api('/api/' + entity + '/' + id);
    } catch (e) {
      alert(e.message);
      location.href = 'index.html';
      return;
    }
    fillForm(form, meta, rec);

    const passportBtn = document.getElementById('passport-btn');
    if (entity === 'patients' && canSetPassport(me.role)) {
      passportBtn.hidden = false;
      passportBtn.addEventListener('click', () => setPassport(Number(id), passportBtn));
    }
  } else {
    title.textContent = 'Добавить ' + meta.accusative;
  }

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    const body = collectForm(meta, form);
    const submitBtn = form.querySelector('button[type=submit]');
    submitBtn.disabled = true;
    try {
      if (id) {
        await api('/api/' + entity + '/' + id, { method: 'PUT', body: JSON.stringify(body) });
      } else {
        await api('/api/' + entity, { method: 'POST', body: JSON.stringify(body) });
      }
      location.href = 'index.html';
    } catch (err) {
      alert(err.message);
      submitBtn.disabled = false;
    }
  });
}

async function initDelete() {
  const entity = qs('entity');
  const id = qs('id');
  if (!ENTITIES[entity] || !id) {
    alert('Некорректные параметры страницы');
    location.href = 'index.html';
    return;
  }
  let me;
  try {
    me = await initHeader();
  } catch {
    return;
  }
  const meta = ENTITIES[entity];

  let rec;
  try {
    rec = await api('/api/' + entity + '/' + id);
  } catch (e) {
    alert(e.message);
    location.href = 'index.html';
    return;
  }

  document.getElementById('delete-title').textContent =
    meta.singular + ' #' + rec.id + (rec.active ? '' : ' (удалённая запись)');

  let maps = {};
  try {
    maps = makeRefMaps(await loadRefs());
  } catch {
    /* без справочников id покажутся как #n */
  }
  const columns = meta.columns.filter((c) => c.key !== 'id');
  if (entity === 'patients' && canViewPassport(me.role)) {
    columns.push({ key: 'passport_plain', label: 'Паспорт' });
  }
  columns.push({ key: 'active', label: 'Активен', type: 'bool' });

  const dl = document.getElementById('record-fields');
  columns.forEach((c) => {
    const dt = document.createElement('dt');
    dt.textContent = c.label;
    const dd = document.createElement('dd');
    dd.textContent = cellText(c, rec, maps);
    dl.appendChild(dt);
    dl.appendChild(dd);
  });

  const actions = document.getElementById('record-actions');
  if (rec.active) {
    if (canDelete(me.role, entity)) {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'btn btn-danger';
      btn.textContent = 'Подтвердить удаление';
      btn.addEventListener('click', async () => {
        btn.disabled = true;
        try {
          await api('/api/' + entity + '/' + rec.id, { method: 'DELETE' });
          location.href = 'index.html';
        } catch (e) {
          alert(e.message);
          btn.disabled = false;
        }
      });
      actions.appendChild(btn);
    }
  } else if (canRestore(me.role)) {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'btn btn-primary';
    btn.textContent = 'Восстановить';
    btn.addEventListener('click', async () => {
      btn.disabled = true;
      try {
        await api('/api/' + entity + '/' + rec.id + '/restore', { method: 'POST' });
        location.href = 'index.html';
      } catch (e) {
        alert(e.message);
        btn.disabled = false;
      }
    });
    actions.appendChild(btn);
  }

  const back = document.createElement('a');
  back.className = 'btn btn-ghost';
  back.href = 'index.html';
  back.textContent = 'Отмена';
  actions.appendChild(back);
}

function initLogin() {
  const form = document.getElementById('login-form');
  const errorEl = document.getElementById('login-error');
  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    errorEl.hidden = true;
    const btn = form.querySelector('button[type=submit]');
    btn.disabled = true;
    const data = {
      username: formControl(form, 'username').value.trim(),
      password: formControl(form, 'password').value,
    };
    try {
      await api('/api/login', { method: 'POST', body: JSON.stringify(data) });
      location.href = 'index.html';
    } catch (err) {
      errorEl.textContent = err.message;
      errorEl.hidden = false;
      btn.disabled = false;
    }
  });
}

// ===========================================================================
// ДИАГНОЗЫ (Работа 6): список + добавление/правка.
// Права: admin — всё; doctor — свои пациенты (RLS в БД); patient — только свои.
// ===========================================================================

async function initDiagnoses() {
  let me;
  try {
    me = await initHeader();
  } catch {
    return;
  }
  const canWrite = me.role === 'admin' || me.role === 'doctor';

  const filterPatient = qs('patient');
  if (filterPatient) {
    const chip = document.createElement('span');
    chip.className = 'user-username';
    chip.textContent = 'Пациент: ' + filterPatient;
    document.querySelector('.card-head')?.appendChild(chip);
  }

  const addBtn = document.getElementById('add-diag');
  if (addBtn) {
    addBtn.hidden = !canWrite;
    addBtn.addEventListener('click', () => openDiagForm(null));
  }

  const cancelBtn = document.getElementById('diag-cancel');
  if (cancelBtn) cancelBtn.addEventListener('click', () => hideDiagForm());

  const form = document.getElementById('diag-form');
  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = formControl(form, 'id').value;
    const body = collectDiagForm();
    if (!body.patient_id) return alert('Выберите пациента');
    if (!body.disease_id) return alert('Выберите заболевание');
    const submit = form.querySelector('button[type=submit]');
    submit.disabled = true;
    try {
      if (id) await api('/api/diagnoses/' + id, { method: 'PUT', body: JSON.stringify(body) });
      else await api('/api/diagnoses', { method: 'POST', body: JSON.stringify(body) });
      hideDiagForm();
      await refreshDiagTable();
    } catch (err) {
      alert(err.message);
      submit.disabled = false;
    }
  });

  await refreshDiagTable();
}

function hideDiagForm() {
  const card = document.getElementById('diag-form-card');
  if (card) card.hidden = true;
}

function collectDiagForm() {
  const form = document.getElementById('diag-form');
  const sel = formControl(form, 'patient_id');
  const id = formControl(form, 'id').value;
  // При правке селект пациента disabled (пациента не меняем), а disabled-поля
  // не отправляются браузером — берём значение из скрытого поля.
  let patientId = sel && !sel.disabled ? sel.value : '';
  if (!patientId && id) {
    const hidden = form.querySelector('input[name="patient_id"]');
    if (hidden) patientId = hidden.value;
  }
  const diseaseId = formControl(form, 'disease_id').value;
  const date = formControl(form, 'diagnosis_date').value;
  const notes = formControl(form, 'notes').value.trim();
  return {
    patient_id: patientId ? Number(patientId) : null,
    disease_id: diseaseId ? Number(diseaseId) : null,
    diagnosis_date: date || null,
    notes: notes || null,
  };
}

async function refreshDiagTable() {
  const suffix = qs('patient') ? '?patient_id=' + encodeURIComponent(qs('patient')) : '';
  const [diags, patients, diseases] = await Promise.all([
    api('/api/diagnoses' + suffix),
    api('/api/patients'),
    api('/api/diseases'),
  ]);
  window.__diagRefs = { patients, diseases };
  renderDiagTable(diags);
}

function renderDiagTable(diags) {
  const me = window.__me || { role: 'guest' };
  const canWrite = me.role === 'admin' || me.role === 'doctor';
  const table = document.getElementById('table-diagnoses');
  table.innerHTML = '';

  const cols = [
    { label: 'ID' },
    { label: 'Пациент' },
    { label: 'Заболевание' },
    { label: 'Код МКБ' },
    { label: 'Врач' },
    { label: 'Дата' },
    { label: 'Примечания' },
  ];
  if (canWrite) cols.push({ label: 'Действия' });

  const thead = document.createElement('thead');
  const hr = document.createElement('tr');
  cols.forEach((c) => {
    const th = document.createElement('th');
    th.textContent = c.label;
    hr.appendChild(th);
  });
  thead.appendChild(hr);
  table.appendChild(thead);

  const tbody = document.createElement('tbody');
  if (!diags.length) {
    const tr = document.createElement('tr');
    const td = document.createElement('td');
    td.colSpan = cols.length;
    td.className = 'empty';
    td.textContent = 'Записи не найдены';
    tr.appendChild(td);
    tbody.appendChild(tr);
  }
  diags.forEach((d) => {
    const tr = document.createElement('tr');
    [d.id, d.patient_name, d.disease_name, d.icd_code, d.doctor_name || '—',
     fmtDate(d.diagnosis_date), d.notes || '—'].forEach((v) => {
      const td = document.createElement('td');
      td.textContent = v === null || v === undefined || v === '' ? '—' : String(v);
      tr.appendChild(td);
    });
    if (canWrite) {
      const td = document.createElement('td');
      td.className = 'actions';
      const edit = document.createElement('button');
      edit.type = 'button';
      edit.className = 'btn btn-sm';
      edit.textContent = 'Изменить';
      edit.addEventListener('click', () => openDiagForm(d));
      td.appendChild(edit);
      tr.appendChild(td);
    }
    tbody.appendChild(tr);
  });
  table.appendChild(tbody);
}

async function openDiagForm(rec) {
  const me = window.__me;
  const card = document.getElementById('diag-form-card');
  const form = document.getElementById('diag-form');
  const title = document.getElementById('diag-form-title');
  const box = document.getElementById('diag-form-fields');
  box.innerHTML = '';
  form.reset();
  // убираем все ранее добавленные элементы формы (скрытые id/patient_id и поля),
  // иначе при повторном открытии collectDiagForm берёт значение из прошлой записи
  form.querySelectorAll('input, select, textarea').forEach((el) => el.remove());

  const refs = window.__diagRefs || {
    patients: await api('/api/patients').catch(() => []),
    diseases: await api('/api/diseases').catch(() => []),
  };

  // скрытый id
  const hidden = document.createElement('input');
  hidden.type = 'hidden';
  hidden.name = 'id';
  hidden.id = 'diag-id';
  if (rec) hidden.value = rec.id;
  form.appendChild(hidden);

  // select пациентов
  const pLabel = document.createElement('label');
  pLabel.className = 'field';
  const pCap = document.createElement('span');
  pCap.textContent = 'Пациент *';
  pLabel.appendChild(pCap);
  const pSel = document.createElement('select');
  pSel.name = 'patient_id';
  pSel.required = true;
  pSel.appendChild(new Option('— выберите —', ''));
  refs.patients.forEach((p) => {
    pSel.appendChild(new Option(fio(p.last_name, p.first_name, p.middle_name), p.id));
  });
  pLabel.appendChild(pSel);
  box.appendChild(pLabel);

  // select заболеваний
  const dLabel = document.createElement('label');
  dLabel.className = 'field';
  const dCap = document.createElement('span');
  dCap.textContent = 'Заболевание *';
  dLabel.appendChild(dCap);
  const dSel = document.createElement('select');
  dSel.name = 'disease_id';
  dSel.required = true;
  dSel.appendChild(new Option('— выберите —', ''));
  refs.diseases.forEach((d) => {
    dSel.appendChild(new Option(d.icd_code + ' — ' + d.name, d.id));
  });
  dLabel.appendChild(dSel);
  box.appendChild(dLabel);

  // дата
  const dateLabel = document.createElement('label');
  dateLabel.className = 'field';
  const dateCap = document.createElement('span');
  dateCap.textContent = 'Дата постановки';
  dateLabel.appendChild(dateCap);
  const dateInput = document.createElement('input');
  dateInput.type = 'date';
  dateInput.name = 'diagnosis_date';
  dateLabel.appendChild(dateInput);
  box.appendChild(dateLabel);

  // примечания
  const nLabel = document.createElement('label');
  nLabel.className = 'field';
  const nCap = document.createElement('span');
  nCap.textContent = 'Примечания';
  nLabel.appendChild(nCap);
  const nInput = document.createElement('input');
  nInput.type = 'text';
  nInput.name = 'notes';
  nInput.placeholder = ' например: обострение';
  nLabel.appendChild(nInput);
  box.appendChild(nLabel);

  if (rec) {
    pSel.value = rec.patient_id;
    dSel.value = rec.disease_id;
    dateInput.value = rec.diagnosis_date;
    nInput.value = rec.notes || '';
    pSel.disabled = true; // пациента у диагноза не меняем
    // скрытое поле, чтобы значение ушло на сервер (disabled-поля не отправляются)
    const hiddenPid = document.createElement('input');
    hiddenPid.type = 'hidden';
    hiddenPid.name = 'patient_id';
    hiddenPid.value = rec.patient_id;
    box.appendChild(hiddenPid);
    title.textContent = 'Изменить диагноз #' + rec.id;
  } else {
    if (me.role === 'doctor' && refs.patients.length === 1) pSel.value = refs.patients[0].id;
    if (qs('patient')) pSel.value = qs('patient');
    title.textContent = 'Новый диагноз';
  }

  card.hidden = false;
  // кнопка могла остаться disabled после предыдущей отправки — сбрасываем
  const submitBtn = form.querySelector('button[type=submit]');
  if (submitBtn) submitBtn.disabled = false;
  card.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
}

function fio(last, first, middle) {
  const m = (middle || '').trim();
  return m ? last + ' ' + first + ' ' + m : last + ' ' + first;
}

document.addEventListener('DOMContentLoaded', () => {
  const page = document.body.dataset.page;
  const pages = {
    login: initLogin,
    index: initIndex,
    edit: initEdit,
    delete: initDelete,
    diagnoses: initDiagnoses,
  };
  if (pages[page]) pages[page]();
});
