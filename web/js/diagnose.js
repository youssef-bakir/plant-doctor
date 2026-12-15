/* What it does: Camera/gallery/drop/paste leaf capture, scan animation, localized results, and consult submit. */
(function () {
  const MAX_PX = 1024;
  let selectedFile = null;
  let lastBlob = null;
  let lastRes = null;
  let prevUrl = null;
  let stream = null;
  let facingMode = "environment";
  let scanTimer = null;
  let activeTab = "symptoms";

  function resizeToMax1024(fileOrBlob) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      const objUrl = URL.createObjectURL(fileOrBlob);
      img.onload = () => {
        URL.revokeObjectURL(objUrl);
        let w = img.naturalWidth;
        let h = img.naturalHeight;
        if (Math.max(w, h) > MAX_PX) {
          const s = MAX_PX / Math.max(w, h);
          w = Math.round(w * s);
          h = Math.round(h * s);
        }
        const canvas = document.createElement("canvas");
        canvas.width = w;
        canvas.height = h;
        canvas.getContext("2d").drawImage(img, 0, 0, w, h);
        canvas.toBlob((b) => (b ? resolve(b) : reject(new Error("blob_failed"))), "image/jpeg", 0.9);
      };
      img.onerror = () => {
        URL.revokeObjectURL(objUrl);
        reject(new Error("decode_failed"));
      };
      img.src = objUrl;
    });
  }

  function saveLocalHistory(res) {
    try {
      const list = JSON.parse(localStorage.getItem("pd_history") || "[]");
      list.unshift({
        label: res.predicted_label || "unknown",
        status: res.status,
        confidence: res.confidence || 0,
        at: new Date().toISOString(),
      });
      localStorage.setItem("pd_history", JSON.stringify(list.slice(0, 15)));
    } catch (e) {}
  }

  function setPreviewFile(file) {
    if (!file) return;
    selectedFile = file;
    lastBlob = null;
    document.getElementById("uploadError").classList.add("hidden");
    if (prevUrl) URL.revokeObjectURL(prevUrl);
    prevUrl = URL.createObjectURL(file);
    const prevEl = document.getElementById("previewImg");
    prevEl.src = prevUrl;
    prevEl.classList.add("zoomable-img");
    prevEl.onclick = () => PD.openLightbox(prevEl.src, prevEl.alt);
    document.getElementById("capturePrompt").classList.add("hidden");
    document.getElementById("previewStage").classList.remove("hidden");
    document.getElementById("resultCard").classList.add("hidden");
  }

  function resetCapture(openGallery) {
    selectedFile = null;
    lastBlob = null;
    document.getElementById("previewStage").classList.add("hidden");
    document.getElementById("capturePrompt").classList.remove("hidden");
    if (openGallery) document.getElementById("galleryInput").click();
  }

  function makeStateIcon(kind) {
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("width", "32");
    svg.setAttribute("height", "32");
    svg.setAttribute("viewBox", "0 0 24 24");
    svg.setAttribute("fill", "none");
    svg.setAttribute("stroke", "currentColor");
    svg.setAttribute("stroke-width", "2");
    const p = document.createElementNS("http://www.w3.org/2000/svg", "path");
    if (kind === "ok") p.setAttribute("d", "M20 6L9 17l-5-5");
    else if (kind === "warn") p.setAttribute("d", "M12 9v4m0 4h.01M10.3 3.86L1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z");
    else p.setAttribute("d", "M12 2a10 10 0 1 0 10 10A10 10 0 0 0 12 2zm1 15h-2v-2h2zm0-4h-2V7h2z");
    svg.appendChild(p);
    return svg;
  }

  function renderChips(el, items, showMatch) {
    el.textContent = "";
    (items || []).forEach((it) => {
      const sp = document.createElement("span");
      sp.className = showMatch ? "match-candidate" : "chip";
      const name = document.createElement("span");
      name.textContent = PD.displayLabel(it.label);
      sp.appendChild(name);
      if (showMatch && typeof it.confidence === "number" && Number.isFinite(it.confidence)) {
        const score = document.createElement("span");
        score.className = "match-candidate-score";
        score.textContent = PD.state.strings.match + ": " + Math.round(Number(it.confidence) * 100) + "%";
        sp.appendChild(score);
      }
      el.appendChild(sp);
    });
  }

  function renderTabs(res) {
    const st = PD.state;
    const info = st.labelMap[res.predicted_label] || {};
    const bodyEl = document.getElementById("tabBodyText");
    const pestBox = document.getElementById("pesticideDetailBox");
    const pestList = document.getElementById("pesticideList");
    const trBtn = document.getElementById("treatmentTabBtn");
    const canChem = Boolean(res.show_pesticide && info.active_ingredients && info.active_ingredients.length);
    trBtn.classList.toggle("hidden", !canChem && !info.is_viral);

    document.querySelectorAll(".tab-btn").forEach((b) => {
      b.classList.toggle("active", b.getAttribute("data-tab") === activeTab);
    });

    pestBox.classList.add("hidden");
    const cultural = info["cultural_" + st.lang] || "";
    if (activeTab === "symptoms") {
      bodyEl.textContent = PD.displayLabel(res.predicted_label) + " — " + (cultural || st.strings.status_ok);
    } else if (activeTab === "care") {
      bodyEl.textContent = cultural || st.strings.no_treatment_available;
    } else {
      bodyEl.textContent = info.is_viral ? st.strings.pesticide_viral_note : (canChem ? st.strings.pesticide_gate_open : st.strings.no_treatment_available);
      if (canChem && !info.is_viral) {
        pestList.textContent = "";
        info.active_ingredients.forEach((ing) => {
          const li = document.createElement("li");
          li.textContent = (st.lang === "ar" ? ing.name_ar : ing.name_en) + " (" + ing.dose + " — " + ing.source_name + ")";
          pestList.appendChild(li);
        });
        pestBox.classList.remove("hidden");
      }
    }
  }

  function renderResult(res) {
    lastRes = res;
    const st = PD.state;
    const card = document.getElementById("resultCard");
    const stateBox = document.getElementById("stateVisualBox");
    const iconWrap = document.getElementById("stateIconWrap");
    const stateTitle = document.getElementById("stateCardTitle");
    const stateSub = document.getElementById("stateCardSub");
    const body = document.getElementById("fullDiagBody");

    card.classList.remove("hidden");
    iconWrap.textContent = "";
    document.getElementById("consultFormBox").classList.add("hidden");

    const badStates = ["blurry", "too_small", "invalid_image"];
    if (badStates.includes(res.status)) {
      stateBox.className = "alert alert-danger";
      iconWrap.appendChild(makeStateIcon("warn"));
      stateTitle.textContent = st.strings.bad_photo_card_title;
      stateSub.textContent = st.strings["status_" + res.status] || res.status;
      body.classList.add("hidden");
      document.getElementById("techDetailsBox").classList.add("hidden");
      return;
    }

    const isDev = new URLSearchParams(window.location.search).get("dev") === "1";
    document.getElementById("techDetailsBox").classList.toggle("hidden", !isDev);
    body.classList.remove("hidden");

    if (res.status === "unknown") {
      stateBox.className = "alert alert-accent";
      iconWrap.appendChild(makeStateIcon("info"));
      stateTitle.textContent = st.strings.unknown_card_title;
      stateSub.textContent = st.strings.status_unknown;
    } else if (res.status === "uncertain_healthy" || (res.predicted_label || "").includes("___healthy")) {
      stateBox.className = "alert alert-ok";
      iconWrap.appendChild(makeStateIcon("ok"));
      stateTitle.textContent = st.strings.healthy_card_title;
      stateSub.textContent = st.strings["status_" + res.status] || "";
    } else {
      stateBox.className = "alert alert-ok";
      iconWrap.appendChild(makeStateIcon("ok"));
      stateTitle.textContent = st.strings.status_ok;
      stateSub.textContent = res.show_pesticide ? st.strings.pesticide_gate_open : st.strings.pesticide_gate_blocked;
    }

    const fullLbl = PD.displayLabel(res.predicted_label);
    const parts = fullLbl.split("—");
    document.getElementById("cropBadge").textContent = parts[0] ? parts[0].trim() : fullLbl;
    document.getElementById("mainPred").textContent = parts[1] ? parts.slice(1).join("—").trim() : fullLbl;

    const hasMatch = typeof res.confidence === "number" && Number.isFinite(res.confidence);
    document.getElementById("matchCircle").classList.toggle("hidden", !hasMatch);
    const pct = hasMatch ? Math.round(res.confidence * 100) : 0;
    document.getElementById("confValue").textContent = pct + "%";
    document.getElementById("confRing").style.setProperty("--pct", pct + "%");

    renderChips(document.getElementById("top3Chips"), res.top3 || [], true);
    renderChips(document.getElementById("conformalChips"), res.conformal_set || []);
    document.getElementById("cutoffValue").textContent = String(res.conformal_prob_cutoff ?? "-");
    document.getElementById("latencyValue").textContent = (res.latency_ms || 0) + " ms";

    activeTab = "symptoms";
    renderTabs(res);

    const nWrap = document.getElementById("neighborsWrap");
    const nGrid = document.getElementById("neighborsCarousel");
    nGrid.textContent = "";
    const neighs = res.neighbors || [];
    if (neighs.length) {
      nWrap.classList.remove("hidden");
      neighs.forEach((n) => {
        const c = document.createElement("div");
        c.className = "neighbor-card";
        const im = document.createElement("img");
        im.src = n.thumb_url;
        im.alt = PD.displayLabel(n.label);
        im.className = "zoomable-img";
        const cap = document.createElement("div");
        cap.className = "muted";
        const isDev = new URLSearchParams(window.location.search).get("dev") === "1";
        cap.textContent = PD.displayLabel(n.label) + (isDev ? " (" + Math.round(n.similarity * 100) + "%)" : "");
        im.addEventListener("click", () => PD.openLightbox(im.src, cap.textContent));
        c.appendChild(im);
        c.appendChild(cap);
        nGrid.appendChild(c);
      });
    } else {
      nWrap.classList.add("hidden");
    }
  }

  function startScanAnim() {
    document.getElementById("scanBeam").classList.remove("hidden");
    const txt = document.getElementById("scanStepText");
    txt.classList.remove("hidden");
    const steps = [PD.state.strings.scan_step_1, PD.state.strings.scan_step_2, PD.state.strings.scan_step_3];
    let i = 0;
    txt.textContent = steps[0] || "";
    scanTimer = setInterval(() => {
      i = (i + 1) % steps.length;
      txt.textContent = steps[i] || "";
    }, 2200);
  }

  function stopScanAnim() {
    if (scanTimer) clearInterval(scanTimer);
    scanTimer = null;
    document.getElementById("scanBeam").classList.add("hidden");
    document.getElementById("scanStepText").classList.add("hidden");
  }

  async function openDesktopCamera() {
    const modal = document.getElementById("cameraModal");
    const errEl = document.getElementById("cameraErr");
    errEl.classList.add("hidden");
    modal.classList.remove("hidden");
    if (stream) stream.getTracks().forEach((t) => t.stop());
    try {
      stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: facingMode } });
      document.getElementById("cameraVideo").srcObject = stream;
    } catch (e) {
      errEl.textContent = PD.state.strings.cam_denied;
      errEl.classList.remove("hidden");
    }
  }

  function closeCamera() {
    if (stream) stream.getTracks().forEach((t) => t.stop());
    stream = null;
    document.getElementById("cameraModal").classList.add("hidden");
  }

  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon(() => {
      if (lastRes) renderResult(lastRes);
    });
    if (new URLSearchParams(window.location.search).get("dev") === "1") {
      fetch("/api/health").then((r) => r.json()).then((health) => { document.getElementById("devHealthValue").textContent = health.status + " · " + health.project + " · " + health.started_at; }).catch(() => { document.getElementById("devHealthValue").textContent = PD.state.strings.err_network; });
    }

    const gal = document.getElementById("galleryInput");
    const mob = document.getElementById("mobileCamInput");
    document.getElementById("galleryBtn").addEventListener("click", () => gal.click());
    document.getElementById("cameraBtn").addEventListener("click", () => {
      const coarse = window.matchMedia && window.matchMedia("(pointer: coarse)").matches;
      if (coarse || !navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) mob.click();
      else openDesktopCamera();
    });
    gal.addEventListener("change", () => gal.files[0] && setPreviewFile(gal.files[0]));
    mob.addEventListener("change", () => mob.files[0] && setPreviewFile(mob.files[0]));
    document.getElementById("retakeBtn").addEventListener("click", () => resetCapture(false));
    document.getElementById("replaceBtn").addEventListener("click", () => resetCapture(true));

    document.getElementById("camCloseBtn").addEventListener("click", closeCamera);
    document.getElementById("camSwitchBtn").addEventListener("click", () => {
      facingMode = facingMode === "environment" ? "user" : "environment";
      openDesktopCamera();
    });
    document.getElementById("camCaptureBtn").addEventListener("click", () => {
      const vid = document.getElementById("cameraVideo");
      if (!vid.videoWidth) return;
      const c = document.createElement("canvas");
      c.width = vid.videoWidth;
      c.height = vid.videoHeight;
      c.getContext("2d").drawImage(vid, 0, 0);
      c.toBlob((blob) => {
        if (blob) setPreviewFile(blob);
        closeCamera();
      }, "image/jpeg", 0.92);
    });

    const dz = document.getElementById("dropZone");
    dz.addEventListener("dragover", (e) => { e.preventDefault(); dz.classList.add("drag-over"); });
    dz.addEventListener("dragleave", () => dz.classList.remove("drag-over"));
    dz.addEventListener("drop", (e) => {
      e.preventDefault();
      dz.classList.remove("drag-over");
      if (e.dataTransfer.files && e.dataTransfer.files[0]) setPreviewFile(e.dataTransfer.files[0]);
    });
    window.addEventListener("paste", (e) => {
      const items = e.clipboardData && e.clipboardData.items;
      if (!items) return;
      for (const it of items) {
        if (it.type.startsWith("image/")) {
          setPreviewFile(it.getAsFile());
          break;
        }
      }
    });

    document.querySelectorAll(".tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        activeTab = btn.getAttribute("data-tab");
        if (lastRes) renderTabs(lastRes);
      });
    });

    document.getElementById("diagnoseBtn").addEventListener("click", async () => {
      if (!selectedFile) return;
      const errEl = document.getElementById("uploadError");
      const btn = document.getElementById("diagnoseBtn");
      errEl.classList.add("hidden");
      btn.disabled = true;
      startScanAnim();
      try {
        lastBlob = await resizeToMax1024(selectedFile);
        const form = new FormData();
        form.append("file", lastBlob, "leaf.jpg");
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
          saveLocalHistory(data);
          renderResult(data);
        }
      } catch (e) {
        errEl.textContent = PD.state.strings.err_network;
        errEl.classList.remove("hidden");
      } finally {
        stopScanAnim();
        btn.disabled = false;
      }
    });

    document.getElementById("printReportBtn").addEventListener("click", () => window.print());

    document.getElementById("askEngineerBtn").addEventListener("click", () => {
      const cErr = document.getElementById("consultError");
      cErr.classList.add("hidden");
      if (!PD.state.user) {
        cErr.textContent = PD.state.strings.consult_need_login;
        cErr.classList.remove("hidden");
      }
      document.getElementById("consultFormBox").classList.remove("hidden");
    });

    document.getElementById("submitConsultBtn").addEventListener("click", async () => {
      if (!PD.state.user) {
        window.location.href = "/login.html";
        return;
      }
      const cErr = document.getElementById("consultError");
      if (!document.getElementById("consultConsent").checked) {
        cErr.textContent = PD.state.strings.err_consent_required;
        cErr.classList.remove("hidden");
        return;
      }
      const form = new FormData();
      form.append("file", lastBlob || selectedFile, "leaf.jpg");
      form.append("consent", "true");
      form.append("farmer_note", document.getElementById("consultNote").value || "");
      form.append("ai_result_json", JSON.stringify(lastRes || {}));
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
