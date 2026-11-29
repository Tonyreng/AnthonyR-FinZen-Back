FROM eclipse-temurin:27.0.1.1_4-jdk-alpine-3.24 AS build
WORKDIR /app
COPY .mvn .mvn
COPY mvnw pom.xml ./
COPY src ./src
RUN ./mvnw --batch-mode --no-transfer-progress package

FROM eclipse-temurin:27.0.1.1_4-jre-alpine-3.24
RUN apk add --no-cache curl
WORKDIR /app
COPY --from=build /app/target/finzen-backend-*.jar app.jar
USER 10001:10001
ENTRYPOINT ["java", "-jar", "app.jar"]
