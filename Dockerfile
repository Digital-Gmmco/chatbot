# Stage 1: Builder
FROM python:3.9-slim AS builder
WORKDIR /app
COPY requirements.txt .
 
# Set apt sources and install build dependencies
RUN rm -f /etc/apt/sources.list && \
    echo "deb http://ftp.debian.org/debian bookworm main" > /etc/apt/sources.list && \
    echo "deb http://ftp.debian.org/debian bookworm-updates main" >> /etc/apt/sources.list && \
    echo "deb http://security.debian.org/debian-security bookworm-security main" >> /etc/apt/sources.list
 
RUN for attempt in $(seq 1 5); do \
        apt-get update -qqy --fix-missing && \
        apt-get install -y --no-install-recommends --fix-missing gcc libc6-dev libffi-dev && \
        break || (echo "Attempt $attempt failed, retrying in 5s..." && sleep 5); \
    done || exit 1
 
# Create virtual environment & install dependencies
RUN python -m venv /app/venv
RUN . /app/venv/bin/activate && pip install --no-cache-dir --timeout 300 -r requirements.txt
 
# Cleanup
RUN apt-get autoremove -y && apt-get clean && rm -rf /var/lib/apt/lists/* || true
 
 
# Stage 2: Runtime
FROM python:3.9-slim
WORKDIR /app
 
# Copy Python environment from builder
COPY --from=builder /app/venv /app/venv
ENV PATH=/app/venv/bin:$PATH
ENV PYTHONUNBUFFERED=1
 
# Copy application code
COPY . .
 
# Default to 5000 locally; Azure will override PORT env var
ENV PORT=8080
EXPOSE 8080

 
# Use $PORT for Azure compatibility
CMD ["sh", "-c", "gunicorn --workers 1 --threads 4 --timeout 300 --graceful-timeout 30 --max-requests 200 --max-requests-jitter 50 --worker-tmp-dir /dev/shm -b 0.0.0.0:${PORT} app:application"]