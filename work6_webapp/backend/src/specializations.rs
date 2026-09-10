use axum::extract::State;
use axum::http::HeaderMap;
use axum::Json;
use serde_json::json;

use crate::error::ApiError;
use crate::state::{session_from_headers, user_client, AppState, EMPTY_PARAMS};

pub async fn specializations_list(
    State(state): State<AppState>,
    headers: HeaderMap,
) -> Result<Json<Vec<serde_json::Value>>, ApiError> {
    let s = session_from_headers(&state, &headers)?;
    let client = user_client(&state, &s).await?;
    let rows = client
        .query(
            "SELECT id, name FROM specializations WHERE active = 1 ORDER BY id",
            EMPTY_PARAMS,
        )
        .await?;
    Ok(Json(
        rows.iter()
            .map(|r| json!({ "id": r.get::<_, i32>(0), "name": r.get::<_, String>(1) }))
            .collect(),
    ))
}
