/* What it does: Farmer messenger view, status filters, 5s polling chat with sound cue, and scan timeline. */
(function () {
  let cases = [];
  let activeId = null;
  let filterStatus = "all";
  let lastMsgId = 0;
  let pollTimer = null;
  let selectedStars = 5;

  function playNotifyTone() {
    const chk = document.getElementById("soundToggle");
    if (!chk || !chk.checked || !window.AudioContext) return;
    try {
      const ctx = new AudioContext();
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.frequency.value = 660;
      gain.gain.value = 0.05;
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + 0.12);
    } catch (e) {}
  }

  function renderCasesList() {
    const listEl = document.getElementById("casesList");
    const emptyEl = document.getElementById("casesEmpty");
    listEl.textContent = "";
    const filtered = cases.filter((c) => filterStatus === "all" || c.status === filterStatus);
    if (!filtered.length) {
      emptyEl.classList.remove("hidden");
      return;
    }
    emptyEl.classList.add("hidden");
    filtered.forEach((c) => {
      const item = document.createElement("div");
      item.className = "case-item" + (c.id === activeId ? " selected" : "");
      const title = document.createElement("strong");
      const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
      title.textContent = PD.displayLabel(pred);
      const meta = document.createElement("div");
      meta.className = "muted";
      meta.textContent = (PD.state.strings["case_status_" + c.status] || c.status) + " · " + String(c.created_at).slice(0, 10);
      item.appendChild(title);
      item.appendChild(meta);
      item.addEventListener("click", () => selectCase(c.id));
      listEl.appendChild(item);
    });
  }

  function renderCaseDetail(c) {
    document.getElementById("caseDetailCard").classList.remove("hidden");
    const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
    document.getElementById("caseTitle").textContent = PD.displayLabel(pred);
    const badge = document.getElementById("caseStatusBadge");
    badge.className = "badge " + (c.status === "closed" ? "" : "badge-accent");
    badge.textContent = PD.state.strings["case_status_" + c.status] || c.status;

    const photoEl = document.getElementById("casePhoto");
    photoEl.src = "/api/consults/" + c.id + "/image";
    photoEl.onclick = () => PD.openLightbox(photoEl.src, PD.displayLabel(pred));
    document.getElementById("caseFarmerNote").textContent = c.farmer_note || "-";
    const match = document.getElementById("caseMatch");
    const matchValue = c.ai_result && c.ai_result.confidence;
    const hasMatch = typeof matchValue === "number" && Number.isFinite(matchValue);
    match.classList.toggle("hidden", !hasMatch);
    if (hasMatch) match.querySelector("strong").textContent = Math.round(matchValue * 100) + "%";

    const top3El = document.getElementById("caseTop3");
    top3El.textContent = "";
    ((c.ai_result && c.ai_result.top3) || []).forEach((t) => {
      const chip = document.createElement("span");
      chip.className = "chip";
      const name = document.createElement("span"); name.textContent = PD.displayLabel(t.label);
      chip.className = "match-candidate"; chip.appendChild(name);
      if (typeof t.confidence === "number" && Number.isFinite(t.confidence)) { const score = document.createElement("span"); score.className = "match-candidate-score"; score.textContent = PD.state.strings.match + ": " + Math.round(t.confidence * 100) + "%"; chip.appendChild(score); }
      top3El.appendChild(chip);
    });

    const vBox = document.getElementById("verdictBox");
    if (c.verdict_label) {
      vBox.classList.remove("hidden");
      document.getElementById("verdictLabelText").textContent = PD.displayLabel(c.verdict_label);
      document.getElementById("verdictNoteText").textContent = c.verdict_note || "";
    } else {
      vBox.classList.add("hidden");
    }

    const engBox = document.getElementById("caseEngineerBox");
    if (c.engineer_id) {
      engBox.classList.remove("hidden");
      const engDisplayName = c.engineer_full_name || c.engineer_username || "-";
      const avWrap = document.getElementById("caseEngAvatarWrap");
      avWrap.textContent = "";
      if (c.engineer_avatar) {
        const av = document.createElement("img");
        av.src = "/api/auth/avatar/" + encodeURIComponent(c.engineer_avatar);
        av.alt = engDisplayName;
        av.className = "account-avatar";
        avWrap.appendChild(av);
      } else {
        const ini = document.createElement("span");
        ini.className = "account-avatar account-initial";
        ini.textContent = engDisplayName.charAt(0).toUpperCase();
        avWrap.appendChild(ini);
      }
      document.getElementById("caseEngName").textContent = engDisplayName;
      document.getElementById("caseEngRating").textContent = c.engineer_rating_count
        ? ("★ " + c.engineer_avg_rating + " (" + c.engineer_rating_count + ")")
        : PD.state.strings.rating_none;
      const bioEl = document.getElementById("caseEngBio");
      bioEl.textContent = c.engineer_bio || "";
      bioEl.classList.toggle("hidden", !c.engineer_bio);
    } else {
      engBox.classList.add("hidden");
    }

    const rateBox = document.getElementById("ratingBox");
    const rateForm = document.getElementById("ratingForm");
    const rateDisp = document.getElementById("ratingDisplay");
    if (c.status === "closed") {
      rateBox.classList.remove("hidden");
      if (c.rating) {
        rateForm.classList.add("hidden");
        rateDisp.classList.remove("hidden");
        rateDisp.textContent = "★".repeat(c.rating) + "☆".repeat(5 - c.rating);
      } else {
        rateDisp.classList.add("hidden");
        rateForm.classList.remove("hidden");
        selectedStars = 5;
        document.querySelectorAll("#ratingStars .tab-btn").forEach((b) => b.classList.toggle("active", parseInt(b.getAttribute("data-star"), 10) === 5));
      }
    } else {
      rateBox.classList.add("hidden");
    }
  }

  async function pollMessages(reset) {
    if (!activeId) return;
    const chatBox = document.getElementById("chatBox");
    if (reset) { lastMsgId = 0; chatBox.textContent = ""; }
    const resp = await fetch("/api/consults/" + activeId + "/messages?after=" + lastMsgId);
    if (!resp.ok) return;
    const msgs = (await resp.json()).messages || [];
    if (!reset && msgs.length) playNotifyTone();
    msgs.forEach((m) => {
      lastMsgId = Math.max(lastMsgId, m.id);
      const b = document.createElement("div");
      const isMine = PD.state.user && m.sender_id === PD.state.user.id;
      b.className = "msg-bubble" + (isMine ? " mine" : "");
      const meta = document.createElement("div");
      meta.className = "msg-meta";
      if (m.sender_avatar) {
        const av = document.createElement("img");
        av.src = "/api/auth/avatar/" + encodeURIComponent(m.sender_avatar);
        av.alt = m.sender_username;
        av.style.inlineSize = "18px";
        av.style.blockSize = "18px";
        av.style.borderRadius = "50%";
        av.style.objectFit = "cover";
        av.style.verticalAlign = "middle";
        av.style.marginInlineEnd = "4px";
        meta.appendChild(av);
      }
      const metaTxt = document.createElement("span");
      metaTxt.textContent = m.sender_username + " · " + String(m.created_at).slice(11, 16);
      meta.appendChild(metaTxt);
      const body = document.createElement("div");
      body.textContent = m.text;
      b.appendChild(meta);
      if (m.text) b.appendChild(body);
      (m.images || []).forEach((fname) => {
        const im = document.createElement("img");
        im.src = "/api/consults/" + activeId + "/chat-image/" + encodeURIComponent(fname);
        im.alt = PD.state.strings.alt_chat_photo;
        im.className = "zoomable-img";
        im.style.maxInlineSize = "160px";
        im.style.borderRadius = "8px";
        im.style.marginBlockStart = "4px";
        im.addEventListener("click", () => PD.openLightbox(im.src, im.alt));
        b.appendChild(im);
      });
      chatBox.appendChild(b);
    });
    if (msgs.length) chatBox.scrollTop = chatBox.scrollHeight;
  }

  async function selectCase(cid) {
    activeId = cid;
    renderCasesList();
    const resp = await fetch("/api/consults/" + cid);
    if (!resp.ok) return;
    renderCaseDetail((await resp.json()).consultation);
    await pollMessages(true);
    if (pollTimer) clearInterval(pollTimer);
    pollTimer = setInterval(() => pollMessages(false), 5000);
  }

  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon(() => {
      renderCasesList();
      if (activeId) {
        const found = cases.find((x) => x.id === activeId);
        if (found) renderCaseDetail(found);
      }
    });
    if (!PD.state.user) return;

    document.querySelectorAll("#statusFilterBar .tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        filterStatus = btn.getAttribute("data-status");
        document.querySelectorAll("#statusFilterBar .tab-btn").forEach((x) => x.classList.toggle("active", x === btn));
        renderCasesList();
      });
    });

    const res = await fetch("/api/consults");
    if (res.ok) {
      cases = (await res.json()).consultations || [];
      renderCasesList();
      const qId = parseInt(new URLSearchParams(window.location.search).get("id"), 10);
      if (qId && cases.some((c) => c.id === qId)) selectCase(qId);
      else if (cases.length) selectCase(cases[0].id);
    }

    const sendBtn = document.getElementById("sendMsgBtn");
    const inp = document.getElementById("chatInput");
    const fInp = document.getElementById("chatFiles");
    const chatErr = document.getElementById("chatErr");
    document.querySelectorAll("#ratingStars .tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        selectedStars = parseInt(btn.getAttribute("data-star"), 10) || 5;
        document.querySelectorAll("#ratingStars .tab-btn").forEach((x) => x.classList.toggle("active", x === btn));
      });
    });

    document.getElementById("submitRatingBtn").addEventListener("click", async () => {
      if (!activeId) return;
      const resp = await PD.postJson("/api/consults/" + activeId + "/rate", { rating: selectedStars });
      if (resp.ok) {
        const data = await resp.json();
        PD.showToast(PD.state.strings.rate_saved);
        if (data.consultation) {
          const idx = cases.findIndex((x) => x.id === data.consultation.id);
          if (idx >= 0) cases[idx] = data.consultation;
          renderCasesList();
          renderCaseDetail(data.consultation);
        } else {
          await selectCase(activeId);
        }
      }
    });
    const sendFn = async () => {
      if (!activeId) return;
      const files = Array.from(fInp.files || []);
      if (!inp.value.trim() && !files.length) return;
      if (files.length > 3) {
        PDFilePicker.showError(fInp, "err_too_many_images");
        return;
      }
      PDFilePicker.clearError(fInp);
      chatErr.classList.add("hidden");
      sendBtn.disabled = true;
      sendBtn.textContent = PD.state.strings.msg_sending;
      let resp;
      if (files.length) {
        const form = new FormData();
        form.append("text", inp.value);
        files.forEach((f) => form.append("files", f));
        resp = await fetch("/api/consults/" + activeId + "/messages", { method: "POST", headers: { "X-Requested-With": "fetch" }, body: form });
      } else {
        resp = await PD.postJson("/api/consults/" + activeId + "/messages", { text: inp.value });
      }
      if (resp.ok) { inp.value = ""; fInp.value = ""; PDFilePicker.sync(fInp); await pollMessages(false); }
      sendBtn.disabled = false;
      sendBtn.textContent = PD.state.strings.btn_send_msg;
    };
    sendBtn.addEventListener("click", sendFn);
    inp.addEventListener("keydown", (e) => { if (e.key === "Enter") sendFn(); });
  });
})();
