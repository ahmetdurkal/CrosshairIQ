"""CrosshairIQ analiz sunucusu.

    POST /analyze   (multipart, alan adı "file")  -> analiz JSON'u
    GET  /health

Video geçici bir dosyaya yazılır, analiz edilir ve hemen silinir; sunucuda
hiçbir video saklanmaz.
"""

from __future__ import annotations

import os
import tempfile

from fastapi import FastAPI, HTTPException, UploadFile
from fastapi.concurrency import run_in_threadpool
from fastapi.middleware.cors import CORSMiddleware

from .analyzer import VideoError, analyze_video

MAX_UPLOAD_BYTES = int(os.environ.get("CIQ_MAX_UPLOAD_MB", "1024")) * 1024 * 1024
ALLOWED_EXT = {".mp4", ".mov", ".mkv", ".webm", ".avi"}

app = FastAPI(title="CrosshairIQ Analysis", version="1.0.0")

# Web sürümü farklı bir porttan (ör. localhost:8080) istek atar.
_origins = os.environ.get("CIQ_CORS_ORIGINS", "*")
app.add_middleware(
    CORSMiddleware,
    allow_origins=[o.strip() for o in _origins.split(",")],
    allow_methods=["GET", "POST"],
    allow_headers=["*"],
)


@app.get("/health")
def health() -> dict:
    return {"ok": True}


@app.post("/analyze")
async def analyze(file: UploadFile) -> dict:
    ext = os.path.splitext(file.filename or "")[1].lower()
    if ext not in ALLOWED_EXT:
        raise HTTPException(415, f"Desteklenmeyen video türü: {ext or '?'}")

    fd, path = tempfile.mkstemp(suffix=ext, prefix="ciq_")
    try:
        size = 0
        with os.fdopen(fd, "wb") as out:
            while chunk := await file.read(1024 * 1024):
                size += len(chunk)
                if size > MAX_UPLOAD_BYTES:
                    raise HTTPException(413, "Video çok büyük.")
                out.write(chunk)
        if size == 0:
            raise HTTPException(400, "Dosya boş.")
        try:
            result = await run_in_threadpool(analyze_video, path)
        except VideoError as e:
            raise HTTPException(422, f"Video okunamadı: {e}") from e
        return result.to_json()
    finally:
        try:
            os.remove(path)
        except OSError:
            pass
