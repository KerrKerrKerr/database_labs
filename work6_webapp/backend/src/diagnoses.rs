// ============================================================================
// РАБОТА 6. ДИАГНОЗЫ ПАЦИЕНТОВ (patient_diagnoses) — чтение/добавление/правка
//
// Права (см. work1_hospital/03_auth_roles.sql + 07_rls_write_access.sql):
//   doctor_role  — SELECT/INSERT/UPDATE по «своим» пациентам (RLS-политики
//                  diag_doctor / diag_doctor_ins / diag_doctor_upd), DELETE нет;
//   patient_role — SELECT только своих диагнозов (diag_own);
//   admin_role   — всё.
// Удаление — soft (pr_soft_delete), т.к. в БД стоит триггер trg_no_hard_delete.
// ============================================================================
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use axum::http::HeaderMap;
use axum::Json;
use bytes::Bytes;
use chrono::NaiveDate;
use serde::Deserialize;
use serde_json::json;
use tokio_postgres::Row;

use crate::error::ApiError;
use crate::state::{
    ensure_row, fetch_row, parse_json, require_role, ser_date, session_from_headers, user_client,
    AppState, EMPTY_PARAMS,
};

/// Справочник заболеваний: `GET /api/diseases`.
pub async fn diseases_list(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<Json<Vec<serde_json::Value>>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;
    let rows = client
        .query(
            "SELECT id, icd_code, name FROM diseases WHERE active = 1 ORDER BY name",
            EMPTY_PARAMS,
        )
        .await?;
    Ok(Json(
        rows.iter()
            .map(|r| {
                json!({
                    "id": r.get::<_, i32>(0),
                    "icd_code": r.get::<_, String>(1),
                    "name": r.get::<_, String>(2),
                })
            })
            .collect(),
    ))
}

/// Колонки списка диагнозов: сам диагноз + ФИО пациента + врач + название болезни.
pub const DIAG_COLS: &str = "pd.id, pd.patient_id, pd.disease_id, pd.doctor_id, \
     pd.diagnosis_date, pd.notes, pd.active, \
     p.last_name, p.first_name, p.middle_name, \
     d.last_name AS doc_last, d.first_name AS doc_first, d.middle_name AS doc_middle, \
     dis.name AS disease_name, dis.icd_code";

#[derive(serde::Serialize)]
pub struct Diagnosis {
    pub id: i32,
    pub patient_id: i32,
    pub disease_id: i32,
    pub doctor_id: Option<i32>,
    #[serde(serialize_with = "ser_date")]
    pub diagnosis_date: NaiveDate,
    pub notes: Option<String>,
    pub active: bool,
    // производные поля для UI (не столбцы таблицы)
    pub patient_name: String,
    pub doctor_name: Option<String>,
    pub disease_name: String,
    pub icd_code: String,
}

fn fio(last: &str, first: &str, middle: Option<&str>) -> String {
    match middle {
        Some(m) if !m.trim().is_empty() => format!("{last} {first} {}", m.trim()),
        _ => format!("{last} {first}"),
    }
}

fn row_diagnosis(row: &Row) -> Diagnosis {
    let last: String = row.get(7);
    let first: String = row.get(8);
    let middle: Option<String> = row.get(9);
    let doc_last: Option<String> = row.get(10);
    let doc_first: Option<String> = row.get(11);
    let doc_middle: Option<String> = row.get(12);
    Diagnosis {
        id: row.get(0),
        patient_id: row.get(1),
        disease_id: row.get(2),
        doctor_id: row.get(3),
        diagnosis_date: row.get(4),
        notes: row.get(5),
        active: row.get::<_, i16>(6) != 0,
        patient_name: fio(&last, &first, middle.as_deref()),
        doctor_name: doc_last
            .zip(doc_first)
            .map(|(l, f)| fio(&l, &f, doc_middle.as_deref())),
        disease_name: row.get(13),
        icd_code: row.get(14),
    }
}

#[derive(Deserialize)]
struct DiagnosisBody {
    patient_id: Option<i32>,
    disease_id: Option<i32>,
    doctor_id: Option<i32>,
    #[serde(default, deserialize_with = "de_date_opt")]
    diagnosis_date: Option<NaiveDate>,
    notes: Option<String>,
}

/// Дата в JSON может быть строкой yyyy-mm-dd, null или пустой строкой.
fn de_date_opt<'de, D: serde::Deserializer<'de>>(d: D) -> Result<Option<NaiveDate>, D::Error> {
    let v: Option<String> = Option::deserialize(d)?;
    match v {
        None => Ok(None),
        Some(s) if s.trim().is_empty() => Ok(None),
        Some(s) => NaiveDate::parse_from_str(&s, "%Y-%m-%d")
            .map(Some)
            .map_err(|_| serde::de::Error::custom("дата в формате yyyy-mm-dd")),
    }
}

/// Список диагнозов. `patient_id` — фильтр по пациенту (для карточки пациента).
pub async fn diagnoses_list(
    State(state): State<AppState>,
    headers: HeaderMap,
    Query(q): Query<DiagQuery>,
) -> Result<Json<Vec<Diagnosis>>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;

    let mut sql = format!(
        "SELECT {DIAG_COLS} FROM patient_diagnoses pd \
         JOIN patients p ON p.id = pd.patient_id \
         JOIN diseases dis ON dis.id = pd.disease_id \
         LEFT JOIN doctors d ON d.id = pd.doctor_id"
    );
    let mut conds: Vec<String> = Vec::new();
    if q.include_inactive.unwrap_or(false) {
        // без фильтра по active
    } else {
        conds.push("pd.active = 1".to_string());
    }
    if let Some(pid) = q.patient_id {
        conds.push(format!("pd.patient_id = {pid}"));
    }
    if !conds.is_empty() {
        sql.push_str(" WHERE ");
        sql.push_str(&conds.join(" AND "));
    }
    sql.push_str(" ORDER BY pd.diagnosis_date DESC, pd.id DESC");

    let rows = client.query(&sql, EMPTY_PARAMS).await?;
    Ok(Json(rows.iter().map(row_diagnosis).collect()))
}

