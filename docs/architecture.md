# How CarHub works

This page explains the whole project in simple steps. Read it from top to bottom.
The pictures are drawn by GitHub when you open this file on github.com.

---

## 1. The big idea in 3 sentences

1. CarHub is a website to manage cars. It has **5 parts** that run in **Docker containers**.
2. Every time you change the code, **GitHub checks it automatically** before it can enter `main`.
3. When you create a **version** (like `v1.0.0`), GitHub **publishes** it and **tests it on a staging server**. If the new version is broken, it **goes back** to the old one by itself.

---

## 2. The 5 parts of the application

Think of a restaurant:

| Part | What it does | Restaurant example | Port |
|---|---|---|---|
| **frontend** (nginx) | Shows the website and sends each request to the right API | The **waiter**: the only person the customer talks to | 8080 (open) |
| **cars-api** | Manages cars and brands | The **kitchen** for cars | 8082 (private) |
| **users-api** | Login and registration, creates the token | The **reception desk**: checks who you are | 8081 (private) |
| **mysql** | Stores all the data | The **fridge**: keeps the food | 3306 (private) |
| **monitoring** (Prometheus + Grafana) | Watches everything and shows graphs | The **manager** who watches the kitchen | 9090, 3000 (your PC only) |

**Important rule:** the customer (your browser) only talks to the **waiter** (nginx).
The kitchen, the reception and the fridge are **private**. Nobody from outside can reach them.

---

## 3. Picture 1: where a request goes

```mermaid
flowchart LR
    B[Browser] -->|port 8080| G[frontend<br/>nginx]
    G -->|/api, /brand| C[cars-api]
    G -->|/auth/...| U[users-api]
    C --> D[(mysql)]
    U --> D
    P[Prometheus] -.reads metrics.-> C
    P -.reads metrics.-> U
    GR[Grafana] -.shows.-> P
```

How nginx chooses the way:

| The browser asks for... | nginx sends it to... |
|---|---|
| `/` or `/cars` or `/login` (a page) | the Angular files (the website) |
| `/api/...` or `/brand/...` | **cars-api** |
| `/auth/login`, `/auth/register` | **users-api** (nginx removes `/auth` first) |

Why `/auth`? Because the website also has a **page** called `/login`.
Without `/auth`, nginx could not know if you want the page or the API.

---

## 4. A story: what happens when you log in

```mermaid
sequenceDiagram
    participant B as Browser
    participant N as nginx
    participant U as users-api
    participant C as cars-api
    participant D as mysql
    B->>N: POST /auth/login (admin, admin123)
    N->>U: POST /login
    U->>D: Is the password correct?
    D-->>U: Yes
    U-->>B: Here is your token (JWT)
    B->>N: GET /api/all + token
    N->>C: GET /api/all + token
    C->>C: Is the token valid? Which role?
    C->>D: Read the cars
    C-->>B: The list of cars
```

In words:

1. You type your username and password. The browser sends them to nginx.
2. nginx sends them to **users-api**.
3. users-api checks the password in **mysql**.
4. If it is correct, users-api gives you a **token**. A token is like a **ticket** with your name and your role (ADMIN or USER).
5. The browser keeps the ticket. It sends it with **every** next request.
6. **cars-api** checks the ticket. Good ticket: it gives you the cars. No ticket: error **401**. Wrong role: error **403**.

---

## 5. How everything starts: Docker Compose

One command starts the 5 parts in the right order:

```bash
docker compose up -d --build --wait
```

```mermaid
flowchart LR
    M[mysql starts] -->|when mysql is healthy| A[cars-api and users-api start]
    A -->|when both APIs are healthy| F[frontend nginx starts]
    F --> OK[Open http://localhost:8080]
```

- **Healthy** means: the part answers its health check (`/health` says `UP`).
- The data is saved in a **volume** called `mysql_data`. If you stop everything, the data stays.
- Each part runs in a **container**. A container is made from an **image**. An image is like a **frozen copy** of the program. A container is that copy **running**.

---

## 6. How your code goes into `main`: the CI pipeline

**CI** = Continuous Integration. GitHub tests your code **automatically**.

When you open a **pull request**, GitHub runs these jobs:

```mermaid
flowchart LR
    A[check-project<br/>is the repo clean?] --> B[tests<br/>Java 21 and 23]
    A --> C[build the website<br/>Node 20 and 22]
    B --> D[build the 3 Docker images]
    C --> D
    D --> E[compose-smoke<br/>start everything and log in]
    E --> F{All 11 green?}
    F -->|yes| G[You can merge]
    F -->|no| H[Merge is blocked]
```

