# Official multi-architecture images, pinned to immutable digests.
FROM eclipse-temurin:21-jdk-jammy@sha256:e0c60c487345d1dc9d0fc7b6f0496f3cc941e5132e09296cc17a6decc71b902b AS build
WORKDIR /workspace
COPY .mvn/ .mvn/
COPY mvnw pom.xml ./
RUN chmod +x mvnw
COPY model/ model/
COPY interfaces/ interfaces/
COPY persistence/ persistence/
COPY services/ services/
COPY webapp/ webapp/
# Testcontainers integration tests require a Docker daemon on the host.
RUN ./mvnw --batch-mode --no-transfer-progress '-Dtest=*Test,!*IntegrationTest' package

FROM eclipse-temurin:21-jre-jammy@sha256:f04fb34e053148344e83317976114ec3f37e4b830ec8bdab5a2fe3cecd7d010b
# curl is already included in this pinned base image.
RUN command -v curl && useradd --system --uid 10001 cicla
WORKDIR /app
COPY --from=build /workspace/webapp/target/cicla-webapp-0.0.1-SNAPSHOT.jar app.jar
USER cicla
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
