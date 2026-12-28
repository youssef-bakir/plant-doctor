/* What it does: Camera/gallery/drop/paste leaf capture, scan animation, localized results, and consult submit. */
(function () {
  const MAX_PX = 1024;
  const PENDING_KEY = "pd_pending_diagnosis";
  let selectedFile = null;
  let lastBlob = null;
  let lastRes = null;
  let prevUrl = null;
  let stream = null;
  let facingMode = "environment";
  let scanTimer = null;
  let activeTab = "symptoms";

  function blobToDataUrl(blob) {
    return new Promise((resolve, reject) => {
      const fr = new FileReader();
      fr.onload = () => resolve(fr.result);
      fr.onerror = reject;
      fr.readAsDataURL(blob);
    });
  }

  function dataUrlToBlob(dataUrl) {
    const parts = String(dataUrl).split(",");
    const mime = (parts[0].match(/:(.*?);/) || [])[1] || "image/jpeg";
    const bin = atob(parts[1] || "");
    const arr = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i += 1) arr[i] = bin.charCodeAt(i);
    return new Blob([arr], { type: mime });
  }

  async function savePendingDiagnosis(blob, res) {
    try {
      const target = blob || lastBlob || selectedFile;
      if (!target || !res) return;
      const dataUrl = await blobToDataUrl(target);
      const noteEl = document.getElementById("consultNote");
      sessionStorage.setItem(PENDING_KEY, JSON.stringify({
        dataUrl: dataUrl,
        res: res,
        note: noteEl ? noteEl.value : "",
      }));
    } catch (e) {}
  }

  function clearPendingDiagnosis() {
    try { sessionStorage.removeItem(PENDING_KEY); } catch (e) {}
  }

  function restorePendingDiagnosis() {
    try {
      const raw = sessionStorage.getItem(PENDING_KEY);
      if (!raw) return;
      const saved = JSON.parse(raw);
      if (!saved || !saved.dataUrl || !saved.res) return;
      const blob = dataUrlToBlob(saved.dataUrl);
      selectedFile = blob;
      lastBlob = blob;
      lastRes = saved.res;
      if (prevUrl) URL.revokeObjectURL(prevUrl);
      prevUrl = URL.createObjectURL(blob);
      const prevEl = document.getElementById("previewImg");
      prevEl.src = prevUrl;
      prevEl.classList.add("zoomable-img");
      prevEl.onclick = () => PD.openLightbox(prevEl.src, prevEl.alt);
      document.getElementById("capturePrompt").classList.add("hidden");
      document.getElementById("previewStage").classList.remove("hidden");
      const noteEl = document.getElementById("consultNote");
      if (noteEl && saved.note) noteEl.value = saved.note;
      renderResult(saved.res);
    } catch (e) {}
  }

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
    clearPendingDiagnosis();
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
    clearPendingDiagnosis();
    selectedFile = null;
    lastBlob = null;
    lastRes = null;
    document.getElementById("resultCard").classList.add("hidden");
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
    const lang = st.lang;
    const info = st.labelMap[res.predicted_label] || {};
    const symEl = document.getElementById("planSymptomsText");
    const prevEl = document.getElementById("planPreventionText");
    const trIntro = document.getElementById("planTreatmentIntro");
    const trCard = document.getElementById("planTreatmentCard");
    const pestBox = document.getElementById("pesticideDetailBox");
    const pestList = document.getElementById("pesticideList");
    const srcRow = document.getElementById("planSourceRow");
    const srcLink = document.getElementById("planSourceLink");

    const symptoms = info["symptoms_" + lang] || info["cultural_" + lang] || st.strings.status_ok || "";
    const prevention = info["prevention_" + lang] || info["cultural_" + lang] || st.strings.no_treatment_available || "";
    if (symEl) symEl.textContent = symptoms;
    if (prevEl) prevEl.textContent = prevention;

    const isHealthy = res.predicted_label && (res.predicted_label.endsWith("___healthy") || res.predicted_label.endsWith("___healthy_plant"));
    const canChem = Boolean(res.show_pesticide && info.active_ingredients && info.active_ingredients.length);

    if (trCard) trCard.classList.toggle("hidden", Boolean(isHealthy));
    if (pestBox) pestBox.classList.add("hidden");
    if (pestList) pestList.textContent = "";

    if (!isHealthy && trIntro) {
      if (info.is_viral) {
        trIntro.textContent = st.strings.pesticide_viral_note || "";
      } else if (canChem) {
        trIntro.textContent = st.strings.plan_treatment_examples || st.strings.pesticide_gate_open || "";
        if (pestList) {
          info.active_ingredients.forEach((ing) => {
            const card = document.createElement("div");
            card.className = "pest-item";
            const trade = (lang === "ar" ? ing.trade_names_ar : ing.trade_names_en) || "";
            const active = (lang === "ar" ? ing.name_ar : ing.name_en) || "";
            const title = document.createElement("strong");
            title.textContent = trade ? trade : active;
            card.appendChild(title);

            if (trade && active) {
              const sub = document.createElement("div");
              sub.className = "pest-meta";
              sub.textContent = (lang === "ar" ? "المادة الفعّالة: " : "Active ingredient: ") + active;
              card.appendChild(sub);
            }
            if (ing.dose) {
              const ds = document.createElement("div");
              ds.className = "pest-meta";
              ds.textContent = (lang === "ar" ? "الجرعة: " : "Dose: ") + ing.dose;
              card.appendChild(ds);
            }
            if (ing.source_url) {
              const a = document.createElement("a");
              a.href = ing.source_url;
              a.target = "_blank";
              a.rel = "noopener noreferrer";
              a.className = "pest-src-link";
              a.textContent = ing.source_name || ing.source_url;
              card.appendChild(a);
            }
            pestList.appendChild(card);
          });
        }
        if (pestBox) pestBox.classList.remove("hidden");
      } else {
        trIntro.textContent = st.strings.pesticide_gate_blocked || st.strings.no_treatment_available || "";
      }
    }

    if (srcRow && srcLink) {
      if (info.source_url) {
        srcLink.href = info.source_url;
        srcLink.textContent = info.source_name || info.source_url;
        srcRow.classList.remove("hidden");
      } else {
        srcRow.classList.add("hidden");
      }
    }
  }

  function renderResult(res) {
    lastRes = res;
    if (PD.setChatContext) {
      if (res && res.predicted_label && res.status !== "blurry" && res.status !== "too_small" && res.status !== "invalid_image") {
        PD.setChatContext({
          label: res.predicted_label,
          display_name: PD.displayLabel(res.predicted_label),
          status: res.status || "",
        });
      } else {
        PD.setChatContext(null);
      }
    }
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

  let supportedCropsData = null;

  function renderSupportedCrops(filterText) {
    const chipsEl = document.getElementById("supportedCropsChips");
    const sumEl = document.getElementById("supportedCropsSummary");
    if (!chipsEl || !supportedCropsData) return;
    const lang = PD.state.lang || "ar";
    const entries = Object.entries(supportedCropsData);
    if (sumEl) {
      sumEl.textContent = (PD.state.strings.diag_supported_toggle || "Supported crops") + " (" + entries.length + ")";
    }
    const q = String(filterText || "").trim().toLowerCase();
    chipsEl.textContent = "";
    entries.forEach(([key, val]) => {
      const arName = val.ar || key;
      const enName = val.en || key;
      if (q && !arName.toLowerCase().includes(q) && !enName.toLowerCase().includes(q) && !key.toLowerCase().includes(q)) return;
      const chip = document.createElement("span");
      chip.className = "chip";
      chip.textContent = lang === "ar" ? arName : enName;
      chipsEl.appendChild(chip);
    });
  }

  PD.onReady(async () => {
    window.addEventListener("pd:leave", () => { if (typeof scanTimer !== "undefined" && scanTimer) { clearInterval(scanTimer); scanTimer = null; } }, { once: true });
    await PD.initCommon(() => {
      if (lastRes) renderResult(lastRes);
      renderSupportedCrops((document.getElementById("supportedCropsSearch") || {}).value);
    });
    fetch("/static/crops_meta.json").then((r) => r.ok ? r.json() : null).then((d) => {
      supportedCropsData = (d && d.crops) || {};
      renderSupportedCrops("");
    }).catch(() => {});
    const searchEl = document.getElementById("supportedCropsSearch");
    if (searchEl) searchEl.addEventListener("input", () => renderSupportedCrops(searchEl.value));
    if (new URLSearchParams(window.location.search).get("dev") === "1") {
      fetch("/api/health").then((r) => r.json()).then((health) => { document.getElementById("devHealthValue").textContent = health.status + " · " + health.project + " · " + health.started_at; }).catch(() => { document.getElementById("devHealthValue").textContent = PD.state.strings.err_network; });
    }
    restorePendingDiagnosis();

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
          savePendingDiagnosis(lastBlob, data);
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
    if (PD.bindListenButton) {
      PD.bindListenButton("diagListenBtn", () => {
        const st = PD.state;
        const lang = st.lang;
        if (!lastRes) {
          const title = (document.getElementById("stateCardTitle") || {}).textContent?.trim() || "";
          const sub = (document.getElementById("stateCardSub") || {}).textContent?.trim() || "";
          return [title, sub].filter(Boolean).join(". ");
        }

        const info = st.labelMap[lastRes.predicted_label] || {};
        const fullLbl = PD.displayLabel(lastRes.predicted_label);
        const parts = fullLbl.split("—");
        const crop = (parts[0] || fullLbl).trim();
        const cond = (parts.slice(1).join("—") || fullLbl).trim();
        const symptoms = (info["symptoms_" + lang] || "").trim();
        const prevention = (info["prevention_" + lang] || info["cultural_" + lang] || "").trim();
        const canChem = Boolean(lastRes.show_pesticide && info.active_ingredients && info.active_ingredients.length);
        const isViral = Boolean(info.is_viral);
        const isHealthy = lastRes.predicted_label && (lastRes.predicted_label.endsWith("___healthy") || lastRes.predicted_label.endsWith("___healthy_plant"));

        if (lang === "ar") {
          const lines = ["أهلاً بحضرتك في ثِمار."];
          if (lastRes.predicted_label === "unknown" || lastRes.status === "unknown") {
            lines.push("الصُّورَة دِي مِش واضِحَة كِفايَة أو خارِج المَحاصِيل المَدعُومَة حالياً. صَوَّر الوَرَقَة مِن قَرِيب في ضوء النهار، أو ابعَتها لِمُهَندِس زِراعي مُعتمَد.");
            return lines.join(" ");
          }
          if (isHealthy) {
            lines.push("خَبَر حِلو! حَسَب الصُّورَة، وَرَقَة " + crop + " بايِن إنَّها سَليمَة وَكُويِّسَة.");
            if (prevention) lines.push("عَشان تِحافِظ عَلَيها: " + prevention);
            return lines.join(" ");
          }
          lines.push("حَسَب الصُّورَة اللي رَفَعتَها، المَحصُول هُوَ " + crop + "، والأَقْرَب لِلعَلامات الظّاهِرَة هُوَ " + cond + ".");
          if (symptoms) {
            lines.push("الأَعراض الواضْحَة: " + symptoms);
          }
          if (prevention) {
            lines.push("خُطَّة الوِقايَة والرِّعايَة: " + prevention);
          }
          if (isViral) {
            lines.push("العِلاج: الإِصابَة دِي فِيرُوسِيَّة، مَافِيش مَبيد كيميائي بيِعالِجها. أَهَمّ حاجَة تِشيل النَّباتات المُصابَة وتِكافِح الحَشَرات النّاقِلَة.");
          } else if (canChem) {
            const ings = info.active_ingredients.map((ing) => {
              const trade = ing.trade_names_ar || ing.name_ar || "";
              const act = ing.name_ar || ing.name_en || "";
              return trade && trade !== act ? (trade + "، بالمادة الفعّالة " + act) : act;
            }).filter(Boolean);
            if (ings.length) {
              lines.push("أَمْثِلَة المُبيدات المَعروفَة: " + ings.join("، أو ") + ". وَتَأَكَّد دايْماً إِنَّ العُبوَّة مُسجَّلَة في مِصر وَالتَزِم بِجُرعَة المُلصَق وَفَترَة الأَمان.");
            }
          } else {
            lines.push("بالنِّسبَة لِلعِلاج الكيميائي، الأَفضَل تِسأَل مُهَندِس زِراعي مُعتمَد قَبْل أَي رَشّ عَشان سَلامِة مَحصُولَك.");
          }
          return lines.join(" ");
        }

        // English full plan (NO other possibilities list!)
        const lines = ["Here is your full care plan from Thimar."];
        if (lastRes.predicted_label === "unknown" || lastRes.status === "unknown") {
          lines.push("This photo is unclear or outside our supported crops. Please retake a close daylight photo of a single leaf, or ask a verified agronomist.");
          return lines.join(" ");
        }
        if (isHealthy) {
          lines.push("Good news: this " + crop + " leaf looks healthy.");
          if (prevention) lines.push("To keep it healthy: " + prevention);
          return lines.join(" ");
        }
        lines.push("Based on your photo, the crop looks like " + crop + ", and the closest match is " + cond + ".");
        if (symptoms) lines.push("Key symptoms: " + symptoms);
        if (prevention) lines.push("Prevention and care: " + prevention);
        if (isViral) {
          lines.push("Treatment: this is a viral disease, so no chemical pesticide cures it. Remove infected plants and control insect vectors.");
        } else if (canChem) {
          const ings = info.active_ingredients.map((ing) => {
            const trade = ing.trade_names_en || ing.name_en || "";
            const act = ing.name_en || "";
            return trade && trade !== act ? (trade + " (" + act + ")") : act;
          }).filter(Boolean);
          if (ings.length) {
            lines.push("Common pesticide examples: " + ings.join(", or ") + ". Always verify official registration in Egypt and follow the label dose and pre-harvest interval.");
          }
        } else {
          lines.push("For chemical treatment, please consult a verified agronomist before applying any spray.");
        }
        return lines.join(" ");
      });
    }
    const cropWxBtn = document.getElementById("checkCropWeatherBtn");
    if (cropWxBtn) {
      cropWxBtn.addEventListener("click", () => {
        if (lastRes && lastRes.predicted_label && lastRes.predicted_label !== "unknown") {
          const rawCrop = String(lastRes.predicted_label).split("___")[0].toLowerCase();
          const key = rawCrop.split("_")[0];
          try { localStorage.setItem("pd_wx_crop", key); } catch (e) {}
        }
        window.location.href = "/weather.html";
      });
    }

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
        await savePendingDiagnosis(lastBlob || selectedFile, lastRes);
        window.location.href = "/login.html?next=" + encodeURIComponent("/diagnose.html");
        return;
      }
      const cErr = document.getElementById("consultError");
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
      clearPendingDiagnosis();
      window.location.href = "/cases.html?id=" + data.id;
    });
  });
})();
