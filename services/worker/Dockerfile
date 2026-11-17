# syntax=docker/dockerfile:1

# Use Go 1.25 to compile the worker application
FROM golang:1.27.3-bookworm AS builder

# Set the working directory for the build
WORKDIR /build

# Copy dependency definitions before source code for caching
COPY services/worker/go.mod services/worker/go.sum ./

# Download the application's Go dependencies
RUN go mod download

# Copy the worker source code
COPY services/worker/main.go .

# Compile a Linux binary without CGO dependencies
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /worker .

# Use a minimal runtime image with TLS certificates
FROM gcr.io/distroless/static-debian12:nonroot AS runtime

# Copy the compiled worker binary into the runtime image
COPY --from=builder /worker /worker

# Include the AWS RDS CA bundle for verified PostgreSQL TLS.
COPY certs/rds-ca-bundle.pem /etc/ssl/certs/rds-ca-bundle.pem

# Document the worker health-check port
EXPOSE 8090

# Start the worker as a non-root user
ENTRYPOINT ["/worker"]
