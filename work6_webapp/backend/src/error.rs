use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::Json;
use serde_json::json;
use std::error::Error as StdError;
use tokio_postgres::Error as PgError;

#[derive(Debug)]
pub enum ApiError {
    BadRequest(String),
    Unauthorized(String),
    Forbidden(String),
    NotFound(String),
    Db(String),
}

impl ApiError {
    pub fn bad_request(msg: impl Into<String>) -> Self {
        Self::BadRequest(msg.into())
    }
    pub fn unauthorized() -> Self {
        Self::Unauthorized("Не авторизован".into())
    }
    pub fn unauthorized_msg(msg: impl Into<String>) -> Self {
        Self::Unauthorized(msg.into())
    }
    pub fn forbidden() -> Self {
        Self::Forbidden("Недостаточно прав".into())
    }
}

impl std::fmt::Display for ApiError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{self:?}")
    }
}

impl std::error::Error for ApiError {}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let (status, msg) = match &self {
            ApiError::BadRequest(m) => (StatusCode::BAD_REQUEST, m.clone()),
            ApiError::Unauthorized(m) => (StatusCode::UNAUTHORIZED, m.clone()),
            ApiError::Forbidden(m) => (StatusCode::FORBIDDEN, m.clone()),
            ApiError::NotFound(m) => (StatusCode::NOT_FOUND, m.clone()),
            ApiError::Db(m) => (StatusCode::INTERNAL_SERVER_ERROR, m.clone()),
        };
        (status, Json(json!({ "error": msg }))).into_response()
    }
}

impl From<PgError> for ApiError {
    fn from(e: PgError) -> Self {
        if let Some(db) = e.as_db_error() {
            return match db.code().code() {
                "23503" => {
                    ApiError::BadRequest(
                        "Ссылается несуществующая запись (врач, отделение или специальность)".into(),
                    )
                }
                "P0001" => ApiError::NotFound(db.message().to_string()),
                _ => ApiError::Db(db.message().to_string()),
            };
        }
        let mut msg = e.to_string();
        if let Some(s) = e.source() {
            msg.push_str(" | ");
            msg.push_str(&s.to_string());
        }
        ApiError::Db(msg)
    }
}
