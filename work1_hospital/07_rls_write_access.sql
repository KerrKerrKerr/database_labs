-- ============================================================================
-- РАБОТА 1. ЭТАП 4 (доп). НАПИСАНИЕ ВРАЧА В КЛИНИЧЕСКИЕ ТАБЛИЦЫ (патч 2026-09-18)
--
-- Проблема: у doctor_role были GRANT SELECT/UPDATE/INSERT на patient_diagnoses
-- и patient_stays, но RLS-политики — только SELECT (diag_doctor, stays_doctor).
-- Для команд UPDATE/INSERT PostgreSQL не находит разрешающей политики →
-- строки невидимы → «UPDATE 0» (без ошибки).
--
-- Фикс (идемпотентно): политики записи «по своим пациентам» — та же привязка,
-- что и у SELECT-политик:
--   * врач МОЖЕТ обновлять/добавлять диагнозы и госпитализации ТОЛЬКО своих
--     пациентов (patient_id принадлежит пациентам с doctor_id = я);
--   * врач НЕ МОЖЕТ трогать чужих (UPDATE 0 / нарушение RLS при INSERT).
-- ============================================================================

-- --- patient_diagnoses: врач ставит/ведёт диагнозы своим пациентам
DROP POLICY IF EXISTS diag_doctor_upd ON patient_diagnoses;
CREATE POLICY diag_doctor_upd ON patient_diagnoses
    FOR UPDATE TO doctor_role
    USING (patient_id IN (SELECT id FROM patients WHERE doctor_id = get_my_doctor_id()))
    WITH CHECK (patient_id IN (SELECT id FROM patients WHERE doctor_id = get_my_doctor_id()));

DROP POLICY IF EXISTS diag_doctor_ins ON patient_diagnoses;
CREATE POLICY diag_doctor_ins ON patient_diagnoses
    FOR INSERT TO doctor_role
    WITH CHECK (patient_id IN (SELECT id FROM patients WHERE doctor_id = get_my_doctor_id()));

-- --- patient_stays: врач ведёт госпитализации своих пациентов (даты, палата)
DROP POLICY IF EXISTS stays_doctor_upd ON patient_stays;
CREATE POLICY stays_doctor_upd ON patient_stays
    FOR UPDATE TO doctor_role
    USING (patient_id IN (SELECT id FROM patients WHERE doctor_id = get_my_doctor_id()))
    WITH CHECK (patient_id IN (SELECT id FROM patients WHERE doctor_id = get_my_doctor_id()));

DROP POLICY IF EXISTS stays_doctor_ins ON patient_stays;
CREATE POLICY stays_doctor_ins ON patient_stays
    FOR INSERT TO doctor_role
    WITH CHECK (patient_id IN (SELECT id FROM patients WHERE doctor_id = get_my_doctor_id()));
