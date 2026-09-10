use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use axum::http::HeaderMap;
use axum::Json;
use bytes::Bytes;
use serde::Deserialize;
use serde_json::json;
use tokio_postgres::Row;

use crate::error::ApiError;
use crate::state::{
    ensure_row, fetch_row, parse_json, require_role, session_from_headers, user_client,
    AppState, ListQuery, EMPTY_PARAMS,
};

#[derive(serde::Serialize)]
pub struct Department {
    pub id: i32,
    pub name: String,
    pub active: bool,
}

fn row_department(row: &Row) -> Department {
    Department {
        id: row.get(0),
        name: row.get(1),
        active: row.get::<_, i16>(2) != 0,
    }
}

#[derive(Deserialize)]
struct DeptBody {
    name: Option<String>,
}

pub async fn departments_list(
    State(state): State<AppState>,
    headers: HeaderMap,
    Query(q): Query<ListQuery>,
) -> Result<Json<Vec<Department>>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;
    let sql = if q.include_inactive.unwrap_or(false) {
        "SELECT id, name, active FROM departments ORDER BY id"
    } else {
        "SELECT id, name, active FROM departments WHERE active = 1 ORDER BY id"
    };
    let rows = client.query(sql, EMPTY_PARAMS).await?;
    Ok(Json(rows.iter().map(row_department).collect()))
}

pub async fn department_get(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<Department>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;
    let row = fetch_row(&client, "SELECT id, name, active FROM departments WHERE id = $1", id).await?;
    Ok(Json(row_department(&row)))
}

pub async fn department_create(
    State(state): State<AppState>,
    headers: HeaderMap,
    body: Bytes,
) -> Result<(StatusCode, Json<Department>), ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    let b: DeptBody = parse_json(&body)?;
    let name = non_empty(b.name.as_deref(), "Наименование")?;
    let row = client
        .query_one(
            "INSERT INTO departments (name) VALUES ($1) RETURNING id, name, active",
            &[&name],
        )
        .await?;
    Ok((StatusCode::CREATED, Json(row_department(&row))))
}

pub async fn department_update(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
    body: Bytes,
) -> Result<Json<Department>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    let b: DeptBody = parse_json(&body)?;
    let name = non_empty(b.name.as_deref(), "Наименование")?;
    let row = match client
        .query_opt(
            "UPDATE departments SET name = $1 WHERE id = $2 RETURNING id, name, active",
            &[&name, &id],
        )
        .await
    {
        Ok(Some(r)) => r,
        Ok(None) => return Err(ApiError::NotFound("Запись не найдена".into())),
        Err(e) => return Err(e.into()),
    };
    Ok(Json(row_department(&row)))
}

pub async fn department_delete(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    ensure_row(&client, "departments", id).await?;
    client
        .execute("CALL pr_soft_delete('departments', $1)", &[&id])
        .await?;
    Ok(Json(json!({ "ok": true })))
}

pub async fn department_restore(
    State(state): State<AppState>,
    headers: HeaderMap,
    Path(id): Path<i32>,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    require_role(&s, &["admin"])?;
    let client = user_client(&state, &s).await?;
    ensure_row(&client, "departments", id).await?;
    client.execute("CALL pr_restore('departments', $1)", &[&id]).await?;
    Ok(Json(json!({ "ok": true })))
}

fn non_empty(v: Option<&str>, field: &str) -> Result<String, ApiError> {
    v.map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_string)
        .ok_or_else(|| ApiError::bad_request(format!("{field} не может быть пустым")))
}
