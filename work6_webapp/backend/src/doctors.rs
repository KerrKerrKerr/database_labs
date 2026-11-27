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
    de_opt_date, ensure_row, fetch_row, parse_json, require_role, ser_date,
    session_from_headers, user_client, AppState, ListQuery, EMPTY_PARAMS,
};

// salary::float8 — NUMERIC в postgres-types 0.2.14 декодируется в f64 только через FLOAT8
// (чтение). На ПИСЬМЕ salary передаём как $n::float8: без каста сервер выводит тип
// параметра из контекста колонки (numeric), а Option<f64> в NUMERIC не сериализуется
// («cannot convert between the Rust type Option<f64> and the Postgres type numeric»).
// float8→numeric в контексте назначения — implicit assignment-cast (проверено PREPARE).
const DOCTOR_COLS: &str = "id, first_name, last_name, middle_name, spec_id, department_id, \
                           phone, email, hire_date, salary::float8, active";

#[derive(serde::Serialize)]
pub struct Doctor {
    pub id: i32,
    pub first_name: String,
    pub last_name: String,
    pub middle_name: Option<String>,
    pub spec_id: Option<i32>,
    pub department_id: Option<i32>,
    pub phone: Option<String>,
    pub email: Option<String>,
    #[serde(serialize_with = "ser_date")]
    pub hire_date: NaiveDate,
    pub salary: Option<f64>,
    pub active: bool,
}

fn row_doctor(row: &Row) -> Doctor {
    Doctor {
        id: row.get(0),
        first_name: row.get(1),
        last_name: row.get(2),
        middle_name: row.get(3),
        spec_id: row.get(4),
        department_id: row.get(5),
        phone: row.get(6),
        email: row.get(7),
        hire_date: row.get(8),
        salary: row.get(9),
        active: row.get::<_, i16>(10) != 0,
    }
}

#[derive(Deserialize)]
struct DoctorBody {
    first_name: Option<String>,
    last_name: Option<String>,
    middle_name: Option<String>,
    spec_id: Option<i32>,
    department_id: Option<i32>,
    phone: Option<String>,
    email: Option<String>,
    #[serde(default, deserialize_with = "de_opt_date")]
    hire_date: Option<NaiveDate>,
    salary: Option<f64>,
}

pub async fn doctors_list(
    State(state): State<AppState>,
    headers: HeaderMap,
    Query(q): Query<ListQuery>,
) -> Result<Json<Vec<Doctor>>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;
    let sql = if q.include_inactive.unwrap_or(false) {
        format!("SELECT {DOCTOR_COLS} FROM doctors ORDER BY last_name, first_name")
    } else {
        format!(
            "SELECT {DOCTOR_COLS} FROM doctors WHERE active = 1 ORDER BY last_name, first_name"
        )
    };
    let rows = client.query(&sql, EMPTY_PARAMS).await?;
    Ok(Json(rows.iter().map(row_doctor).collect()))
}

pub async fn doctor_get(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<Doctor>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;
    let row = fetch_row(
        &client,
        &format!("SELECT {DOCTOR_COLS} FROM doctors WHERE id = $1"),
        id,
    )
    .await?;
    Ok(Json(row_doctor(&row)))
}

fn validate_names(b: &DoctorBody) -> Result<(String, String), ApiError> {
    let first = non_empty(b.first_name.as_deref(), "Имя")?;
    let last = non_empty(b.last_name.as_deref(), "Фамилия")?;
    Ok((first, last))
}

pub async fn doctor_create(
    State(state): State<AppState>,
    headers: HeaderMap,
    body: Bytes,
) -> Result<(StatusCode, Json<Doctor>), ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    let b: DoctorBody = parse_json(&body)?;
    let (first, last) = validate_names(&b)?;
    let row = client
        .query_one(
            &format!(
                "INSERT INTO doctors (first_name, last_name, middle_name, spec_id, department_id, \
                 phone, email, hire_date, salary) \
                 VALUES ($1, $2, $3, $4, $5, $6, $7, COALESCE($8, CURRENT_DATE), $9::float8) \
                 RETURNING {DOCTOR_COLS}"
            ),
            &[
                &first,
                &last,
                &b.middle_name,
                &b.spec_id,
                &b.department_id,
                &b.phone,
                &b.email,
                &b.hire_date,
                &b.salary,
            ],
        )
        .await?;
    Ok((StatusCode::CREATED, Json(row_doctor(&row))))
}

pub async fn doctor_update(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
    body: Bytes,
) -> Result<Json<Doctor>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    let b: DoctorBody = parse_json(&body)?;
    let (first, last) = validate_names(&b)?;
    let row = match client
        .query_opt(
            &format!(
                "UPDATE doctors SET \
                 first_name = $1, last_name = $2, middle_name = $3, spec_id = $4, \
                 department_id = $5, phone = $6, email = $7, \
                 hire_date = COALESCE($8, CURRENT_DATE), salary = $9::float8 \
                 WHERE id = $10 RETURNING {DOCTOR_COLS}"
            ),
            &[
                &first,
                &last,
                &b.middle_name,
                &b.spec_id,
                &b.department_id,
                &b.phone,
                &b.email,
                &b.hire_date,
                &b.salary,
                &id,
            ],
        )
        .await
    {
        Ok(Some(r)) => r,
        Ok(None) => return Err(ApiError::NotFound("Запись не найдена".into())),
        Err(e) => return Err(e.into()),
    };
    Ok(Json(row_doctor(&row)))
}

pub async fn doctor_delete(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    ensure_row(&client, "doctors", id).await?;
    client.execute("CALL pr_soft_delete('doctors', $1)", &[&id]).await?;
    Ok(Json(json!({ "ok": true })))
}

pub async fn doctor_restore(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    ensure_row(&client, "doctors", id).await?;
    client.execute("CALL pr_restore('doctors', $1)", &[&id]).await?;
    Ok(Json(json!({ "ok": true })))
}

fn non_empty(v: Option<&str>, field: &str) -> Result<String, ApiError> {
    v.map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_string)
        .ok_or_else(|| ApiError::bad_request(format!("{field} не может быть пустым")))
}
