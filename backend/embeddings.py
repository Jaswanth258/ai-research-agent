"""
Shared Thread-Safe Embedding Model Singleton
Prevents duplicate SentenceTransformer instances from being loaded into RAM
across SingleAgent, MultiAgent, and VectorStore (critical for 512 MB cloud tiers).
"""

import gc
import os
import threading
import time
from typing import Optional

# Minimize thread-pool and tokenizer memory overhead on low-RAM containers
os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")
os.environ.setdefault("OMP_NUM_THREADS", "1")
os.environ.setdefault("MKL_NUM_THREADS", "1")

MODEL_NAME = "all-MiniLM-L6-v2"

_lock = threading.Lock()
_shared_model = None


def get_embedding_model(max_retries: int = 3):
    """Return the single shared SentenceTransformer instance (lazy-loaded)."""
    global _shared_model
    if _shared_model is not None:
        return _shared_model

    with _lock:
        if _shared_model is not None:
            return _shared_model

        import torch
        from sentence_transformers import SentenceTransformer

        try:
            torch.set_num_threads(1)
        except Exception:
            pass

        last_err: Optional[Exception] = None
        for attempt in range(max_retries):
            try:
                _shared_model = SentenceTransformer(MODEL_NAME, device="cpu")
                gc.collect()
                return _shared_model
            except Exception as e:
                last_err = e
                if attempt < max_retries - 1:
                    time.sleep(2 ** attempt)

        raise last_err if last_err else RuntimeError("Failed to load embedding model")