#[derive(Deserialize)]
pub struct DiagQuery {
    pub include_inactive: Option<bool>,
    pub patient_id: Option<i32>,
}

pub async fn diagnosis_get(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<Diagnosis>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;
    let row = fetch_row(
        &client,
        &format!(
            "SELECT {DIAG_COLS} FROM patient_diagnoses pd \
             JOIN patients p ON p.id = pd.patient_id \
             JOIN diseases dis ON dis.id = pd.disease_id \
             LEFT JOIN doctors d ON d.id = pd.doctor_id \
             WHERE pd.id = $1"
        ),
        id,
    )
    .await?;
    Ok(Json(row_diagnosis(&row)))
}

pub async fn diagnosis_create(
    State(state): State<AppState>,
    headers: HeaderMap,
    body: Bytes,
) -> Result<(StatusCode, Json<Diagnosis>), ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin", "doctor"])?;
    let client = user_client(&state, &s).await?;
    let b: DiagnosisBody = parse_json(&body)?;

    let patient_id = b
        .patient_id
        .ok_or_else(|| ApiError::bad_request("Не указан пациент"))?;
    let disease_id = b
        .disease_id
        .ok_or_else(|| ApiError::bad_request("Не указано заболевание"))?;

    // Врач может ставить диагнозы только своим пациентам: проверяем по RLS —
    // невидимая запись = 404/403 (см.patients в state::ensure_row).
    ensure_row(&client, "patients", patient_id).await?;
    ensure_row(&client, "diseases", disease_id).await?;

    // doctor_id: если не передан — берём запись врача из users (get_my_doctor_id()).
    let doctor_id = match b.doctor_id {
        Some(d) => Some(d),
        None => client
            .query_opt("SELECT get_my_doctor_id()", EMPTY_PARAMS)
            .await?
            .map(|r| r.get::<_, Option<i32>>(0))
            .flatten(),
    };
    let date = b.diagnosis_date.unwrap_or_else(|| {
        // CURRENT_DATE на стороне БД — запросим его, чтобы не зависеть от TZ Rust
        chrono::Local::now().date_naive()
    });
    let notes = b.notes.filter(|n| !n.trim().is_empty());

    let row = client
        .query_opt(
            "INSERT INTO patient_diagnoses (patient_id, disease_id, doctor_id, diagnosis_date, notes) \
             VALUES ($1, $2, $3, $4, $5) RETURNING id",
            &[&patient_id, &disease_id, &doctor_id, &date, &notes.as_deref()],
        )
        .await
        .map_err(|e| ApiError::from(e))?;

    let new_id: i32 = match row {
        Some(r) => r.get(0),
        None => return Err(ApiError::Db("Не удалось создать диагноз".into())),
    };

    let full = fetch_row(
        &client,
        &format!(
            "SELECT {DIAG_COLS} FROM patient_diagnoses pd \
             JOIN patients p ON p.id = pd.patient_id \
             JOIN diseases dis ON dis.id = pd.disease_id \
             LEFT JOIN doctors d ON d.id = pd.doctor_id \
             WHERE pd.id = $1"
        ),
        new_id,
    )
    .await?;
    Ok((StatusCode::CREATED, Json(row_diagnosis(&full))))
}

pub async fn diagnosis_update(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
    body: Bytes,
) -> Result<Json<Diagnosis>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin", "doctor"])?;
    let client = user_client(&state, &s).await?;
    let b: DiagnosisBody = parse_json(&body)?;

    let disease_id = b
        .disease_id
        .ok_or_else(|| ApiError::bad_request("Не указано заболевание"))?;
    ensure_row(&client, "diseases", disease_id).await?;

    // Пациента менять нельзя (диагноз «принадлежит» пациенту) — только болезнь/дату/примечания.
    let notes = b.notes.filter(|n| !n.trim().is_empty());

    let row = client
        .query_opt(
            "UPDATE patient_diagnoses SET disease_id = $1, diagnosis_date = $2, notes = $3 \
             WHERE id = $4 RETURNING id",
            &[&disease_id, &b.diagnosis_date, &notes.as_deref(), &id],
        )
        .await?;

    if row.is_none() {
        // RLS: строка не видна (чужой пациент) либо запись не существует
        return Err(ApiError::NotFound("Диагноз не найден".into()));
    }

    let full = fetch_row(
        &client,
        &format!(
            "SELECT {DIAG_COLS} FROM patient_diagnoses pd \
             JOIN patients p ON p.id = pd.patient_id \
             JOIN diseases dis ON dis.id = pd.disease_id \
             LEFT JOIN doctors d ON d.id = pd.doctor_id \
             WHERE pd.id = $1"
        ),
        id,
    )
    .await?;
    Ok(Json(row_diagnosis(&full)))
}

pub async fn diagnosis_delete(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin", "doctor"])?;
    let client = user_client(&state, &s).await?;
    ensure_row(&client, "patient_diagnoses", id).await?;
    client
        .execute("CALL pr_soft_delete('patient_diagnoses', $1)", &[&id])
        .await?;
    Ok(Json(json!({ "ok": true })))
}

pub async fn diagnosis_restore(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    ensure_row(&client, "patient_diagnoses", id).await?;
    client
        .execute("CALL pr_restore('patient_diagnoses', $1)", &[&id])
        .await?;
    Ok(Json(json!({ "ok": true })))
}