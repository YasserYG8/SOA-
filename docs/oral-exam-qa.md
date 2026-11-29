# Oral exam: questions and answers

Questions the teacher is likely to ask, taken from the exit quizzes of Workshops 1 to 5 and from the project guide. Each answer is short, then points to **where it is in CarHub**, so you can show it on screen. French terms from the course are in brackets.

Tip: answer in three steps. **What it is**, **why we need it**, **where it is in my project**.

---

## 1. Git and collaboration (Workshops 1 and 2)

**Q: What is the difference between Git and GitHub?**
Git is the version-control tool on my computer; it works without a network. GitHub hosts Git repositories and adds team features: pull requests (merge requests), reviews, Actions pipelines, a package registry.

**Q: What are the three zones of Git?**
The working directory (*répertoire de travail*), the index or staging area (*index*), and the local repository (*dépôt local*). `git add` moves changes to the index, `git commit` saves the index as a commit, `git push` sends commits to the remote repository.

**Q: Why should a commit be atomic?**
One commit = one intention. It is easier to review, to understand later, and to revert alone. Example in CarHub: "add a public GET /health endpoint" and "make both APIs work behind the nginx gateway" are two separate commits, even though they were written together.

**Q: Why not push directly to `main`?**
Because nobody would check the change. In CarHub, `main` is protected by a ruleset: every change needs a pull request, and the 11 CI checks must be green before the merge button works. Even I, the owner, cannot bypass it.

**Q: What is the difference between `git fetch` and `git pull`?**
`fetch` downloads the remote commits without changing my branch. `pull` = `fetch` + merge into my branch. I use `git pull --ff-only` so Git refuses to create a surprise merge commit.

**Q: Why is `.env` in `.gitignore`, and is that enough?**
`.env` holds real secrets (JWT key, mail password). `.gitignore` only stops *new* files from being tracked: a file that is already tracked stays tracked until `git rm --cached`. A secret that was pushed once must be changed, because the history keeps it. CarHub's `check-project.sh` fails if any `.env` is tracked.

## 2. Scripts (Workshop 2)

**Q: Why must a check script return a non-zero exit code on failure?**
The exit code is the only thing a machine reads. The pipeline runs `scripts/check-project.sh` and blocks the merge only if it returns non-zero. A script that prints "ERROR" but exits 0 lets the problem through.

**Q: What does `set -u` (or `set -euo pipefail`) do?**
`-u`: using an unset variable is an error (catches typos). `-e`: stop at the first failing command. `-o pipefail`: a pipeline fails if any command in it fails, not only the last one.

**Q: Why did you add `.gitattributes`?**
On Windows, Git can convert line endings to CRLF. A Bash script with CRLF fails on Linux with `bad interpreter` or `^M`. `.gitattributes` forces LF for `*.sh`, Dockerfiles, YAML and nginx files.

## 3. Docker (Workshop 3)

**Q: What is the difference between an image and a container?**
An image is the immutable template, built once (*l'image ne s'exécute pas*). A container is one running instance of it, with its own temporary file system. One image can start many containers.

**Q: Why two stages in your Dockerfiles?**
The first stage has the JDK and Maven (or Node) to **build**. The final stage only has a JRE (or nginx) to **run**. The build tools never reach the final image: smaller image, fewer tools for an attacker.

**Q: Why copy `pom.xml` (or `package.json`) before the source code?**
Docker caches each layer. Dependencies change rarely, the code changes often. Installing dependencies first means a code change reuses the cached dependency layer, so builds are much faster.

**Q: Why not use the `latest` tag?**
`latest` does not mean "newest"; it is only a default name. Two machines with `latest` can run different code, so nobody knows which version is in service. CarHub uses `ci-<commit>` in CI and `vX.Y.Z` for releases.

**Q: Why a non-root user? How do you check it?**
If the application is attacked, the attacker gets the rights of the process. Root inside the container is a much better starting point for them. The CI job `docker build` runs `id -u` in each image and fails if it prints `0`. The APIs run as `app`, nginx as `nginx`.

**Q: What is `.dockerignore` for?**
It keeps files out of the build context: `target/`, `node_modules/` and above all `.env`. Anything copied into a layer stays in the image, even if a later layer deletes it.

**Q: Why does the app listen on `0.0.0.0` and not `127.0.0.1`?**
Inside a container, `127.0.0.1` accepts only connections from the container itself, so the browser outside would never be served. The `HEALTHCHECK` uses `127.0.0.1` because it runs inside the same container.

**Q: What does `-p 8080:80` mean?**
Host port 8080 forwards to container port 80. In CarHub, only the gateway publishes a port (`8080:8080`).

## 4. Compose (Workshop 4)

**Q: Why does the API use `mysql` and not `localhost` to reach the database?**
On the Compose network, each service name is a host name. From inside the `cars-api` container, `localhost` is `cars-api` itself. The JDBC URL is `jdbc:mysql://mysql:3306/cars_db`.

