use axum::extract::State;
use axum::http::header;
use axum::http::HeaderMap;
use axum::response::IntoResponse;
use axum::Json;
use bytes::Bytes;
use serde::Deserialize;
use serde_json::json;
use uuid::Uuid;

use crate::error::ApiError;
use crate::state::{cookie_token, parse_json, session_from_headers, AppState, Session};

#[derive(Deserialize)]
struct LoginBody {
    username: String,
    password: String,
}

const BAD_CREDENTIALS: &str = "Неверный логин или пароль";

pub async fn login(
    State(state): State<AppState>,
    body: Bytes,
) -> Result<impl IntoResponse, ApiError> {
    let body: LoginBody = parse_json(&body)?;
    let username = body.username.trim().to_string();
    if username.is_empty() || body.password.is_empty() {
        return Err(ApiError::unauthorized_msg(BAD_CREDENTIALS));
    }
    let client = state
        .service
        .get()
        .await
        .map_err(|e| ApiError::Db(e.to_string()))?;
    let row = match client
        .query_opt(
            "SELECT username, password_hash, role, active FROM users WHERE username = $1",
            &[&username],
        )
        .await
    {
        Ok(Some(r)) => r,
        Ok(None) => return Err(ApiError::unauthorized_msg(BAD_CREDENTIALS)),
        Err(e) => return Err(e.into()),
    };
    let hash: String = row.get(1);
    let role: String = row.get(2);
    let active: i16 = row.get(3);
    let ok = bcrypt::verify(&body.password, &hash)
        .map_err(|_| ApiError::unauthorized_msg(BAD_CREDENTIALS))?;
    if active != 1 || !ok {
        return Err(ApiError::unauthorized_msg(BAD_CREDENTIALS));
    }
    client
        .execute("UPDATE users SET last_login = now() WHERE username = $1", &[&username])
        .await?;
    let token = Uuid::new_v4().simple().to_string();
    state.sessions.insert(
        token.clone(),
        Session {
            username: username.clone(),
            role: role.clone(),
            password: body.password.clone(),
        },
    );
    let cookie = format!("bd_session={token}; Path=/; HttpOnly; SameSite=Lax; Max-Age=28800");
    Ok((
        [(header::SET_COOKIE, cookie)],
        Json(json!({ "username": username, "role": role })),
    ))
}

pub async fn logout(State(state): State<AppState>, headers: HeaderMap) -> impl IntoResponse {
    if let Some(token) = cookie_token(&headers) {
        state.sessions.remove(&token);
    }
    (
        [
            (
                header::SET_COOKIE,
                "bd_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0".to_string(),
            ),
        ],
        Json(json!({ "ok": true })),
    )
}

pub async fn me(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<Json<serde_json::Value>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    Ok(Json(json!({ "username": s.username, "role": s.role })))
}
