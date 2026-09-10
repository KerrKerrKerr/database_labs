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
    de_date, ensure_row, fetch_row, parse_json, require_role, ser_date, session_from_headers,
    user_client, AppState, ListQuery, EMPTY_PARAMS,
};

pub const PATIENT_COLS: &str = "id, first_name, last_name, middle_name, birth_date, phone, email, \
                                insurance, doctor_id, active, \
                                CASE WHEN current_user = 'admin' AND passport_number IS NOT NULL \
                                     THEN fn_get_passport(id) END AS passport_plain";

#[derive(serde::Serialize)]
pub struct Patient {
    pub id: i32,
    pub first_name: String,
    pub last_name: String,
    pub middle_name: Option<String>,
    #[serde(serialize_with = "ser_date")]
    pub birth_date: NaiveDate,
    pub phone: Option<String>,
    pub email: Option<String>,
    pub insurance: Option<String>,
    pub doctor_id: Option<i32>,
    pub active: bool,
    pub passport_plain: Option<String>,
}

fn row_patient(row: &Row) -> Patient {
    Patient {
        id: row.get(0),
        first_name: row.get(1),
        last_name: row.get(2),
        middle_name: row.get(3),
        birth_date: row.get(4),
        phone: row.get(5),
        email: row.get(6),
        insurance: row.get(7),
        doctor_id: row.get(8),
        active: row.get::<_, i16>(9) != 0,
        passport_plain: row.get(10),
    }
}

#[derive(Deserialize)]
struct PatientBody {
    first_name: Option<String>,
    last_name: Option<String>,
    middle_name: Option<String>,
    #[serde(deserialize_with = "de_date")]
    birth_date: NaiveDate,
    phone: Option<String>,
    email: Option<String>,
    insurance: Option<String>,
    doctor_id: Option<i32>,
}

#[derive(Deserialize)]
struct PassportBody {
    passport: Option<String>,
}

pub async fn patients_list(
    State(state): State<AppState>,
    headers: HeaderMap,
    Query(q): Query<ListQuery>,
) -> Result<Json<Vec<Patient>>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;
    let sql = if q.include_inactive.unwrap_or(false) {
        format!("SELECT {PATIENT_COLS} FROM patients ORDER BY last_name, first_name")
    } else {
        format!(
            "SELECT {PATIENT_COLS} FROM patients WHERE active = 1 ORDER BY last_name, first_name"
        )
    };
    let rows = client.query(&sql, EMPTY_PARAMS).await?;
    Ok(Json(rows.iter().map(row_patient).collect()))
}

pub async fn patient_get(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<Patient>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;
    let row = fetch_row(
        &client,
        &format!("SELECT {PATIENT_COLS} FROM patients WHERE id = $1"),
        id,
    )
    .await?;
    Ok(Json(row_patient(&row)))
}

fn validate_names(b: &PatientBody) -> Result<(String, String), ApiError> {
    let first = non_empty(b.first_name.as_deref(), "Имя")?;
    let last = non_empty(b.last_name.as_deref(), "Фамилия")?;
    Ok((first, last))
}

pub async fn patient_create(
    State(state): State<AppState>,
    headers: HeaderMap,
    body: Bytes,
) -> Result<(StatusCode, Json<Patient>), ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    let b: PatientBody = parse_json(&body)?;
    let (first, last) = validate_names(&b)?;
    let row = client
        .query_one(
            &format!(
                "INSERT INTO patients (first_name, last_name, middle_name, birth_date, \
                 phone, email, insurance, doctor_id) \
                 VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING {PATIENT_COLS}"
            ),
            &[
                &first,
                &last,
                &b.middle_name,
                &b.birth_date,
                &b.phone,
                &b.email,
                &b.insurance,
                &b.doctor_id,
            ],
        )
        .await?;
    Ok((StatusCode::CREATED, Json(row_patient(&row))))
}

pub async fn patient_update(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
    body: Bytes,
) -> Result<Json<Patient>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    let b: PatientBody = parse_json(&body)?;
    let (first, last) = validate_names(&b)?;
    let row = match client
        .query_opt(
            &format!(
                "UPDATE patients SET \
                 first_name = $1, last_name = $2, middle_name = $3, birth_date = $4, \
                 phone = $5, email = $6, insurance = $7, doctor_id = $8 \
                 WHERE id = $9 RETURNING {PATIENT_COLS}"
            ),
            &[
                &first,
                &last,
                &b.middle_name,
                &b.birth_date,
                &b.phone,
                &b.email,
                &b.insurance,
                &b.doctor_id,
                &id,
            ],
        )
        .await
    {
        Ok(Some(r)) => r,
        Ok(None) => return Err(ApiError::NotFound("Запись не найдена".into())),
        Err(e) => return Err(e.into()),
    };
    Ok(Json(row_patient(&row)))
}

pub async fn patient_delete(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin", "doctor"])?;
    let client = user_client(&state, &s).await?;
    ensure_row(&client, "patients", id).await?;
    client.execute("CALL pr_soft_delete('patients', $1)", &[&id]).await?;
    Ok(Json(json!({ "ok": true })))
}

pub async fn patient_restore(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    ensure_row(&client, "patients", id).await?;
    client.execute("CALL pr_restore('patients', $1)", &[&id]).await?;
    Ok(Json(json!({ "ok": true })))
}

pub async fn patient_set_passport(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
    body: Bytes,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin", "doctor"])?;
    let client = user_client(&state, &s).await?;
    let b: PassportBody = parse_json(&body)?;
    let passport = b.passport.unwrap_or_default().trim().to_string();
    if passport.len() != 10 || !passport.chars().all(|c| c.is_ascii_digit()) {
        return Err(ApiError::bad_request(
            "Номер паспорта должен состоять из 10 цифр",
        ));
    }
    ensure_row(&client, "patients", id).await?;
    client
        .execute("CALL pr_set_passport($1, $2)", &[&id, &passport])
        .await?;
    Ok(Json(json!({ "ok": true })))
}

fn non_empty(v: Option<&str>, field: &str) -> Result<String, ApiError> {
    v.map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_string)
        .ok_or_else(|| ApiError::bad_request(format!("{field} не может быть пустым")))
}
