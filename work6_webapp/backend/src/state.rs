use std::sync::Arc;

use chrono::NaiveDate;
use dashmap::DashMap;
use serde::Deserialize;

use deadpool_postgres::{Manager, Object, Pool};
use tokio_postgres::types::ToSql;
use tokio_postgres::{Client, NoTls, Row, Config};

use crate::error::ApiError;

#[derive(Clone)]
pub struct AppState {
    pub service: Pool,
    pub sessions: Arc<DashMap<String, Session>>,
    pub pools: Arc<DashMap<String, Pool>>,
}

#[derive(Clone)]
pub struct Session {
    pub username: String,
    pub role: String,
    pub password: String,
}

pub const EMPTY_PARAMS: &[&(dyn ToSql + Sync)] = &[];

#[derive(serde::Deserialize)]
pub struct ListQuery {
    pub include_inactive: Option<bool>,
}

fn env_or(key: &str, default: &str) -> String {
    std::env::var(key).unwrap_or_else(|_| default.into())
}

fn base_config() -> Config {
    let mut cfg = Config::new();
    cfg.host(&env_or("PG_HOST", "127.0.0.1"));
    cfg.port(env_or("PG_PORT", "5432").parse().unwrap_or(5432));
    cfg.dbname(&env_or("PG_DB", "hospital"));
    cfg
}

fn build_pool(cfg: &Config) -> Result<Pool, deadpool_postgres::BuildError> {
    Pool::builder(Manager::new(cfg.clone(), NoTls)).max_size(8).build()
}

impl AppState {
    pub async fn new() -> Result<Self, ApiError> {
        let mut cfg = base_config();
        cfg.user(&env_or("PG_ADMIN_USER", "admin"));
        cfg.password(env_or("PG_ADMIN_PASSWORD", "Admin2026!").as_str());
        let service = build_pool(&cfg).map_err(|e| ApiError::Db(e.to_string()))?;
        Ok(Self {
            service,
            sessions: Arc::new(DashMap::new()),
            pools: Arc::new(DashMap::new()),
        })
    }
}

pub fn cookie_token(headers: &axum::http::HeaderMap) -> Option<String> {
    headers
        .get(axum::http::header::COOKIE)
        .and_then(|v| v.to_str().ok())
        .and_then(|line| {
            line.split(';')
                .map(str::trim)
                .find_map(|kv| kv.strip_prefix("bd_session="))
        })
        .filter(|t| !t.is_empty())
        .map(str::to_string)
}

pub fn session_from_headers(
    state: &AppState,
    headers: &axum::http::HeaderMap,
) -> Result<Session, ApiError> {
    let token = cookie_token(headers).ok_or_else(ApiError::unauthorized)?;
    state
        .sessions
        .get(&token)
        .map(|s| s.value().clone())
        .ok_or_else(ApiError::unauthorized)
}

pub fn require_role(s: &Session, allowed: &[&str]) -> Result<(), ApiError> {
    if allowed.iter().any(|r| *r == s.role) {
        Ok(())
    } else {
        Err(ApiError::forbidden())
    }
}

pub async fn user_client(state: &AppState, s: &Session) -> Result<Object, ApiError> {
    let pool = if let Some(p) = state.pools.get(&s.username) {
        p.value().clone()
    } else {
        let mut cfg = base_config();
        cfg.user(&s.username);
        cfg.password(s.password.as_str());
        let pool = build_pool(&cfg).map_err(|e| ApiError::Db(e.to_string()))?;
        state.pools.entry(s.username.clone()).or_insert(pool).value().clone()
    };
    pool.get().await.map_err(|e| ApiError::Db(e.to_string()))
}

pub async fn fetch_row(client: &Client, sql: &str, id: i32) -> Result<Row, ApiError> {
    match client.query_opt(sql, &[&id]).await {
        Ok(Some(row)) => Ok(row),
        Ok(None) => Err(ApiError::NotFound("Запись не найдена".into())),
        Err(e) => Err(e.into()),
    }
}

pub async fn ensure_row(client: &Client, table: &str, id: i32) -> Result<(), ApiError> {
    match client
        .query_opt(&format!("SELECT 1 FROM {table} WHERE id = $1"), &[&id])
        .await
    {
        Ok(Some(_)) => Ok(()),
        Ok(None) => Err(ApiError::NotFound("Запись не найдена".into())),
        Err(e) => Err(e.into()),
    }
}

pub fn parse_json<T: serde::de::DeserializeOwned>(body: &[u8]) -> Result<T, ApiError> {
    serde_json::from_slice(body).map_err(|e| ApiError::BadRequest(format!("Некорректный JSON: {e}")))
}

pub fn ser_date<S: serde::Serializer>(d: &NaiveDate, s: S) -> Result<S::Ok, S::Error> {
    s.serialize_str(&d.format("%Y-%m-%d").to_string())
}

pub fn de_date<'de, D: serde::Deserializer<'de>>(d: D) -> Result<NaiveDate, D::Error> {
    let v = String::deserialize(d)?;
    NaiveDate::parse_from_str(&v, "%Y-%m-%d")
        .map_err(|_| serde::de::Error::custom("дата в формате yyyy-mm-dd"))
}

pub fn de_opt_date<'de, D: serde::Deserializer<'de>>(d: D) -> Result<Option<NaiveDate>, D::Error> {
    let v: Option<String> = Option::deserialize(d)?;
    match v {
        None => Ok(None),
        Some(s) if s.trim().is_empty() => Ok(None),
        Some(s) => NaiveDate::parse_from_str(&s, "%Y-%m-%d")
            .map(Some)
            .map_err(|_| serde::de::Error::custom("дата в формате yyyy-mm-dd")),
    }
}
