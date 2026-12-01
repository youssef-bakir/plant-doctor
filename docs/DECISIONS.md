# Architecture & Engineering Decisions

1. **Always invoke `.venv` Python explicitly (`.\.venv\Scripts\python.exe -m uvicorn ...`):**
   Global Python on Windows lacks `timm` and `torch`. Documenting the exact venv executable prevents `No module named timm` startup failures.
2. **In-site Engineer Approval + `admin` Role (`audit_logs` + `session_version`):**
   Replaced `make-engineer` with in-site engineer registration (`engineer_status = 'pending'`, credential note required) and an `admin` role (`web/admin.html`) backed by `audit_logs`. Only the initial admin is promoted via `.\.venv\Scripts\python.exe app/db.py make-admin <username>`. Incrementing `session_version` on rejection or deactivation immediately invalidates existing cookies.
3. **5-Second HTTP Polling (`after=<id>`) instead of WebSockets:**
   Agricultural consultations are asynchronous; polling every 5s is simpler to maintain in FastAPI and avoids stateful socket connection management.
4. **Wild-Only Conformal & Pesticide Calibration:**
   Lab photos (`test_lab` 99.1%) are artificially easy. Calibrating conformal prediction and the pesticide confidence threshold on wild-only validation ensures guarantees reflect real field variability. When `test_external` pesticide precision falls below 85%, the app enforces a single-class conformal set and prompts "Ask an engineer".
5. **Pesticide Guidance Safety (`knowledge.json`):**
   Only active ingredients with cited recognized sources (UC IPM, FAO) are included; Egypt APC banned substances (`chlorpyrifos`, `carbendazim`, `paraquat`) are excluded; viral and non-curative/generic classes receive cultural/vector advice only.
6. **Soil Advisor Scope (`notebooks/3_soil_model.ipynb`):**
   Filtered `atharvaingle/crop-recommendation-dataset` to 13 crops relevant to Egypt and documented missing staple crops (`wheat`, `tomato`, `potato`, etc.) plus the clean-dataset CV caveat (~99.9% CV != real-world accuracy).
