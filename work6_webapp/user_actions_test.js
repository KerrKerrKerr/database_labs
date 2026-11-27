'use strict';
// Полный прогон пользовательских действий через API (то, что делает браузер).
// Проверяем: чтение, создание, редактирование, удаление, восстановление, паспорт,
// диагнозы — для всех ролей; позитив + негатив (403/404/401).

const BASE = 'http://localhost:8080';

let pass = 0, fail = 0;
function ok(name, cond, extra) {
  if (cond) { pass++; console.log('OK   ' + name + (extra ? ' — ' + extra : '')); }
  else { fail++; console.log('FAIL ' + name + (extra ? ' — ' + extra : '')); }
}

async function login(username, password) {
  const res = await fetch(BASE + '/api/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username, password }),
  });
  const cookie = res.headers.get('set-cookie');
  const body = await res.json().catch(() => ({}));
  return { res, cookie: cookie ? cookie.split(';')[0] : null, body };
}

async function call(cookie, method, path, body) {
  const res = await fetch(BASE + path, {
    method,
    headers: { 'Content-Type': 'application/json', Cookie: cookie },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  let data = null;
  try { data = await res.json(); } catch { /* 204/empty */ }
  return { status: res.status, data };
}

(async () => {
  // ---------- LOGIN ----------
  const admin = await login('admin', 'Admin2026!');
  ok('login admin 200 + cookie', admin.res.status === 200 && !!admin.cookie, 'role=' + (admin.body.role || '?'));
  const doctor = await login('dr_smirnov', 'DrSmirnov2026!');
  ok('login doctor 200', doctor.res.status === 200 && !!doctor.cookie, 'role=' + (doctor.body.role || '?'));
  const guest = await login('guest', 'Guest2026!');
  ok('login guest 200', guest.res.status === 200 && !!guest.cookie, 'role=' + (guest.body.role || '?'));
  const patient = await login('p_ivanov', 'Patient2026!');
  ok('login patient 200', patient.res.status === 200 && !!patient.cookie, 'role=' + (patient.body.role || '?'));
  const bad = await login('admin', 'wrong');
  ok('login wrong password 401', bad.res.status === 401);
  const noauth = await call(null, 'GET', '/api/patients');
  ok('без cookie → 401', noauth.status === 401);

  // ---------- READ ----------
  const aPat = await call(admin.cookie, 'GET', '/api/patients');
  ok('admin читает patients (17)', aPat.status === 200 && aPat.data.length === 17, 'n=' + (aPat.data ? aPat.data.length : '?'));
  const aPatPassport = aPat.data.filter((p) => p.passport_plain);
  ok('admin видит паспорта', aPatPassport.length > 0, 'с паспортом=' + aPatPassport.length);
  const dPat = await call(doctor.cookie, 'GET', '/api/patients');
  ok('doctor читает своих (3)', dPat.status === 200 && dPat.data.length === 3, 'n=' + (dPat.data ? dPat.data.length : '?'));
  ok('doctor НЕ видит паспорта', dPat.data.every((p) => !p.passport_plain));
  const gPat = await call(guest.cookie, 'GET', '/api/patients');
  ok('guest patients пусто (RLS)', gPat.status === 200 && gPat.data.length === 0);
  const gDoc = await call(guest.cookie, 'GET', '/api/doctors');
  ok('guest читает doctors (10)', gDoc.status === 200 && gDoc.data.length === 10);
  const ptPat = await call(patient.cookie, 'GET', '/api/patients');
  ok('patient видит себя (1)', ptPat.status === 200 && ptPat.data.length === 1);

  // ---------- CREATE (admin) ----------
  const depCreate = await call(admin.cookie, 'POST', '/api/departments', { name: 'Тест-отделение e2e' });
  ok('admin создаёт отделение 201', depCreate.status === 201 && depCreate.data.id, 'id=' + (depCreate.data ? depCreate.data.id : '?'));
  const depId = depCreate.data.id;

  const docCreate = await call(admin.cookie, 'POST', '/api/doctors', {
    first_name: 'Тест', last_name: 'Врачe2e', middle_name: 'Тестович',
    spec_id: 1, department_id: depId, phone: '+70000000000', email: 't@e2e.ru',
    hire_date: '2026-01-10', salary: 55000,
  });
  ok('admin создаёт врача 201', docCreate.status === 201 && docCreate.data.id, 'id=' + (docCreate.data ? docCreate.data.id : '?'));
  const docId = docCreate.data.id;

  // ---------- UPDATE (admin) ----------
  const docUpd = await call(admin.cookie, 'PUT', '/api/doctors/' + docId, {
    first_name: 'Тест', last_name: 'Врачe2e', middle_name: 'Тестович',
    spec_id: 1, department_id: depId, phone: '+70000000000', email: 't@e2e.ru',
    hire_date: '2026-01-10', salary: 66000,
  });
  ok('admin редактирует врача 200 (salary NUMERIC)', docUpd.status === 200 && docUpd.data.salary === 66000, 'salary=' + (docUpd.data ? docUpd.data.salary : '?'));

  const patCreate = await call(admin.cookie, 'POST', '/api/patients', {
    first_name: 'Тест', last_name: 'Пациente2e', middle_name: 'Тестович',
    birth_date: '1990-05-20', phone: '+70000000001', email: 'p@e2e.ru',
    insurance: 'OMS-TEST', doctor_id: docId,
  });
  ok('admin создаёт пациента 201', patCreate.status === 201 && patCreate.data.id, 'id=' + (patCreate.data ? patCreate.data.id : '?'));
  const patId = patCreate.data.id;

  // ---------- UPDATE ----------
  const depUpd = await call(admin.cookie, 'PUT', '/api/departments/' + depId, { name: 'Тест-отделение e2e (изм)' });
  ok('admin редактирует отделение 200', depUpd.status === 200 && /изм/.test(depUpd.data.name));
  const patUpd = await call(admin.cookie, 'PUT', '/api/patients/' + patId, {
    first_name: 'ТестИзм', last_name: 'ПациентИзм', middle_name: 'Тестович',
    birth_date: '1990-05-20', phone: '+70000000002', email: 'p2@e2e.ru',
    insurance: 'OMS-TEST2', doctor_id: docId,
  });
  ok('admin редактирует пациента 200', patUpd.status === 200 && patUpd.data.first_name === 'ТестИзм');

  // ---------- PASSPORT ----------
  const passOk = await call(admin.cookie, 'POST', '/api/patients/' + patId + '/passport', { passport: '1234567890' });
  ok('admin ставит паспорт (10 цифр) 200', passOk.status === 200);
  const passBad = await call(admin.cookie, 'POST', '/api/patients/' + patId + '/passport', { passport: '123' });
  ok('паспорт 3 цифры → 400', passBad.status === 400);

  // ---------- DIAGNOSES ----------
  const dis = await call(admin.cookie, 'GET', '/api/diseases');
  ok('справочник diseases (12)', dis.status === 200 && dis.data.length === 12, 'n=' + (dis.data ? dis.data.length : '?'));
  const diagCreate = await call(admin.cookie, 'POST', '/api/diagnoses', {
    patient_id: patId, disease_id: dis.data[0].id, diagnosis_date: '2026-11-01', notes: 'тест',
  });
  ok('admin создаёт диагноз 201', diagCreate.status === 201 && diagCreate.data.id, 'id=' + (diagCreate.data ? diagCreate.data.id : '?'));
  const diagId = diagCreate.data.id;
  const diagUpd = await call(admin.cookie, 'PUT', '/api/diagnoses/' + diagId, {
    disease_id: dis.data[1].id, diagnosis_date: '2026-11-02', notes: 'тест-изм',
  });
  ok('admin редактирует диагноз 200', diagUpd.status === 200 && diagUpd.data.notes === 'тест-изм');
  const diagDocCreate = await call(doctor.cookie, 'POST', '/api/diagnoses', {
    patient_id: dPat.data[0].id, disease_id: dis.data[0].id, diagnosis_date: '2026-11-03', notes: 'врач',
  });
  ok('doctor создаёт диагноз своему пациенту 201', diagDocCreate.status === 201);
  const diagForeign = await call(doctor.cookie, 'POST', '/api/diagnoses', {
    patient_id: aPat.data.find((p) => !dPat.data.some((x) => x.id === p.id)).id,
    disease_id: dis.data[0].id,
  });
  ok('doctor диагноз чужому → 404', diagForeign.status === 404);

  // ---------- NEGATIVE RIGHTS ----------
  const docDep = await call(doctor.cookie, 'POST', '/api/departments', { name: 'x' });
  ok('doctor создаёт отделение → 403', docDep.status === 403);
  const guestDep = await call(guest.cookie, 'POST', '/api/departments', { name: 'x' });
  ok('guest создаёт отделение → 403', guestDep.status === 403);
  const ptUpd = await call(patient.cookie, 'PUT', '/api/patients/' + ptPat.data[0].id, {
    first_name: 'Взлом', last_name: 'Взлом', birth_date: '1990-01-01',
  });
  ok('patient редактирует → 403', ptUpd.status === 403);

  // ---------- DELETE (soft) + RESTORE ----------
  const diagDel = await call(admin.cookie, 'DELETE', '/api/diagnoses/' + diagId);
  ok('admin удаляет диагноз 200', diagDel.status === 200);
  const patDel = await call(admin.cookie, 'DELETE', '/api/patients/' + patId);
  ok('admin удаляет пациента 200', patDel.status === 200);
  const depDel = await call(admin.cookie, 'DELETE', '/api/departments/' + depId);
  ok('admin удаляет отделение 200', depDel.status === 200);
  // doctor удаляет своего пациента
  const docPatDel = await call(doctor.cookie, 'DELETE', '/api/patients/' + dPat.data[0].id);
  ok('doctor удаляет своего пациента 200', docPatDel.status === 200);
  const docPatRestore = await call(admin.cookie, 'POST', '/api/patients/' + dPat.data[0].id + '/restore');
  ok('admin восстанавливает пациента 200', docPatRestore.status === 200);

  // ---------- RESTORE ----------
  const depRestore = await call(admin.cookie, 'POST', '/api/departments/' + depId + '/restore');
  ok('admin восстанавливает отделение 200', depRestore.status === 200);
  const patRestore = await call(admin.cookie, 'POST', '/api/patients/' + patId + '/restore');
  ok('admin восстанавливает пациента 200', patRestore.status === 200);
  const diagRestore = await call(admin.cookie, 'POST', '/api/diagnoses/' + diagId + '/restore');
  ok('admin восстанавливает диагноз 200', diagRestore.status === 200);

  // ---------- CLEANUP (hard delete через SQL недоступно из API — soft уже стоит) ----------
  // Переведём тестовые записи обратно в soft-deleted, чтобы не мусорить.
  await call(admin.cookie, 'DELETE', '/api/patients/' + patId);
  await call(admin.cookie, 'DELETE', '/api/doctors/' + docId);
  await call(admin.cookie, 'DELETE', '/api/departments/' + depId);
  await call(admin.cookie, 'DELETE', '/api/diagnoses/' + diagId);
  await call(admin.cookie, 'DELETE', '/api/diagnoses/' + diagDocCreate.data.id);
  await call(admin.cookie, 'POST', '/api/logout');

  console.log('\nИТОГО: ' + pass + ' OK, ' + fail + ' FAIL');
  process.exit(fail === 0 ? 0 : 1);
})().catch((e) => { console.error('FATAL', e); process.exit(2); });