**Q: Why is the MySQL port not published?**
Each published port is one more open door. Only the APIs need the database, and they reach it on the private network. CI checks that port 3306 is closed from the host.

**Q: What does `depends_on` do, and why is it not enough alone?**
Alone, it only sets the start **order**: MySQL starts first, but the API does not wait until MySQL accepts connections. With a `healthcheck` on MySQL and `condition: service_healthy`, the API starts only when the database really answers.

**Q: What survives `docker compose down`? And `down -v`?**
`down` removes containers and the network but keeps named volumes, so the data stays (`carhub_mysql_data`). `down -v` also deletes the volumes: the data is gone. It is the only destructive command of the workshop.

**Q: How did you prove persistence?**
I created a **new** brand, ran `down` then `up`, and the brand was still there. Not with seed rows: `data.sql` rewrites cars 1–7 and brands 1–5 at each start, so editing those would "disappear" and look like a broken volume.

**Q: Why `docker compose config` before starting?**
It shows how Compose really reads the file, with every variable replaced. A YAML or variable error costs five seconds here instead of ten minutes after `up`.

## 5. CI/CD (Workshop 5)

**Q: What are a workflow, a job, a step, a runner, an artifact?**
- **Workflow**: the YAML file (`.github/workflows/ci.yml`), started by an event.
- **Job**: a group of steps on one fresh machine; jobs run in parallel unless `needs` links them.
- **Step**: one command or action; a red step stops its job.
- **Runner**: the throwaway machine that runs a job; it keeps nothing between runs.
- **Artifact**: a file kept after the run, e.g. the JUnit test reports.

**Q: What is `needs` for?**
It makes a job wait for others and run only if they succeeded. In CarHub: `check-project` → tests and frontend build → `docker build` → `compose-smoke`. An image is never built from code that fails its tests.

**Q: Why run the tests before building the image?**
Building takes time, and an image of broken code is useless or dangerous. The tests are the cheapest filter, so they go first.

**Q: Why `if: always()` on the report upload?**
Without it, the step is skipped when a test fails, and that is exactly when the report is needed.

**Q: What is the difference between continuous delivery and continuous deployment?**
*Livraison continue*: the pipeline produces a version ready to deploy, a human decides when. *Déploiement continu*: deployment is automatic too. CarHub: CI on every PR is continuous integration; a **tag** (a human decision) triggers publish **and** deploy to staging, so staging is continuous deployment from the tag.

**Q: Why must a release image never be rebuilt?**
A rebuild can give different content (new base image, new dependency). Then the image that was tested is not the image in service, and a rollback would not restore the known version. `release.yml` refuses to publish a version that already exists on ghcr.io.

**Q: Why a health check after a "successful" deployment?**
`docker compose up` succeeding only means containers started. The service can still be unusable (wrong port, no database). `deploy.sh` decides only from `/health`, `/health/cars` and `/health/users`.

**Q: How does your rollback work?**
`rollback.sh` finds the last healthy version in `.deploy/history`, writes it to `.env.deploy`, and starts the **already published** image of that version. No rebuild during an incident: rebuilding adds an unknown at the worst moment.

**Q: What is a secret vs a variable in GitHub Actions?**
A variable is not sensitive and appears in logs (a URL). A secret is encrypted and masked in logs. CarHub's pipelines need no personal secret: they use the automatic `GITHUB_TOKEN` to push images, and staging creates random passwords in `.env.staging`.

**Q: How do you read a failed pipeline?**
Open the red job, find the **first** useful error, not the last line. Example: a failing test prints `Status expected:<401> but was:<200>` at the top of the stack trace.

## 6. Project choices

**Q: What does nginx do in your project?**
Two jobs. It serves the built Angular files, and it is the gateway: `/api` and `/brand` go to cars-api, `/auth/*` goes to users-api. The browser sees one address, so there is no CORS problem, and only one port is open.

**Q: Why `/auth/login` and not `/login`?**
Angular has its own `/login`, `/register` and `/verifyEmail` **pages**. If the API used the same paths, refreshing the login page would hit the API. nginx removes the `/auth` prefix before forwarding.

**Q: How does monitoring help DevOps?**
Prometheus reads metrics from both APIs and nginx every 10 s, Grafana shows them, and 4 alert rules watch them. When a service stops, `ServiceDown` goes *pending* then *firing* (about 40 s), and the dashboard shows DOWN. During a rollback, uptime drops to zero and comes back.

**Q: Why are the bonus points valid?**
The 7 core points are all present. Bonuses: `main` protection (a red PR cannot be merged), automatic deployment on tag with health check (`release.yml`), and a version matrix (Java 21 and 23, Node 20 and 22, `fail-fast: false`).

**Q: What would you do next with more time?**
Deploy staging on a real server (e.g. Azure for Students) behind Cloudflare Tunnel for HTTPS without opening ports; replace Compose with Kubernetes for rolling updates; send alerts by email with Alertmanager; scan images for vulnerabilities (Trivy) in CI.
