# syntax=docker/dockerfile:1
# Users API image (login, registration). Built from this folder:
#   docker build -t carhub-users-api:<version> users_proj
#
# Two stages: the first one has Maven and a full JDK to compile, the second one only a JRE and
# the jar. The build tools never reach the final image, which keeps it small and gives an
# attacker fewer programs to use.

# ---------- 1. Build stage ----------
FROM eclipse-temurin:21-jdk-alpine AS build
WORKDIR /src

# Dependencies first: this layer is reused from the cache until pom.xml changes (Workshop 3).
COPY .mvn/ .mvn/
COPY mvnw pom.xml ./
RUN --mount=type=cache,target=/root/.m2 sh mvnw -B -ntp dependency:go-offline

# Then the code, which changes often.
COPY src/ src/
# Tests are not run here: they need MySQL, and the CI "test-api" job runs them before this build.
RUN --mount=type=cache,target=/root/.m2 sh mvnw -B -ntp package -DskipTests \
    && cp target/users_proj-*.jar /src/app.jar

# ---------- 2. Runtime stage ----------
FROM eclipse-temurin:21-jre-alpine

# A user without privileges: if the app is attacked, the attacker is not root (Workshop 3).
RUN addgroup -S app && adduser -S -G app app
WORKDIR /app
COPY --from=build --chown=app:app /src/app.jar app.jar
USER app

EXPOSE 8081
# The JVM sizes its memory from the container limit instead of the whole machine.
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75"

# Inside the container 127.0.0.1 is correct: the check runs next to the server.
# start-period gives Spring Boot time to start before a failure counts.
HEALTHCHECK --interval=10s --timeout=3s --start-period=60s --retries=3 \
    CMD wget -qO- http://127.0.0.1:8081/health >/dev/null || exit 1

ENTRYPOINT ["java", "-jar", "app.jar"]
