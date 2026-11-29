# CarHub: DevOps project sheet

Individual end-of-module project, DevOps, Licence 3 DSI. Repository: [YasserYG8/SOA-](https://github.com/YasserYG8/SOA-).
Application: a car showroom (Spring Boot 3 / Java 21 APIs, Angular 20, MySQL 8.4, JWT). Only the chain around it is graded.

## 1. Architecture

```text
 developer ── PR ──▶ CI (ci.yml): check-project → tests (Java 21/23) + frontend build (Node 20/22)
                                 → docker build ×3 (non-root check) → compose-smoke   [main protected: 11 checks]
     │
     └── git tag vX.Y.Z ──▶ Release (release.yml): publish ×3 → ghcr.io/yasseryg8/carhub-*:vX.Y.Z (never rebuilt)
                                                 → deploy-staging: health check, auto-rollback

 Staging / local stack (Compose):
   browser ──▶ frontend :8080 (nginx, non-root) ──┬─ /api, /brand ──▶ cars-api  :8082 ─┐
              the ONLY published port              └─ /auth/*      ──▶ users-api :8081 ─┴─▶ mysql (private, volume)
   profile "monitoring": nginx-exporter + Prometheus (4 alert rules) + Grafana dashboard, on 127.0.0.1 only
```

## 2. Version in service

| | |
|---|---|
| Version | **v1.0.0** (annotated tag on commit `6b162bc`, 2026-11-29) |
| Images | `ghcr.io/yasseryg8/carhub-cars-api:v1.0.0`, `carhub-users-api:v1.0.0`, `carhub-frontend:v1.0.0` |
| Published and deployed by | [Release v1.0.0, run 46307233521](https://github.com/YasserYG8/SOA-/actions/runs/46307233521) (green): healthy on staging after 60 s |
| Version record | `.env.deploy` (`IMAGE_TAG=v1.0.0`) and `.deploy/history` on the staging machine |

## 3. Rollback procedure

Proven in [Release v1.1.0, run 46309310724](https://github.com/YasserYG8/SOA-/actions/runs/46309310724): v1.1.0 (broken on purpose) was unhealthy, and staging was back on v1.0.0 **23 s** after the rollback started. Details: [incidents.md](incidents.md), INC-4.

| Step | Command | What happens |
|---|---|---|
| 1. Deploy | `./scripts/deploy.sh v1.1.0` | Pulls the published images, starts them without building, checks `/health`, `/health/cars`, `/health/users` |
| 2. Detect | (inside `deploy.sh`) | Health check fails → `STAGING UNHEALTHY`, logs printed: find the first useful error |
| 3. Roll back | `./scripts/rollback.sh` (or `AUTO_ROLLBACK=1` in step 1) | Takes the last healthy version from `.deploy/history`, writes it to `.env.deploy`, starts its **existing** image |
| 4. Verify | (inside `rollback.sh`) | Same health checks → `ROLLBACK DONE: v1.0.0 healthy again` |

Rules: a published version is never rebuilt or overwritten (`release.yml` refuses); a bad release is fixed by a **new** version; nothing is built during an incident.

## Pipeline runs to hand in

- Successful: [CI on PR #8, run 46304487079](https://github.com/YasserYG8/SOA-/actions/runs/46304487079) (11 jobs green) and [Release v1.0.0](https://github.com/YasserYG8/SOA-/actions/runs/46307233521)
- Failed: [Release v1.1.0, run 46309310724](https://github.com/YasserYG8/SOA-/actions/runs/46309310724) (unhealthy release, rolled back automatically)

Start everything in one command: `docker compose up -d --build --wait` → http://localhost:8080 (see [README](../README.md)).
