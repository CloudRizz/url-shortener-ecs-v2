# syntax=docker/dockerfile:1

# Use Go 1.23 to compile the dashboard application
FROM golang:1.23-bookworm AS builder

# Set the working directory for compilation
WORKDIR /build

# Copy dependency files first to improve Docker layer caching
COPY go.mod go.sum ./

# Download the dashboard's Go dependencies
RUN go mod download

# Copy the dashboard source code
COPY main.go .

# Compile a standalone Linux executable without CGO
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /dashboard .

# Use a minimal runtime image with TLS certificates
FROM gcr.io/distroless/static-debian12:nonroot AS runtime

# Copy the compiled executable into the runtime image
COPY --from=builder /dashboard /dashboard

# Document the dashboard HTTP listening port
EXPOSE 8081

# Start the dashboard as a non-root user
ENTRYPOINT ["/dashboard"]