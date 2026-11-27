const { chromium } = require('playwright');

const BASE = 'http://localhost:8080';
let failed = 0;

function check(name, cond, extra = '') {
  console.log(`${cond ? 'OK  ' : 'FAIL'} ${name}${extra ? ' — ' + extra : ''}`);
  if (!cond) failed++;
}

async function login(page, user, pass) {
  await page.goto(BASE + '/login.html');
  await page.fill('input[name="username"]', user);
  await page.fill('input[name="password"]', pass);
  await page.click('button[type="submit"]');
  await page.waitForURL('**/index.html', { timeout: 8000 });
}

async function rowCount(page, id) {
  return await page.locator(`#${id} tbody tr:not(:has(td.empty))`).count();
}

async function waitForTables(page) {
  await page.waitForFunction(() =>
    ['table-departments', 'table-doctors', 'table-patients'].every((id) => {
      const t = document.getElementById(id);
      return t && t.querySelector('tbody');
    }), { timeout: 10000 });
}

function psqlCount(sql) {
  const { execSync } = require('child_process');
  return parseInt(execSync(`PGPASSWORD=hospital2026 psql -h 127.0.0.1 -U postgres -d hospital -tA -c "${sql}"`).toString().trim(), 10);
}

function cleanupUiTest() {
  const { execSync } = require('child_process');
  execSync(
    `PGPASSWORD=hospital2026 psql -h 127.0.0.1 -U postgres -d hospital -q -c ` +
    `"ALTER TABLE departments DISABLE TRIGGER ALL; DELETE FROM departments WHERE name IN ('UI-Тест','Тест демо'); ALTER TABLE departments ENABLE TRIGGER ALL;"`
  );
}

