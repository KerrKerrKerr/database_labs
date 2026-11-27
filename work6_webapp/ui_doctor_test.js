'use strict';
// UI-проверка жизненного цикла ВРАЧА в браузере (то, что делает admin):
// «Добавить» → форма edit.html?entity=doctors → заполнение (input + select + salary)
// → «Сохранить» → врач в таблице index.html → «Редактировать» → форма заполнена
// → смена зарплаты → «Сохранить» → изменение в таблице → «Удалить» (delete.html) → исчез.
const { chromium } = require('playwright');

const BASE = 'http://localhost:8080';
let failed = 0;
function check(name, cond, extra = '') {
  console.log(`${cond ? 'OK  ' : 'FAIL'} ${name}${extra ? ' — ' + extra : ''}`);
  if (!cond) failed++;
}

// ru-RU locale в браузере использует U+00A0 (nbsp) как разделитель тысяч
const norm = (s) => String(s).replace(/[\u00A0\u202F]/g, ' ');

(async () => {
  // Остатки прерванных прогонов (жёсткий DELETE, триггер soft-delete отключаем — как в e2e_test.js).
  // Порядок по FK: сначала диагнозы (→patients), потом пациенты (→doctors), потом врачи.
  const { execSync } = require('child_process');
  const q = (s) => execSync(`PGPASSWORD=hospital2026 psql -h 127.0.0.1 -U postgres -d hospital -q -c "${s}"`);
  q(`ALTER TABLE patient_diagnoses DISABLE TRIGGER ALL;
     DELETE FROM patient_diagnoses WHERE patient_id IN (SELECT id FROM patients WHERE last_name IN ('Пациente2e','ПациентИзм'));
     ALTER TABLE patient_diagnoses ENABLE TRIGGER ALL;`);
  q(`ALTER TABLE patients DISABLE TRIGGER ALL;
     DELETE FROM patients WHERE last_name IN ('Пациente2e','ПациентИзм');
     ALTER TABLE patients ENABLE TRIGGER ALL;`);
  q(`ALTER TABLE doctors DISABLE TRIGGER ALL;
     DELETE FROM doctors WHERE last_name IN ('UI-Врач','Врачe2e');
     ALTER TABLE doctors ENABLE TRIGGER ALL;`);

  const browser = await chromium.launch({
    executablePath: '/home/ker/.cache/ms-playwright/chromium-1140/chrome-linux/chrome',
  });
  const page = await browser.newPage();
  page.on('dialog', (d) => console.log('DIALOG:', d.message()));

  // Логин admin
  await page.goto(BASE + '/login.html');
  await page.fill('input[name="username"]', 'admin');
  await page.fill('input[name="password"]', 'Admin2026!');
  await page.click('button[type="submit"]');
  await page.waitForURL('**/index.html', { timeout: 8000 });
  await page.waitForFunction(() => {
    const t = document.getElementById('table-doctors');
    return t && t.querySelector('tbody tr');
  }, { timeout: 10000 });

  const doctorsBefore = await page.locator('#table-doctors tbody tr:not(:has(td.empty))').count();

  // ===== СООЗДАНИЕ через UI =====
  await page.click('.add-doctors'); // «Добавить»
  await page.waitForURL('**/edit.html?entity=doctors', { timeout: 8000 });
  await page.waitForSelector('#edit-form [name="last_name"]', { timeout: 8000 });

  await page.fill('#edit-form [name="first_name"]', 'Анна');
  await page.fill('#edit-form [name="last_name"]', 'UI-Врач');
  await page.fill('#edit-form [name="middle_name"]', 'Проверна');
  await page.selectOption('#edit-form [name="spec_id"]', '1');
  await page.selectOption('#edit-form [name="department_id"]', '1');
  await page.fill('#edit-form [name="phone"]', '+79990001122');
  await page.fill('#edit-form [name="email"]', 'ui@doctor.test');
  await page.fill('#edit-form [name="salary"]', '77777.5');
  await page.click('#edit-form button[type="submit"]'); // «Сохранить»

  await page.waitForURL('**/index.html', { timeout: 10000 });
  await page.waitForFunction(() =>
    [...document.querySelectorAll('#table-doctors tbody td')].some((td) => td.textContent.includes('UI-Врач')),
    { timeout: 10000 }).catch(() => {});
  const doctorsAfter = await page.locator('#table-doctors tbody tr:not(:has(td.empty))').count();
  check('UI: создание врача — в таблице', doctorsAfter === doctorsBefore + 1, `было ${doctorsBefore}, стало ${doctorsAfter}`);
  const newRow = page.locator('#table-doctors tbody tr', { hasText: 'UI-Врач' });
  check('UI: строка врача видна с зарплатой 77 777,50', norm(await newRow.textContent()).includes('77 777,50'));

  // ===== РЕДАКТИРОВАНИЕ через UI =====
  await newRow.locator('a.btn-edit').click();
  await page.waitForURL(/edit\.html\?entity=doctors&id=\d+$/, { timeout: 8000 });
  await page.waitForSelector('#edit-form [name="last_name"]', { timeout: 8000 });
  const lastNameVal = await page.inputValue('#edit-form [name="last_name"]');
  const salaryVal = await page.inputValue('#edit-form [name="salary"]');
  const specVal = await page.inputValue('#edit-form [name="spec_id"]');
  check('UI: форма редактирования заполнена', lastNameVal === 'UI-Врач' && salaryVal === '77777.5' && specVal === '1',
    `last_name=${lastNameVal}, salary=${salaryVal}, spec_id=${specVal}`);

  await page.fill('#edit-form [name="salary"]', '88888.25');
  await page.click('#edit-form button[type="submit"]');
  await page.waitForURL('**/index.html', { timeout: 10000 });
  await page.waitForFunction(() =>
    [...document.querySelectorAll('#table-doctors tbody td')].some((td) =>
      td.textContent.replace(/[\u00A0\u202F]/g, ' ').includes('88 888,25')),
    { timeout: 10000 }).catch(() => {});
  check('UI: изменение зарплаты видно в таблице',
    norm(await page.locator('#table-doctors tbody tr', { hasText: 'UI-Врач' }).textContent()).includes('88 888,25'));

  // ===== УДАЛЕНИЕ через UI (delete.html) =====
  await page.locator('#table-doctors tbody tr', { hasText: 'UI-Врач' }).locator('a.btn-delete').click();
  await page.waitForURL('**/delete.html**', { timeout: 8000 });
  const delText = await page.textContent('#record-fields');
  check('UI: delete.html показывает описание записи', delText.includes('UI-Врач') && delText.includes('Анна'));
  await page.click('button:has-text("Подтвердить удаление")');
  await page.waitForURL('**/index.html', { timeout: 10000 });
  await page.waitForFunction(() =>
    ![...document.querySelectorAll('#table-doctors tbody td')].some((td) => td.textContent.includes('UI-Врач')),
    { timeout: 10000 }).catch(() => {});
  const doctorsAfterDel = await page.locator('#table-doctors tbody tr:not(:has(td.empty))').count();
  check('UI: после удаления врача нет в активных', doctorsAfterDel === doctorsBefore, `стало ${doctorsAfterDel}`);

  await browser.close();
  console.log(failed === 0 ? '\nВСЕ UI-ПРОВЕРКИ ВРАЧА ПРОЙДЕНЫ' : `\nUI-ПРОВЕРОК ПАЛО: ${failed}`);
  process.exit(failed === 0 ? 0 : 1);
})().catch((e) => { console.error('FATAL', e); process.exit(2); });
