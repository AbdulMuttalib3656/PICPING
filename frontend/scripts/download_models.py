"""
Download the ArcFace MobileFaceNet ONNX model required by FaceLinkAI.

Run this script ONCE before building the Flutter app:
  python scripts/download_models.py

The model is w600k_mbf.onnx from InsightFace's buffalo_sc model pack:
  - Architecture: MobileFaceNet trained with ArcFace loss
  - Output: 512-dimensional face embedding (compatible with pgvector Vector(512))
  - Accuracy: ~99.3% on LFW benchmark
  - Size: ~20MB
  - License: MIT (InsightFace)

Source: https://github.com/deepinsight/insightface/releases/tag/v0.7
"""
import io
import zipfile
import urllib.request
import shutil
from pathlib import Path

MODEL_URL = "https://github.com/deepinsight/insightface/releases/download/v0.7/buffalo_sc.zip"
MODEL_FILE = "w600k_mbf.onnx"
DEST = Path(__file__).parent.parent / "assets" / "models" / MODEL_FILE


def download_model():
    if DEST.exists():
        print(f"[OK] Model already exists at {DEST}")
        return

    DEST.parent.mkdir(parents=True, exist_ok=True)

    print(f"Downloading buffalo_sc pack from InsightFace (~25MB)...")
    print(f"  Source: {MODEL_URL}")

    with urllib.request.urlopen(MODEL_URL) as response:
        data = response.read()

    print("Extracting w600k_mbf.onnx ...")
    with zipfile.ZipFile(io.BytesIO(data)) as zf:
        # The zip contains files directly at root level
        names = zf.namelist()
        print(f"  Zip contents: {names}")

        # Find the MobileFaceNet model file
        target = next((n for n in names if "mbf" in n.lower() and n.endswith(".onnx")), None)
        if target is None:
            # Fallback: list all onnx files
            onnx_files = [n for n in names if n.endswith(".onnx")]
            print(f"  Could not find mbf model. Available .onnx files: {onnx_files}")
            if len(onnx_files) == 1:
                target = onnx_files[0]
            else:
                raise RuntimeError(
                    f"Could not identify the ArcFace model in the zip. "
                    f"Files: {onnx_files}. "
                    f"Please manually place w600k_mbf.onnx at: {DEST}"
                )

        with zf.open(target) as src, open(DEST, "wb") as dst:
            shutil.copyfileobj(src, dst)

    size_mb = DEST.stat().st_size / 1024 / 1024
    print(f"[OK] Saved to {DEST} ({size_mb:.1f} MB)")


if __name__ == "__main__":
    download_model()
