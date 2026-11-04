
# syntax=docker/dockerfile:1

# Use a lightweight Python image to build dependencies
FROM python:3.12-slim AS builder

# Set the working directory for dependency installation
WORKDIR /build

# Copy dependencies separately to improve Docker layer caching
COPY app/requirements.txt .

# Install dependencies into an isolated Python environment
RUN python -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

# Multistage build: The first stage installs dependencies, and the second stage creates a clean 
# runtime image with only the necessary files. 
# This reduces the final image size and improves security by excluding build tools and unnecessary files.

# Use a clean Python image for the final runtime
FROM python:3.12-slim AS runtime

# Set the application working directory
WORKDIR /app

# Copy installed dependencies from the builder stage
COPY --from=builder /opt/venv /opt/venv

# Copy the application source code
COPY app/src/ ./src/

# Include the AWS RDS CA bundle for verified PostgreSQL TLS.
COPY certs/rds-ca-bundle.pem /etc/ssl/certs/rds-ca-bundle.pem

# Create a non-root user to reduce container privileges
RUN groupadd --system appgroup \
    && useradd --system --gid appgroup --home-dir /app appuser \
    && chown -R appuser:appgroup /app

# Configure Python environment and application port
ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PORT=8080

# Run the application without root privileges
USER appuser

# Document the API listening port
EXPOSE 8080

# Start the FastAPI application using Uvicorn
CMD ["uvicorn", "src.main:app", "--host", "0.0.0.0", "--port", "8080"]