(async () => {
  cleanupUiTest(); // остатки предыдущих прогонов

  const browser = await chromium.launch({
    executablePath: '/home/ker/.cache/ms-playwright/chromium-1140/chrome-linux/chrome',
  });

  // ===== admin =====
  let page = await browser.newPage();
  await login(page, 'admin', 'Admin2026!');
  await waitForTables(page);
  check('admin: открылся index.html', page.url().endsWith('index.html'));
  check('admin: username в шапке', (await page.textContent('#user-username')).trim() === 'admin');

  const dep = await rowCount(page, 'table-departments');
  const doc = await rowCount(page, 'table-doctors');
  const pat = await rowCount(page, 'table-patients');
  check('admin: отделения = 5', dep === 5, `факт ${dep}`);
  check('admin: врачи = 10', doc === 10, `факт ${doc}`);
  check('admin: пациенты = 17', pat === 17, `факт ${pat}`);
  check('admin: колонка «Паспорт»', (await page.textContent('#table-patients thead')).includes('Паспорт'));

  const toggle = page.locator('#toggle-inactive');
  check('admin: тумблер «Показать удалённые»', (await toggle.count()) === 1 && !(await toggle.isHidden()));
  await toggle.click();
  await page.waitForTimeout(800);
  const depAll = await rowCount(page, 'table-departments');
  const depInactive = psqlCount("SELECT count(*) FROM departments WHERE active=0");
  check('admin: с удалёнными отделения = активные + удалённые',
    depAll === dep + depInactive, `факт ${depAll} (акт. ${dep} + уд. ${depInactive})`);
  await toggle.click();
  await page.waitForTimeout(500);

  // ===== doctor =====
  page = await browser.newPage();
  await login(page, 'dr_smirnov', 'DrSmirnov2026!');
  await waitForTables(page);
  await page.waitForFunction(() => {
    const rows = document.querySelectorAll('#table-patients tbody tr:not(:has(td.empty))');
    return rows.length > 0;
  }, { timeout: 8000 });
  const patDoc = await rowCount(page, 'table-patients');
  check('doctor: 3 своих пациента', patDoc === 3, `факт ${patDoc}`);
  check('doctor: колонки Паспорт нет', !(await page.textContent('#table-patients thead')).includes('Паспорт'));
  const docAdd = page.locator('a.add-departments');
  check('doctor: «Добавить» скрыт', (await docAdd.count()) === 0 || (await docAdd.isHidden()));

  // ===== guest =====
  page = await browser.newPage();
  await login(page, 'guest', 'Guest2026!');
  await waitForTables(page);
  const patGuest = await rowCount(page, 'table-patients');
  const docGuest = await rowCount(page, 'table-doctors');
  check('guest: пациенты = 0 (RLS)', patGuest === 0, `факт ${patGuest}`);
  check('guest: «Записи не найдены»', (await page.textContent('#table-patients')).includes('Записи не найдены'));
  check('guest: врачи = 10', docGuest === 10, `факт ${docGuest}`);

  // ===== patient =====
  page = await browser.newPage();
  await login(page, 'p_ivanov', 'Patient2026!');
  await waitForTables(page);
  const patSelf = await rowCount(page, 'table-patients');
  check('patient: видит 1 (себя)', patSelf === 1, `факт ${patSelf}`);

  // ===== неверный логин =====
  page = await browser.newPage();
  await page.goto(BASE + '/login.html');
  await page.fill('input[name="username"]', 'admin');
  await page.fill('input[name="password"]', 'wrong');
  await page.click('button[type="submit"]');
  await page.waitForTimeout(700);
  check('неверный логин: на login.html', page.url().endsWith('login.html'));
  check('неверный логин: текст ошибки', (await page.textContent('#login-error')).includes('Неверный логин'));

  // ===== CRUD через UI (admin): отделение создать -> удалить =====
  page = await browser.newPage();
  await login(page, 'admin', 'Admin2026!');
  await waitForTables(page);
  await page.click('a.add-departments');
  await page.waitForURL('**/edit.html**', { timeout: 5000 });
  check('CRUD: edit.html (создание)', page.url().includes('edit.html?entity=departments'));
  await page.fill('input[name="name"]', 'UI-Тест');
  await page.click('button:has-text("Сохранить")');
  await page.waitForURL('**/index.html', { timeout: 5000 });
  await page.waitForTimeout(800);
  check('CRUD: «UI-Тест» в списке', (await page.textContent('#table-departments')).includes('UI-Тест'));

  const delLink = page.locator('#table-departments tr:has-text("UI-Тест") a.btn-delete');
  check('CRUD: кнопка «Удалить» в строке', (await delLink.count()) === 1);
  await delLink.click();
  await page.waitForURL('**/delete.html**', { timeout: 5000 });
  check('CRUD: delete.html', page.url().includes('delete.html?entity=departments'));
  await page.click('button:has-text("Подтвердить удаление")');
  await page.waitForURL('**/index.html', { timeout: 5000 });
  await page.waitForTimeout(800);
  const still = await page.locator('#table-departments tr:has-text("UI-Тест")').count();
  check('CRUD: после удаления нет в активных', still === 0, `строк: ${still}`);

  // restore через delete.html
  const restoreToggle = page.locator('#toggle-inactive');
  await restoreToggle.click();
  await page.waitForTimeout(800);
  const del2 = page.locator('#table-departments tr:has-text("UI-Тест") a.btn-delete');
  if (await del2.count()) {
    await del2.click();
    await page.waitForURL('**/delete.html**', { timeout: 5000 });
    await page.waitForSelector('#record-actions button', { timeout: 8000 });
    const hasRestore = await page.locator('button:has-text("Восстановить")').count();
    check('CRUD: delete.html показывает «Восстановить»', hasRestore === 1);
    await page.click('button:has-text("Восстановить")');
    await page.waitForURL('**/index.html', { timeout: 5000 });
    await page.waitForTimeout(800);
    // после restore — вернулось в активный список
    const restored = await page.locator('#table-departments tr:has-text("UI-Тест")').count();
    check('CRUD: запись восстановлена (в активных)', restored === 1, `строк: ${restored}`);
  }

  // ===== редактирование через UI: пациент =====
  await waitForTables(page);
  const editLink = page.locator('#table-patients tr a.btn-edit').first();
  if (await editLink.count()) {
    await editLink.click();
    await page.waitForURL('**/edit.html**', { timeout: 5000 });
    check('CRUD: edit.html пациента', page.url().includes('edit.html?entity=patients&id='));
    await page.waitForFunction(
      () => document.querySelector('input[name="first_name"]')?.value.length > 0,
      { timeout: 8000 });
    const fn = await page.inputValue('input[name="first_name"]');
    check('CRUD: форма заполнена (first_name не пусто)', fn.length > 0, `«${fn}»`);
    await page.click('#edit-form a:has-text("Отмена")').catch(() => {});
    await page.waitForURL('**/index.html', { timeout: 5000 }).catch(() => {});
  } else {
    check('CRUD: ссылка редактирования пациента', false, 'не найдена');
  }

  // ===== ДИАГНОЗЫ (врач): список + создание + правка =====
await page.goto(BASE + '/login.html');
await page.fill('input[name="username"]', 'dr_smirnov');
await page.fill('input[name="password"]', 'DrSmirnov2026!');
await page.click('button[type="submit"]');
await page.waitForURL('**/index.html', { timeout: 8000 });
await page.waitForTimeout(900);

// ссылка «Диагнозы» есть в шапке и колонка у пациентов
check('diag: ссылка «Диагнозы» в шапке', (await page.locator('a[href="diagnoses.html"]').count()) >= 1);
check('diag: колонка «Диагнозы» у пациентов',
  (await page.locator('#table-patients th:has-text("Диагнозы")').count()) === 1);

const docDiags = await (async () => {
  const r = await page.request.get(BASE + '/api/diagnoses');
  return r.ok ? await r.json() : [];
})();
check('diag: врач видит диагнозы своих пациентов', docDiags.length > 0, `строк: ${docDiags.length}`);

// страница диагнозов
await page.click('a[href="diagnoses.html"]');
await page.waitForURL('**/diagnoses.html', { timeout: 5000 });
await page.waitForSelector('#table-diagnoses tbody tr', { timeout: 8000 });
const rowsBefore = await page.locator('#table-diagnoses tbody tr').count();
check('diag: страница открылась, список непустой', rowsBefore > 0, `строк: ${rowsBefore}`);
check('diag: кнопка «Добавить» видна врачу', await page.locator('#add-diag').isVisible());

// создание
await page.click('#add-diag');
await page.waitForSelector('#diag-form-card:not([hidden])', { timeout: 5000 });
await page.selectOption('select[name="patient_id"]', { index: 1 });
await page.selectOption('select[name="disease_id"]', { index: 1 });
await page.fill('input[name="notes"]', 'UI-Тест диагноз');
await page.click('#diag-form button[type="submit"]');
await page.waitForFunction((n) => document.querySelectorAll('#table-diagnoses tbody tr').length > n,
  rowsBefore, { timeout: 8000 });
const rowsAfter = await page.locator('#table-diagnoses tbody tr').count();
check('diag: создание через форму', rowsAfter === rowsBefore + 1, `${rowsBefore} -> ${rowsAfter}`);
const newRow = page.locator('#table-diagnoses tbody tr', { hasText: 'UI-Тест диагноз' }).first();
check('diag: новая запись в списке', (await newRow.count()) === 1);

// правка
await newRow.locator('button', { hasText: 'Изменить' }).click();
await page.waitForSelector('#diag-form-card:not([hidden])', { timeout: 5000 });
await page.selectOption('select[name="disease_id"]', { index: 2 });
await page.fill('input[name="notes"]', 'UI-Тест диагноз изменён');
await page.click('#diag-form button[type="submit"]');
await page.waitForFunction(() =>
  [...document.querySelectorAll('#table-diagnoses tbody tr')]
    .some((tr) => tr.textContent.includes('UI-Тест диагноз изменён')), { timeout: 8000 });
check('diag: правка через форму', true);

// чужая запись: врач не видит пациентов без себя (RLS) — проверяем на уровне API
const other = await page.request.get(BASE + '/api/diagnoses?patient_id=5');
const otherRows = other.ok ? await other.json() : [];
check('diag: RLS — чужой пациент не отдаёт диагнозы', otherRows.length === 0, `строк: ${otherRows.length}`);

// очистка: soft-delete тестовых диагнозов (через API врача)
const created = docDiags.length;
const after = await (async () => { const r = await page.request.get(BASE + '/api/diagnoses'); return r.ok ? await r.json() : []; })();
for (const d of after.filter((x) => (x.notes || '').startsWith('UI-Тест диагноз'))) {
  await page.request.delete(BASE + '/api/diagnoses/' + d.id);
}
const cleaned = await (async () => { const r = await page.request.get(BASE + '/api/diagnoses'); return r.ok ? await r.json() : []; })();
check('diag: тестовые записи убраны', cleaned.length === created, `${cleaned.length} из ${created}`);

await browser.close();

  // финальная очистка: жёстко удалить все «UI-Тест» (включая мягко удалённые)
  cleanupUiTest();

  console.log(failed === 0 ? '\nВСЕ ПРОВЕРКИ ПРОЙДЕНЫ' : `\nПРОВАЛЕНО: ${failed}`);
  process.exit(failed === 0 ? 0 : 1);
})().catch(e => { console.error('E2E error:', e.message); process.exit(2); });
