mod auth;
mod departments;
mod diagnoses;
mod doctors;
mod error;
mod patients;
mod specializations;
mod state;

use axum::routing::{get, post};
use axum::Router;
use state::AppState;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("info")),
        )
        .init();

    let state = AppState::new().await?;

    let static_dir =
        std::env::var("STATIC_DIR").unwrap_or_else(|_| "/home/ker/bd_project/work6_webapp/frontend".into());

    let app = Router::new()
        .route("/api/login", post(auth::login))
        .route("/api/logout", post(auth::logout))
        .route("/api/me", get(auth::me))
        .route(
            "/api/departments",
            get(departments::departments_list).post(departments::department_create),
        )
        .route(
            "/api/departments/{id}",
            get(departments::department_get)
                .put(departments::department_update)
                .delete(departments::department_delete),
        )
        .route(
            "/api/departments/{id}/restore",
            post(departments::department_restore),
        )
        .route(
            "/api/doctors",
            get(doctors::doctors_list).post(doctors::doctor_create),
        )
        .route(
            "/api/doctors/{id}",
            get(doctors::doctor_get)
                .put(doctors::doctor_update)
                .delete(doctors::doctor_delete),
        )
        .route("/api/doctors/{id}/restore", post(doctors::doctor_restore))
        .route(
            "/api/patients",
            get(patients::patients_list).post(patients::patient_create),
        )
        .route(
            "/api/patients/{id}",
            get(patients::patient_get)
                .put(patients::patient_update)
                .delete(patients::patient_delete),
        )
        .route("/api/patients/{id}/restore", post(patients::patient_restore))
        .route(
            "/api/patients/{id}/passport",
            post(patients::patient_set_passport),
        )
        .route("/api/specializations", get(specializations::specializations_list))
        .route("/api/diseases", get(diagnoses::diseases_list))
        .route(
            "/api/diagnoses",
            get(diagnoses::diagnoses_list).post(diagnoses::diagnosis_create),
        )
        .route(
            "/api/diagnoses/{id}",
            get(diagnoses::diagnosis_get)
                .put(diagnoses::diagnosis_update)
                .delete(diagnoses::diagnosis_delete),
        )
        .route(
            "/api/diagnoses/{id}/restore",
            post(diagnoses::diagnosis_restore),
        )
        .fallback_service(tower_http::services::ServeDir::new(static_dir.clone()))
        .with_state(state);

    let host = std::env::var("HOST").unwrap_or_else(|_| "0.0.0.0".into());
    let port: u16 = std::env::var("PORT").ok().and_then(|p| p.parse().ok()).unwrap_or(8080);
    let listener = tokio::net::TcpListener::bind((host.as_str(), port)).await?;
    tracing::info!("backend запущен: http://localhost:{port}");
    axum::serve(listener, app).await?;
    Ok(())
}
