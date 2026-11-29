# CarHub — Mini Projet Fullstack

[![CI](https://github.com/YasserYG8/SOA-/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/YasserYG8/SOA-/actions/workflows/ci.yml)
[![Release](https://github.com/YasserYG8/SOA-/actions/workflows/release.yml/badge.svg)](https://github.com/YasserYG8/SOA-/actions/workflows/release.yml)

## DevOps project (end-of-module)

Start the whole stack in **one command** (Docker required), then open http://localhost:8080:

```bash
docker compose up -d --build --wait
```

| Document | Content |
| :--- | :--- |
| [docs/project-sheet.md](docs/project-sheet.md) | **One-page sheet**: architecture, version in service, rollback procedure, pipeline runs |
| [docs/incidents.md](docs/incidents.md) | Incident reports, including the v1.1.0 rollback |
| [docs/oral-exam-qa.md](docs/oral-exam-qa.md) | Likely oral-exam questions with answers |

| Grading point | Where |
| :--- | :--- |
| 1. Clean Git | One branch + pull request per change, `main` protected by a ruleset (11 required checks) |
| 2. Script | `scripts/check-project.sh` (exit 0 or 1), also the first CI job |
| 3. Docker | `cars_proj/`, `users_proj/`, `cars-frontend/`: `Dockerfile` + `.dockerignore`, non-root, `HEALTHCHECK` |
| 4. Compose | `compose.yaml`: MySQL private with a volume, services by name, start gated by health |
| 5. CI | `.github/workflows/ci.yml`: on every pull request, tests → images (`needs`), JUnit reports as artifacts |
| 6. Release | `git tag vX.Y.Z` → `.github/workflows/release.yml`: images published once to ghcr.io, deployed to staging, health-checked |
| 7. Rollback | `scripts/rollback.sh`; proven by the v1.1.0 release (see the sheet) |
| Bonus | `main` protection · automatic deployment on tag · matrix Java 21/23 + Node 20/22 |
| Extra | Monitoring: `docker compose --profile monitoring up -d` → Grafana http://localhost:3000, Prometheus http://localhost:9090 |

Staging by hand: `./scripts/deploy.sh v1.0.0` (port 8090), `./scripts/rollback.sh`.

Test traffic for the Grafana dashboard: `./scripts/traffic.sh` (logged-in requests, 120 s), `./scripts/traffic.sh refused 60` (requests without a token), `./scripts/traffic.sh mixed 90`. It prints how many answers of each status it got and returns 1 if any was unexpected.

---

### Architecture : Spring Boot 3 + Angular 20 + Tailwind CSS + MySQL Docker + JWT

Ce projet a été développé dans le cadre du cours **"Développez Full Stack avec Spring Boot 3 et Angular" (Sections 2 à 23)**.

---

## 1. Respect des Spécifications et Consignes

| Consigne de l'Enseignant | Réalisation dans ce Projet |
| :--- | :--- |
| **Deux entités associées en One-To-Many** | `Brand` (1) ───< (N) `Car` |
| **Attributs de types variés** | `Long` (`idCar`, `idBrand`), `String` (`model`, `licensePlate`, `name`, `country`), `Double` (`price`), `Date` (`releaseDate`) |
| **Noms d'attributs distincts du cours** | `idCar`, `model`, `price`, `releaseDate`, `licensePlate` (au lieu de `nomProduit`, `prixProduit`, `dateCreation`) |
| **Variables métier dédiées** | `cars` (et non `prods`), `brands` (et non `cats`) |
| **Nom du projet Spring Boot** | `cars_proj` |
| **Style UI** | Tailwind CSS avec design moderne, responsive et élégant |
| **Base de Données** | MySQL 8.4 conteneurisé avec Docker Compose (`cars_db` et `users_db`) |

---

## 2. Modèle de Données & Relations

```mermaid
erDiagram
    BRAND ||--o{ CAR : "manufactures (One-to-Many)"
    BRAND {
        Long idBrand PK
        String name
        String country
        String description
    }
    CAR {
        Long idCar PK
        String model
        Double price
        Date releaseDate
        String licensePlate
        Long brand_id_brand FK
    }
```

---

## 3. Structure du Répertoire Monorepo

```text
SOA/
├── compose.yaml                # Toute la pile : MySQL, les 2 API, la passerelle nginx (+ phpMyAdmin en profil debug)
├── compose.dev.yaml            # Développement : publie MySQL sur localhost:3306
├── scripts/                    # check-project.sh, wait-healthy.sh
├── monitoring/                 # Prometheus (cibles, alertes) et Grafana (source de données, tableau de bord)
├── .github/workflows/ci.yml    # Pipeline : contrôles, tests, images, pile Compose
├── cars_proj/                  # API des voitures et des marques (port 8082, base cars_db)
│   └── src/main/java/com/example/cars/
│       ├── entities/           # Car, Brand
│       ├── repos/              # CarRepository, BrandRepository (publié en Spring Data REST sur /brand)
│       ├── service/            # CarService, CarServiceImpl
│       ├── restcontrollers/    # CarRESTController
│       ├── config/             # RestConfig (Spring Data REST)
│       └── security/           # SecurityConfig, JWTAuthorizationFilter : vérifie les tokens
├── users_proj/                 # Service des utilisateurs (port 8081, base users_db)
│   └── src/main/java/com/example/users/
│       ├── entities/           # User, Role, VerificationToken
│       ├── service/            # UserServiceImpl (inscription, vérification), EmailService
│       ├── exceptions/         # Erreurs d'inscription, renvoyées en JSON
│       └── security/           # JWTAuthenticationFilter : crée les tokens sur /login
└── cars-frontend/              # Frontend Angular 20 (port 4200)
    └── src/app/
        ├── cars/, add-car/, update-car/      # Parc automobile (CRUD)
        ├── search-by-brand/, search-by-model/ # Recherche : serveur, keyup et pipe
        ├── list-brands/, update-brand/        # Marques : parent et enfant (@Input, @Output)
        ├── login/, register/, verify-email/   # Connexion et inscription
        ├── guards/                            # authGuard (connecté), carGuard (ADMIN)
        ├── interceptors/                      # Ajoute le token à chaque requête
        └── services/                          # CarService, AuthService
```

---

## 4. Endpoints API REST

### API des voitures (`http://localhost:8082`)

Chaque requête doit envoyer `Authorization: Bearer <token>`.

| Méthode | Endpoint | Rôle requis | Description |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/all` | ADMIN, USER | Liste des voitures avec leur marque |
| `GET` | `/api/{id}` | ADMIN, USER | Détails d'une voiture |
| `POST` | `/api` | ADMIN | Ajouter une voiture |
| `PUT` | `/api` | ADMIN | Modifier une voiture |
| `DELETE` | `/api/{id}` | ADMIN | Supprimer une voiture |
| `GET` | `/api/carsbrand/{idBrand}` | ADMIN, USER | Voitures d'une marque |
| `GET` | `/api/carsbymodel/{model}` | ADMIN, USER | Recherche par mot-clé du modèle |
| `GET` | `/api/brands`, `/api/brands/{id}` | ADMIN, USER | Marques (JSON simple) |
| `GET` | `/brand`, `/brand/{id}` | ADMIN, USER | Marques avec Spring Data REST (format HAL) |
| `POST`, `PUT`, `DELETE` | `/brand`, `/brand/{id}` | ADMIN | Gérer les marques |

### Service des utilisateurs (`http://localhost:8081`)

| Méthode | Endpoint | Rôle requis | Description |
| :--- | :--- | :--- | :--- |
| `POST` | `/login` | Public | Renvoie le token dans l'en-tête `Authorization` |
| `POST` | `/register` | Public | Crée un compte désactivé et envoie un code par email |
| `GET` | `/verifyEmail/{code}` | Public | Active le compte (le code expire après 15 minutes) |
| `GET` | `/all` | ADMIN | Liste des utilisateurs |

**401** : pas de token, ou token invalide. **403** : token valide, mais le rôle n'est pas autorisé.

---

## 5. Instructions d'Exécution

### Démarrage en une commande (Docker)
Dans le dossier racine `SOA`, avec Docker démarré :
```bash
docker compose up -d --build --wait
```
Ouvrez **`http://localhost:8080`**. La commande construit les 3 images, démarre MySQL, les deux API et la passerelle nginx, puis attend que chaque service soit en bonne santé.

| Adresse | Rôle |
| :--- | :--- |
| `http://localhost:8080` | Application Angular |
| `/api/...`, `/brand/...` | API des voitures, via la passerelle |
| `/auth/login`, `/auth/register`, `/auth/verifyEmail/{code}` | Service des utilisateurs, via la passerelle |
| `/health`, `/health/cars`, `/health/users` | Santé de la passerelle et de chaque API |

Seule la passerelle publie un port : MySQL et les API ne sont joignables que sur le réseau privé de Compose. Les données vivent dans le volume `carhub_mysql_data`, qui survit à `docker compose down` (seul `down -v` le supprime).

```bash
docker compose ps                          # état et santé des services
docker compose logs --tail=50 cars-api     # journaux d'un service
docker compose --profile debug up -d       # ajoute phpMyAdmin sur http://localhost:8081
docker compose down                        # arrête la pile, garde les données
```

### Supervision (Prometheus + Grafana)
Le profil `monitoring` ajoute trois services à la pile :
```bash
docker compose --profile monitoring up -d --build --wait
```

| Adresse | Rôle |
| :--- | :--- |
| `http://localhost:3000` | **Grafana** (`admin` / `carhub-dev-grafana`, ou `GRAFANA_ADMIN_PASSWORD`) : le tableau de bord *CarHub services* s'ouvre après la connexion |
| `http://localhost:9090` | **Prometheus** : `Status > Targets` (cibles lues toutes les 10 s) et `Alerts` |

- Les deux API publient leurs métriques sur `/prometheus` (Micrometer : JVM, requêtes HTTP, pool de connexions). La passerelle ne relaie pas ce chemin : seul le réseau privé de Compose y accède.
- `nginx-exporter` transforme la page interne `stub_status` de nginx (port 8079, non publié) en métriques.
- Grafana et Prometheus n'écoutent que sur `127.0.0.1` : invisibles depuis le réseau.
- Le tableau de bord et les alertes sont des fichiers versionnés (`monitoring/`), chargés au démarrage.

| Alerte | Se déclenche quand |
| :--- | :--- |
| `ServiceDown` | une API ou la passerelle ne répond plus à Prometheus pendant 30 s |
| `HighServerErrorRate` | plus de 5 % des requêtes d'une API finissent en 5xx pendant 1 min |
| `SlowRequests` | le 95e centile du temps de réponse dépasse 1 s pendant 2 min |
| `JvmHeapAlmostFull` | la mémoire heap d'une API dépasse 90 % pendant 2 min |

**Démonstration** : `docker compose stop cars-api`, puis observez sur Prometheus (`Alerts`) l'alerte `ServiceDown` passer de *pending* à *firing* (environ 40 s), et la tuile *Service status* passer à **DOWN** dans Grafana. `docker compose start cars-api` la fait disparaître.

### Mode développement (API dans l'IDE)

#### Étape 1 : Démarrer la base de données avec Docker
Dans le dossier racine `SOA` :
```bash
docker compose -f compose.yaml -f compose.dev.yaml up -d mysql
```
- **MySQL** : `localhost:3306`, utilisateur `carhub`, mot de passe de développement `carhub-dev-password` (valeurs par défaut de `compose.yaml` et `application.properties`). Les bases `cars_db` et `users_db` sont créées au premier démarrage.
- **phpMyAdmin** : `docker compose --profile debug up -d phpmyadmin`, puis `http://localhost:8081`

#### Étape 2 : Démarrer les deux services Spring Boot
Dans deux terminaux, l'un dans `users_proj` et l'autre dans `cars_proj` :
```bash
# Windows
.\mvnw.cmd spring-boot:run

# Linux / Mac
sh mvnw spring-boot:run
```
- **Service des utilisateurs** : `http://localhost:8081`
- **API des voitures** : `http://localhost:8082`

#### Étape 3 : Démarrer le Frontend Angular
Dans le dossier `cars-frontend` :
```bash
npm install
npm start
```
L'application web est accessible sur : **`http://localhost:4200`**

### Comptes de démonstration

| Utilisateur | Mot de passe | Rôles |
| :--- | :--- | :--- |
| `admin` | `admin123` | ADMIN, USER |
| `yasser` | `yasser123` | USER |

Ces comptes servent uniquement au développement local.

### Fichier `.env` (facultatif)

Copiez `.env.example` vers `.env` à la racine, puis remplissez-le. Git ignore ce fichier, et les deux services le lisent au démarrage. Redémarrez-les après chaque modification.

| Variable | Rôle | Sans cette variable |
| :--- | :--- | :--- |
| `JWT_SECRET` | Clé de signature, identique dans les deux services | Clé de développement publique |
| `MAIL_USERNAME`, `MAIL_PASSWORD` | Compte SMTP (mot de passe d'application Gmail) | Le code de vérification s'affiche dans la console de `users_proj` |
| `DB_USERNAME`, `DB_PASSWORD`, `MYSQL_ROOT_PASSWORD` | Comptes MySQL, lus par Compose et par les API | Valeurs de développement publiques (`carhub` / `carhub-dev-password`) |
| `HTTP_PORT` | Port de la passerelle sur la machine | `8080` |
| `GRAFANA_ADMIN_PASSWORD` | Mot de passe `admin` de Grafana (profil `monitoring`) | `carhub-dev-grafana` |

Laissez les lignes `DB_*` en commentaire sur votre poste : une valeur vide remplacerait la valeur par défaut. MySQL ne lit ses mots de passe qu'à la création du volume.

### Exécuter les tests
MySQL doit être publié sur `localhost:3306` (`docker compose -f compose.yaml -f compose.dev.yaml up -d mysql`). Dans `users_proj` ou `cars_proj` :
```bash
.\mvnw.cmd test
```

---

## 6. Le token JWT

Un JWT (JSON Web Token) est une chaîne signée qui prouve qui est l'utilisateur et quels sont ses rôles. Le serveur n'a donc pas besoin de garder une session.

**Structure** : trois parties en Base64URL séparées par des points, `header.payload.signature`.

| Partie | Contenu | Exemple |
| :--- | :--- | :--- |
| Header | Algorithme de signature et type | `{"alg":"HS256","typ":"JWT"}` |
| Payload | Données : `sub` (utilisateur), `roles`, `exp` (expiration) | `{"sub":"admin","roles":["ADMIN"],"exp":1730000000}` |
| Signature | HMAC du header et du payload avec la clé secrète | Prouve que le token n'a pas été modifié |

Le payload est **encodé, pas chiffré** : tout le monde peut le lire, donc il ne contient jamais de mot de passe. La signature empêche de le modifier.

**Fonctionnement** :

1. L'utilisateur envoie son nom et son mot de passe à `/login`.
2. Le serveur les vérifie, crée un JWT signé et le renvoie dans l'en-tête `Authorization`.
3. Le client garde le token (dans `localStorage` pour Angular).
4. À chaque requête, le client envoie `Authorization: Bearer <token>`.
5. Le serveur vérifie la signature et l'expiration, lit les rôles, puis accepte ou refuse (401 / 403).

**Session ou JWT** : une session est stockée sur le serveur (stateful), ce qui complique le passage à plusieurs serveurs. Un JWT est porté par le client et vérifié avec la clé (stateless), ce qui convient aux microservices et aux SPA.