- Each box is a **job**. The arrows mean **"wait for this first"** (`needs:` in the file).
- If one job is red, the **merge button is blocked**. This is the `main` protection.
- File: `.github/workflows/ci.yml`

**CI never deploys anything.** It only checks.

---

## 7. How a version is published and deployed: the release pipeline

A **release** happens only when **you** create a tag. A tag is a name for one version, like `v1.0.0`.

```bash
git tag -a v1.0.0 -m "Release 1.0.0"
git push origin v1.0.0
```

Then GitHub does this:

```mermaid
flowchart LR
    T[You push tag v1.0.0] --> P[Publish the 3 images<br/>to ghcr.io, only once]
    P --> S[Start the old version<br/>on staging]
    S --> N[Deploy the new version]
    N --> H{Health check OK?}
    H -->|yes| OK[New version stays]
    H -->|no| R[ROLLBACK<br/>go back to the old version]
```

- **Publish**: the images are saved on **ghcr.io** (GitHub's image store) with the version name. A version is **never** built again.
- **Staging**: a test copy of the application. Here it runs on GitHub's machine for a few minutes.
- **Health check**: we ask `/health`. If it does not say `UP`, the version is broken.
- **Rollback**: we start the **old image again**. We do **not** rebuild anything.
- Files: `.github/workflows/release.yml`, `scripts/deploy.sh`, `scripts/rollback.sh`

---

## 8. The real rollback we did

We made version `v1.1.0` **broken on purpose**: the cars API used port **8083**, but everybody still called **8082**.

| Time | What happened |
|---|---|
| 20:57:24 | Staging starts the good version `v1.0.0` |
| 20:58:18 | `v1.0.0` is healthy. Now we deploy `v1.1.0` |
| 21:01:42 | `v1.1.0` is **not healthy** → automatic rollback starts |
| 21:02:05 | `v1.0.0` is healthy again (**23 seconds** later) |

The first useful error in the log: `Tomcat started on port 8083`. That shows the wrong port.

Proof: [Release v1.1.0](https://github.com/YasserYG8/SOA-/actions/runs/46309310724) (red on purpose).

---

## 9. Monitoring: watching the application

Start it with:

```bash
docker compose --profile monitoring up -d
```

```mermaid
flowchart LR
    C[cars-api /prometheus] --> P[Prometheus<br/>reads every 10 s]
    U[users-api /prometheus] --> P
    E[nginx-exporter] --> P
    P --> G[Grafana<br/>graphs]
    P --> A[Alerts<br/>ServiceDown...]
```

- **Prometheus** asks every part "how are you?" every 10 seconds, and keeps the numbers.
- **Grafana** shows the numbers as graphs: http://localhost:3000 (`admin` / `carhub-dev-grafana`).
- **Alerts**: if a part stops answering for 30 seconds, the alert `ServiceDown` fires.

---

## 10. Which file does what

| File | Role |
|---|---|
| `cars_proj/`, `users_proj/` | The two Java APIs |
| `cars-frontend/` | The Angular website |
| `cars-frontend/nginx/default.conf.template` | nginx rules (where each request goes) |
| `*/Dockerfile` | How to build each image |
| `compose.yaml` | How to start all parts together |
| `compose.staging.yaml` | Staging: use the published images, never build |
| `scripts/check-project.sh` | Checks the repo (exit 0 = OK, 1 = problem) |
| `scripts/wait-healthy.sh` | Waits until a `/health` answers |
| `scripts/deploy.sh` | Deploys a version on staging |
| `scripts/rollback.sh` | Goes back to the last good version |
| `.github/workflows/ci.yml` | Checks every pull request |
| `.github/workflows/release.yml` | Publishes and deploys a version tag |
| `monitoring/` | Prometheus and Grafana settings |

---

## 11. Small dictionary

| Word | Simple meaning |
|---|---|
| **Image** | A frozen copy of a program, ready to run |
| **Container** | An image that is running |
| **Port** | A door number on a computer (8080, 3306...) |
| **Volume** | A folder that keeps data when containers stop |
| **Pipeline** | A list of automatic jobs on GitHub |
| **Job** | One task in the pipeline (tests, build...) |
| **Pull request** | A request to put your changes into `main` |
| **Tag** | A name for one version (`v1.0.0`) |
| **Staging** | A test copy of the application, before real users |
| **Health check** | A question: "are you working?" Answer: `UP` or not |
| **Rollback** | Going back to the last version that worked |
| **Token (JWT)** | A ticket that says who you are and your role |
