/* What it does: Leaf upload resize (<=1024px), diagnosis rendering, and consultation submission. */
(function () {
  const MAX_PX = 1024;
  let selectedFile = null;
  let lastResizedBlob = null;
  let lastDiagnosis = null;
  let prevPreviewUrl = null;

  function resizeToMax1024(file) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      const objUrl = URL.createObjectURL(file);
      img.onload = () => {
        URL.revokeObjectURL(objUrl);
        let w = img.naturalWidth;
        let h = img.naturalHeight;
        if (Math.max(w, h) > MAX_PX) {
          const scale = MAX_PX / Math.max(w, h);
          w = Math.round(w * scale);
          h = Math.round(h * scale);
        }
        const canvas = document.createElement("canvas");
        canvas.width = w;
        canvas.height = h;
        const ctx = canvas.getContext("2d");
        ctx.drawImage(img, 0, 0, w, h);
        canvas.toBlob(
          (blob) => (blob ? resolve(blob) : reject(new Error("blob_failed"))),
          "image/jpeg",
          0.9
        );
      };
      img.onerror = () => {
        URL.revokeObjectURL(objUrl);
        reject(new Error("decode_failed"));
      };
      img.src = objUrl;
    });
  }

  function renderChips(container, items) {
    container.textContent = "";
    items.forEach((item) => {
      const span = document.createElement("span");
      span.className = "chip";
      const pct = Math.round(item.confidence * 100);
      span.textContent = PD.displayLabel(item.label) + " (" + pct + "%)";
      container.appendChild(span);
    });
  }

  function renderResult(res) {
    lastDiagnosis = res;
    const st = PD.state;
    const card = document.getElementById("resultCard");
    const banner = document.getElementById("statusBanner");
    const mainPred = document.getElementById("mainPred");
    const confVal = document.getElementById("confValue");
    const latVal = document.getElementById("latencyValue");
    const pestBox = document.getElementById("pesticideGateBox");
    const advBox = document.getElementById("adviceBox");
    const advTxt = document.getElementById("adviceText");
    const engWrap = document.getElementById("askEngineerWrap");
    const nWrap = document.getElementById("neighborsWrap");
    const nGrid = document.getElementById("neighborsGrid");

    card.classList.remove("hidden");
    banner.className = "alert";
    document.getElementById("consultFormBox").classList.add("hidden");

    if (res.status === "blurry" || res.status === "too_small" || res.status === "invalid_image") {
      banner.classList.add("alert-danger");
      banner.textContent = st.strings["status_" + res.status] || res.status;
      mainPred.textContent = "";
      confVal.textContent = "-";
      latVal.textContent = "-";
      document.getElementById("conformalChips").textContent = "";
      document.getElementById("top3Chips").textContent = "";
      pestBox.className = "alert hidden";
      advBox.classList.add("hidden");
      engWrap.classList.remove("hidden");
      nWrap.classList.add("hidden");
      return;
    }

    banner.classList.add(res.status === "ok" ? "alert-ok" : "alert-warn");
    banner.textContent = st.strings["status_" + res.status] || res.status;
    mainPred.textContent = PD.displayLabel(res.predicted_label);
    confVal.textContent = Math.round((res.confidence || 0) * 100) + "%";
    latVal.textContent = (res.latency_ms || 0) + " ms";

    renderChips(document.getElementById("conformalChips"), res.conformal_set || []);
    renderChips(document.getElementById("top3Chips"), res.top3 || []);

    pestBox.className = res.show_pesticide ? "alert alert-ok" : "alert alert-warn";
    pestBox.textContent = res.show_pesticide
      ? st.strings.pesticide_gate_open
      : st.strings.pesticide_gate_blocked;

    const info = st.labelMap[res.predicted_label];
    const pestDetail = document.getElementById("pesticideDetailBox");
    const pestList = document.getElementById("pesticideList");
    pestList.textContent = "";
    if (info && info.is_viral) {
      pestDetail.classList.remove("hidden");
      const li = document.createElement("li");
      li.textContent = st.strings.pesticide_viral_note;
      pestList.appendChild(li);
    } else if (res.show_pesticide && info && info.active_ingredients && info.active_ingredients.length) {
      pestDetail.classList.remove("hidden");
      info.active_ingredients.forEach((ing) => {
        const li = document.createElement("li");
        const nm = st.lang === "ar" ? ing.name_ar : ing.name_en;
        li.textContent = nm + " (" + ing.dose + " — " + ing.source_name + ")";
        pestList.appendChild(li);
      });
    } else {
      pestDetail.classList.add("hidden");
    }

    if (info && info["cultural_" + st.lang]) {
      advBox.classList.remove("hidden");
      advTxt.textContent = info["cultural_" + st.lang];
    } else {
      advBox.classList.add("hidden");
    }

    engWrap.classList.remove("hidden");

    nGrid.textContent = "";
    const neighs = res.neighbors || [];
    if (neighs.length > 0) {
      nWrap.classList.remove("hidden");
      neighs.forEach((n) => {
        const box = document.createElement("div");
        box.className = "neighbor-card";
        const im = document.createElement("img");
        im.src = n.thumb_url;
        im.alt = PD.displayLabel(n.label);
        const cap = document.createElement("div");
        cap.className = "muted";
        cap.textContent = PD.displayLabel(n.label) + " (" + Math.round(n.similarity * 100) + "%)";
        box.appendChild(im);
        box.appendChild(cap);
        nGrid.appendChild(box);
      });
    } else {
      nWrap.classList.add("hidden");
    }
  }

  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon(() => {
      if (lastDiagnosis) {
        renderResult(lastDiagnosis);
      }
    });

    const input = document.getElementById("leafInput");
    const btn = document.getElementById("diagnoseBtn");
    const preview = document.getElementById("previewImg");
    const errEl = document.getElementById("uploadError");

    input.addEventListener("change", () => {
      errEl.classList.add("hidden");
      const file = input.files && input.files[0];
      selectedFile = file || null;
      lastResizedBlob = null;
      btn.disabled = !selectedFile;
      if (prevPreviewUrl) {
        URL.revokeObjectURL(prevPreviewUrl);
        prevPreviewUrl = null;
      }
      if (selectedFile) {
        prevPreviewUrl = URL.createObjectURL(selectedFile);
        preview.src = prevPreviewUrl;
        preview.classList.remove("hidden");
      } else {
        preview.classList.add("hidden");
      }
    });

    btn.addEventListener("click", async () => {
      if (!selectedFile) return;
      errEl.classList.add("hidden");
      if (selectedFile.size > 8 * 1024 * 1024) {
        errEl.textContent = PD.state.strings.err_file_too_large || "FILE_TOO_LARGE";
        errEl.classList.remove("hidden");
        return;
      }
      btn.disabled = true;
      btn.textContent = PD.state.strings.btn_diagnosing || "...";
      try {
        lastResizedBlob = await resizeToMax1024(selectedFile);
        const form = new FormData();
        form.append("file", lastResizedBlob, "leaf.jpg");
        const resp = await fetch("/api/diagnose", {
          method: "POST",
          headers: { "X-Requested-With": "fetch" },
          body: form,
        });
        const data = await resp.json();
        if (!resp.ok) {
          errEl.textContent = PD.translateError(data.error_code);
          errEl.classList.remove("hidden");
        } else {
          renderResult(data);
        }
      } catch (e) {
        errEl.textContent = PD.state.strings.err_network || "NETWORK_ERROR";
        errEl.classList.remove("hidden");
      } finally {
        btn.disabled = false;
        btn.textContent = PD.state.strings.btn_diagnose || "Diagnose";
      }
    });

    document.getElementById("askEngineerBtn").addEventListener("click", () => {
      const box = document.getElementById("consultFormBox");
      const cErr = document.getElementById("consultError");
      cErr.classList.add("hidden");
      if (!PD.state.user) {
        cErr.textContent = PD.state.strings.consult_need_login || "LOGIN_REQUIRED";
        cErr.classList.remove("hidden");
      }
      box.classList.remove("hidden");
    });

    document.getElementById("submitConsultBtn").addEventListener("click", async () => {
      const cErr = document.getElementById("consultError");
      cErr.classList.add("hidden");
      if (!PD.state.user) {
        window.location.href = "/login.html";
        return;
      }
      const consent = document.getElementById("consultConsent").checked;
      if (!consent) {
        cErr.textContent = PD.state.strings.err_consent_required || "CONSENT_REQUIRED";
        cErr.classList.remove("hidden");
        return;
      }
      const imgBlob = lastResizedBlob || selectedFile;
      if (!imgBlob) return;
      const form = new FormData();
      form.append("file", imgBlob, "leaf.jpg");
      form.append("consent", "true");
      form.append("farmer_note", document.getElementById("consultNote").value || "");
      form.append("ai_result_json", JSON.stringify(lastDiagnosis || {}));
      const resp = await fetch("/api/consults", {
        method: "POST",
        headers: { "X-Requested-With": "fetch" },
        body: form,
      });
      const data = await resp.json();
      if (!resp.ok) {
        cErr.textContent = PD.translateError(data.error_code);
        cErr.classList.remove("hidden");
        return;
      }
      window.location.href = "/cases.html?id=" + data.id;
    });
  });
})();
