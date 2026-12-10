# ── Stage 1: Build Frontend ─────────────────────────────────────────────────
FROM node:22-alpine AS frontend-build
WORKDIR /app/frontend
COPY frontend/package*.json ./
RUN npm ci --silent
COPY frontend/ ./
RUN npm run build

# ── Stage 2: Python Backend + Serve Built Frontend ─────────────────────────
FROM python:3.11-slim

# Install system deps for torch/faiss
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install Python dependencies: Install CPU-only PyTorch first to prevent 2.5GB+ CUDA/NVIDIA libs
COPY requirements.txt .
RUN pip install --no-cache-dir torch --index-url https://download.pytorch.org/whl/cpu && \
    pip install --no-cache-dir -r requirements.txt

# Copy backend source
COPY backend/ ./backend/
COPY main.py .

# Copy built frontend from stage 1
COPY --from=frontend-build /app/frontend/dist ./frontend/dist

# Pre-cache embedding model during build to avoid runtime download RAM spikes
RUN python -c "from sentence_transformers import SentenceTransformer; SentenceTransformer('all-MiniLM-L6-v2')"

# Create directories for persistent data
RUN mkdir -p logs faiss_index

# HF Spaces requires port 7860
EXPOSE 7860

# Set environment variables (HF Spaces injects secrets as env vars)
ENV PYTHONUNBUFFERED=1 \
    TOKENIZERS_PARALLELISM=false \
    OMP_NUM_THREADS=1 \
    MKL_NUM_THREADS=1 \
    MALLOC_TRIM_THRESHOLD_=100000

# Run the application
CMD ["python", "main.py", "--web"]
