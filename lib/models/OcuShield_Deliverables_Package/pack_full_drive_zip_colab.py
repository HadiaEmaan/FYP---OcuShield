# ==============================================================================
# 1-Click Colab Script: Create Complete All-in-One ZIP Directly in Google Drive
# ==============================================================================
# Run this single cell in Google Colab to zip the entire OcuShield_Deliverables_Package
# folder (including the 15.7 MB .onnx binary, all 7 PNG plots, configs, and Briefing PDF)
# into a single file: /content/drive/MyDrive/OcuShield_AI_Project/OcuShield_Final_Deliverables.zip

import shutil
from pathlib import Path
from google.colab import drive

drive.mount('/content/drive')

SRC_DIR  = Path('/content/drive/MyDrive/OcuShield_AI_Project/OcuShield_Deliverables_Package')
OUT_BASE = Path('/content/drive/MyDrive/OcuShield_AI_Project/OcuShield_Final_Deliverables')

zip_path = shutil.make_archive(str(OUT_BASE), 'zip', root_dir=str(SRC_DIR))
size_mb = Path(zip_path).stat().st_size / (1024 * 1024)
print(f"Created complete archive: {zip_path} ({size_mb:.2f} MB)")
