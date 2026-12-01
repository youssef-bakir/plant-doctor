/* What it does: Client-side AR/EN i18n, <=1024px canvas resize, and diagnosis display using textContent only. */
(function () {
  const MAX_PX = 1024;
  let lang = localStorage.getItem("pd_lang") || "ar";
  let strings = {};
  let labelMap = {};
  let selectedFile = null;
  let prevPreviewUrl = null;

  function formatFallbackLabel(code) {
    if (!code || code === "unknown") {
      return strings.unknown_label || "unknown";
    }
    return code.replace("___", " — ").replace(/_/g, " ");
  }

  function displayLabel(code) {
    const entry = labelMap[code];
    if (entry && entry[lang]) {
      return entry[lang];
    }
    return formatFallbackLabel(code);
  }

  function applyStrings() {
    document.documentElement.lang = lang;
    document.documentElement.dir = lang === "ar" ? "rtl" : "ltr";
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const k = el.getAttribute("data-i18n");
      if (strings[k]) {
        el.textContent = strings[k];
      }
    });
  }

  async function loadTranslations() {
    const [trRes, lblRes] = await Promise.all([
      fetch("/static/" + lang + ".json"),
      fetch("/api/labels"),
    ]);
    strings = await trRes.json();
    if (lblRes.ok) {
      const data = await lblRes.json();
      labelMap = data.labels || {};
    }
    applyStrings();
  }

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
      span.textContent = displayLabel(item.label) + " (" + pct + "%)";
      container.appendChild(span);
    });
  }

  function renderResult(res) {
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

    if (res.status === "blurry" || res.status === "too_small" || res.status === "invalid_image") {
      banner.classList.add("alert-danger");
      banner.textContent = strings["status_" + res.status] || res.status;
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

    if (res.status === "ok") {
      banner.classList.add("alert-ok");
    } else {
      banner.classList.add("alert-warn");
    }
    banner.textContent = strings["status_" + res.status] || res.status;
    mainPred.textContent = displayLabel(res.predicted_label);
    confVal.textContent = Math.round((res.confidence || 0) * 100) + "%";
    latVal.textContent = (res.latency_ms || 0) + " ms";

    renderChips(document.getElementById("conformalChips"), res.conformal_set || []);
    renderChips(document.getElementById("top3Chips"), res.top3 || []);

    pestBox.className = res.show_pesticide ? "alert alert-ok" : "alert alert-warn";
    pestBox.textContent = res.show_pesticide
      ? strings.pesticide_gate_open
      : strings.pesticide_gate_blocked;

    const info = labelMap[res.predicted_label];
    if (info && info["cultural_" + lang]) {
      advBox.classList.remove("hidden");
      advTxt.textContent = info["cultural_" + lang];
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
        im.alt = displayLabel(n.label);
        const cap = document.createElement("div");
        cap.className = "muted";
        cap.textContent = displayLabel(n.label) + " (" + Math.round(n.similarity * 100) + "%)";
        box.appendChild(im);
        box.appendChild(cap);
        nGrid.appendChild(box);
      });
    } else {
      nWrap.classList.add("hidden");
    }
  }

  document.addEventListener("DOMContentLoaded", () => {
    const input = document.getElementById("leafInput");
    const btn = document.getElementById("diagnoseBtn");
    const preview = document.getElementById("previewImg");
    const errEl = document.getElementById("uploadError");

    loadTranslations();

    document.getElementById("langToggle").addEventListener("click", () => {
      lang = lang === "ar" ? "en" : "ar";
      localStorage.setItem("pd_lang", lang);
      loadTranslations();
    });

    input.addEventListener("change", () => {
      errEl.classList.add("hidden");
      const file = input.files && input.files[0];
      selectedFile = file || null;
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
        errEl.textContent = strings.err_file_too_large || "FILE_TOO_LARGE";
        errEl.classList.remove("hidden");
        return;
      }
      btn.disabled = true;
      btn.textContent = strings.btn_diagnosing || "...";
      try {
        const resizedBlob = await resizeToMax1024(selectedFile);
        const form = new FormData();
        form.append("file", resizedBlob, "leaf.jpg");
        const resp = await fetch("/api/diagnose", {
          method: "POST",
          headers: { "X-Requested-With": "fetch" },
          body: form,
        });
        const data = await resp.json();
        if (!resp.ok) {
          const code = (data.error_code || "").toLowerCase();
          errEl.textContent = strings["err_" + code] || strings["status_" + code] || data.error_code || "ERROR";
          errEl.classList.remove("hidden");
        } else {
          renderResult(data);
        }
      } catch (e) {
        errEl.textContent = strings.err_network || "NETWORK_ERROR";
        errEl.classList.remove("hidden");
      } finally {
        btn.disabled = false;
        btn.textContent = strings.btn_diagnose || "Diagnose";
      }
    });

    document.getElementById("askEngineerBtn").addEventListener("click", () => {
      document.getElementById("askEngineerNotice").classList.remove("hidden");
    });
  });
})();
