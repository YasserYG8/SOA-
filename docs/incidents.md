# Incident reports

Each report follows the diagnostic method of the workshops: observe the state, read the logs and find the **first useful error**, compare the expected and the real configuration, make one fix, check again.

---

## INC-4: release v1.1.0 unhealthy on staging, automatic rollback to v1.0.0

The rollback demonstration of the project (grading point 7, Workshop 5 step 6). Version v1.1.0 was **broken on purpose** and never merged into `main`.

Pipeline run: [Release v1.1.0, run 46309310724](https://github.com/YasserYG8/SOA-/actions/runs/46309310724) (red on purpose).

**Report (5 lines, Workshop 5):**
1. **What happened:** release v1.1.0 moved the cars API to port 8083, but its image `HEALTHCHECK` and the nginx gateway still call port 8082. CI was green, because the unit tests do not use a real port.
2. **When we knew:** Compose marked `cars-api` unhealthy, and `deploy.sh` reported `STAGING UNHEALTHY` at 21:01:42, 3 min 24 s after the deploy started (20:58:18).
3. **What we did:** with `AUTO_ROLLBACK=1`, `deploy.sh` called `rollback.sh`, which started the **already published** v1.0.0 images (no rebuild). Staging was healthy again at 21:02:05, 23 s later.
4. **Downtime:** about 3 min 47 s on staging (20:58:18 → 21:02:05).
5. **Prevention:** keep the port in one variable read by the app, the `HEALTHCHECK` and the gateway; tag releases only from `main`, after the full CI (including `compose-smoke`) passed on that commit; detect faster with a shorter health-check window.

**First useful error** (from the job log):

```text
dependency failed to start: container carhub-staging-cars-api-1 is unhealthy
o.s.b.w.embedded.tomcat.TomcatWebServer : Tomcat started on port 8083 (http) with context path '/'
```

The second line explains the first one: the app is up, on the wrong port.

**Timeline (from the log):**

| Time | Event |
|---|---|
| 20:57:24 | Staging starts the previous version, v1.0.0 |
| 20:58:18 | v1.0.0 healthy (54 s). Deploy of v1.1.0 starts |
| 20:58–21:01 | `cars-api` v1.1.0 never passes its `HEALTHCHECK`; the gateway waits for it and stays down |
| 21:01:42 | `STAGING UNHEALTHY: v1.1.0`; `AUTO_ROLLBACK=1` |
| 21:01:43 | `ROLLBACK: v1.1.0 -> v1.0.0 (reusing the published image, no rebuild)` |
| 21:02:05 | `ROLLBACK DONE: v1.0.0 healthy again after 23 s` |

---

## INC-3: gateway crash loop after adding cache rules (Phase 4)

1. **What happened:** after a change to `cars-frontend/nginx/default.conf.template`, the `frontend` container restarted in a loop and `/health` never answered.
2. **When we knew:** `wait-healthy.sh` failed on `http://localhost:8080/health`, and `docker compose ps` showed the container restarting.
3. **First useful error:** `docker compose logs frontend` → `nginx: [emerg] unknown directive "8}\.(js|css)$" in /etc/nginx/conf.d/default.conf:75`.
4. **Cause and fix:** in nginx config, `{` opens a block, so the regex `-[A-Z0-9]{8}\.(js|css)$` was cut in two. Quoting it (`location ~ "-[A-Z0-9]{8}\.(js|css)$"`) fixed it.
5. **Prevention:** the CI job `compose-smoke` starts the real stack on every pull request, so this error now turns the PR red before the merge.

---

## INC-2: hidden 403 behind the gateway (Phase 1)

1. **What happened:** a browser call from the gateway's public address would be refused with **403**, although the page and the API share one origin.
2. **How we found it:** a test that sends the headers nginx adds (`Origin`, `X-Forwarded-Host`, `X-Forwarded-Proto`). It failed with `Status expected:<200> but was:<403>`.
3. **Cause:** Spring saw the request as coming to `cars-api:8082`, while the browser's `Origin` said the public address, so it treated the call as cross-origin.
4. **Fix:** `server.forward-headers-strategy=framework` in both APIs, so Spring reads the public address from the `X-Forwarded-*` headers.
5. **Proof the test guards it:** with the setting turned off (`-Dserver.forward-headers-strategy=none`), the test fails again with 403.

---

## INC-1: metrics endpoint missing in tests (Phase 8)

1. **What happened:** the new test for `GET /prometheus` failed with `Status expected:<200> but was:<404>`, while the endpoint worked in the running app.
2. **Cause:** `@SpringBootTest` turns metric export off by default, so `/prometheus` does not exist in tests.
3. **Fix:** `@AutoConfigureObservability(tracing = false)` on the test classes.
4. **Lesson:** a test environment can differ from production in quiet ways; read the first error and compare the two configurations before changing the code.
