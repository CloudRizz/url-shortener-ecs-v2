# syntax=docker/dockerfile:1

# Use Go 1.23 to compile the dashboard application
FROM golang:1.27.3-bookworm AS builder

# Set the working directory for compilation
WORKDIR /build

# Copy dependency files first to improve Docker layer caching
COPY services/dashboard/go.mod services/dashboard/go.sum ./

# Download the dashboard's Go dependencies
RUN go mod download

# Copy the dashboard source code
COPY services/dashboard/main.go .


# Compile a standalone Linux executable without CGO
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /dashboard .

# Use a minimal runtime image with TLS certificates
FROM gcr.io/distroless/static-debian12:nonroot AS runtime

# Copy the compiled executable into the runtime image
COPY --from=builder /dashboard /dashboard

# Trust the AWS RDS CA bundle for verified PostgreSQL TLS.
COPY certs/rds-ca-bundle.pem /etc/ssl/certs/rds-ca-bundle.pem

# Document the dashboard HTTP listening port
EXPOSE 8081

# Start the dashboard as a non-root user
ENTRYPOINT ["/dashboard"]