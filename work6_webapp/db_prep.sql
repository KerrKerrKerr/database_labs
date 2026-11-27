-- ============================================================================
-- РАБОТА 6. Подготовка БД hospital к веб-приложению (идемпотентно, от postgres)
-- По API_SPEC.md раздел 8: права для ролей + UPDATE-политика RLS для врача
-- ============================================================================

-- 1) departments видят все роли (patient_role не имел SELECT)
GRANT SELECT ON departments TO patient_role;
GRANT SELECT ON departments TO guest_role;

-- 2) guest: SELECT на patients (RLS без политики для guest -> пустой список,
--    а не permission denied)
GRANT SELECT ON patients TO guest_role;

-- 2.1) patient: SELECT на specializations (чтобы справочник был доступен)
GRANT SELECT ON specializations TO patient_role;

-- 3) Врач: UPDATE-политика RLS на patients (иначе pr_soft_delete/UPDATE
--    «не видят» даже своих пациентов — у doctor_role была только SELECT-политика)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policy WHERE polname = 'patients_doctor_upd') THEN
        CREATE POLICY patients_doctor_upd ON patients FOR UPDATE TO doctor_role
            USING (doctor_id = get_my_doctor_id());
    END IF;
END $$;

-- 4) EXECUTE на процедурах soft delete/restore — всем ролям
GRANT EXECUTE ON PROCEDURE pr_soft_delete(TEXT, INT) TO doctor_role, patient_role, guest_role;
GRANT EXECUTE ON PROCEDURE pr_restore(TEXT, INT)     TO doctor_role, patient_role, guest_role;

-- 5) fn_get_passport: EXECUTE всем ролям. В расширенном протоколе (tokio-postgres
--    шлёт PREPARE/EXECUTE) PG проверяет EXECUTE на функции уже на этапе PREPARE,
--    а не при выполнении ветки, поэтому «страховки» CASE WHEN current_user = 'admin'
--    недостаточно: doctor/patient/guest падают на «permission denied for function».
--    Значение ветки по-прежнему вычисляется только для admin (условие CASE).
GRANT EXECUTE ON FUNCTION fn_get_passport(INT) TO doctor_role, patient_role, guest_role;

-- 6) Диагнозы: справочник заболеваний нужен всем (выпадающий список на форме).
--    SELECT на patient_diagnoses врачу/пациенту уже выдан в 03_auth_roles.sql,
--    гостю — нет (и не нужен: RLS всё равно не даёт строк, а список должен быть
--    пустым, а не «permission denied»).
GRANT SELECT ON diseases TO patient_role, guest_role;
