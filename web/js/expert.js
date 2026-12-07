/* What it does: Engineer dashboard stats bars, case queue cards, 5s polling chat, and verdict dialog. */
(function () {
  let queue = [];
  let activeId = null;
  let lastMsgId = 0;
  let pollTimer = null;

  function fillVerdictOptions() {
    const sel = document.getElementById("verdictSelect");
    const prev = sel.value;
    sel.textContent = "";
    Object.keys(PD.state.labelMap).forEach((k) => {
      const opt = document.createElement("option");
      opt.value = k;
      opt.textContent = PD.displayLabel(k);
      sel.appendChild(opt);
    });
    if (prev) sel.value = prev;
  }

  async function loadStats() {
    const resp = await fetch("/api/expert/stats");
    if (!resp.ok) return;
    const s = await resp.json();
    document.getElementById("statAnswered").textContent = String(s.cases_answered);
    document.getElementById("statResp").textContent = String(s.avg_response_minutes);
    document.getElementById("statTop1").textContent = Math.round(s.top1_agreement_rate * 100) + "%";
    document.getElementById("statTop3").textContent = Math.round(s.top3_agreement_rate * 100) + "%";

    const bars = document.getElementById("agreementBars");
    bars.textContent = "";
    (s.per_disease || []).forEach((row) => {
      const wrap = document.createElement("div");
      wrap.style.marginBlockEnd = "0.55rem";
      const lbl = document.createElement("div");
      lbl.className = "muted";
      lbl.textContent = PD.displayLabel(row.label) + " (" + row.cases + ") — Top-1: " + Math.round(row.top1_rate * 100) + "%";
      const track = document.createElement("div");
      track.className = "bar-track";
      const fill = document.createElement("div");
      fill.className = "bar-fill";
      fill.style.inlineSize = Math.round(row.top1_rate * 100) + "%";
      track.appendChild(fill);
      wrap.appendChild(lbl);
      wrap.appendChild(track);
      bars.appendChild(wrap);
    });
  }

  function renderQueue() {
    const qEl = document.getElementById("expertQueue");
    qEl.textContent = "";
    queue.forEach((c) => {
      const card = document.createElement("div");
      card.className = "case-item" + (c.id === activeId ? " selected" : "");
      card.style.display = "flex";
      card.style.gap = "0.65rem";
      card.style.alignItems = "center";

      const thumb = document.createElement("img");
      thumb.src = "/api/consults/" + c.id + "/image";
      thumb.alt = PD.state.strings.alt_case_photo;
      thumb.style.inlineSize = "56px";
      thumb.style.blockSize = "56px";
      thumb.style.objectFit = "cover";
      thumb.style.borderRadius = "8px";

      const info = document.createElement("div");
      const title = document.createElement("strong");
      const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
      title.textContent = c.farmer_username + " — " + PD.displayLabel(pred);
      const meta = document.createElement("div");
      meta.className = "muted";
      meta.textContent = (PD.state.strings["case_status_" + c.status] || c.status) + " · " + String(c.created_at).slice(0, 10);
      info.appendChild(title);
      info.appendChild(meta);

      card.appendChild(thumb);
      card.appendChild(info);
      card.addEventListener("click", () => selectCase(c.id));
      qEl.appendChild(card);
    });
  }

  async function pollMessages(reset) {
    if (!activeId) return;
    const chatBox = document.getElementById("expChatBox");
    if (reset) { lastMsgId = 0; chatBox.textContent = ""; }
    const resp = await fetch("/api/consults/" + activeId + "/messages?after=" + lastMsgId);
    if (!resp.ok) return;
    const msgs = (await resp.json()).messages || [];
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
        im.style.maxInlineSize = "160px";
        im.style.borderRadius = "8px";
        im.style.marginBlockStart = "4px";
        im.style.cursor = "pointer";
        im.addEventListener("click", () => {
          document.getElementById("expViewerImg").src = im.src;
          document.getElementById("expViewerModal").classList.remove("hidden");
        });
        b.appendChild(im);
      });
      chatBox.appendChild(b);
    });
    if (msgs.length) chatBox.scrollTop = chatBox.scrollHeight;
  }

  async function selectCase(cid) {
    activeId = cid;
    renderQueue();
    const resp = await fetch("/api/consults/" + cid);
    if (!resp.ok) return;
    const c = (await resp.json()).consultation;
    document.getElementById("expertDetailCard").classList.remove("hidden");
    const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
    document.getElementById("expCaseTitle").textContent = PD.displayLabel(pred);
    document.getElementById("expPhoto").src = "/api/consults/" + c.id + "/image";
    document.getElementById("expFarmerNote").textContent = c.farmer_note || "-";
    const match = document.getElementById("expMatch");
    const matchValue = c.ai_result && c.ai_result.confidence;
    const hasMatch = typeof matchValue === "number" && Number.isFinite(matchValue);
    match.classList.toggle("hidden", !hasMatch);
    if (hasMatch) match.querySelector("strong").textContent = Math.round(matchValue * 100) + "%";

    const top3El = document.getElementById("expTop3");
    top3El.textContent = "";
    ((c.ai_result && c.ai_result.top3) || []).forEach((t) => {
      const chip = document.createElement("span");
      chip.className = "match-candidate";
      const name = document.createElement("span"); name.textContent = PD.displayLabel(t.label); chip.appendChild(name);
      if (typeof t.confidence === "number" && Number.isFinite(t.confidence)) { const score = document.createElement("span"); score.className = "match-candidate-score"; score.textContent = PD.state.strings.match + ": " + Math.round(t.confidence * 100) + "%"; chip.appendChild(score); }
      top3El.appendChild(chip);
    });

    document.getElementById("claimBtn").classList.toggle("hidden", c.status !== "open");
    document.getElementById("openVerdictModalBtn").classList.toggle("hidden", c.status === "closed");
    if (pred && PD.state.labelMap[pred]) document.getElementById("verdictSelect").value = pred;

    await pollMessages(true);
    if (pollTimer) clearInterval(pollTimer);
    pollTimer = setInterval(() => pollMessages(false), 5000);
  }

  async function loadQueue() {
    const resp = await fetch("/api/consults");
    if (resp.ok) {
      queue = (await resp.json()).consultations || [];
      renderQueue();
    }
  }

  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon(() => {
      fillVerdictOptions();
      renderQueue();
      loadStats();
      if (activeId) selectCase(activeId);
    });

    const u = PD.state.user;
    if (!u || u.role !== "engineer" || u.engineer_status !== "approved") {
      document.getElementById("expertDenied").classList.remove("hidden");
      if (u && u.role === "engineer") {
        document.getElementById("expertDeniedMsg").textContent = u.engineer_status === "pending"
          ? PD.state.strings.engineer_pending_msg
          : (PD.state.strings.engineer_rejected_msg + ": " + (u.rejection_reason || "-"));
      }
      return;
    }

    document.getElementById("expertContent").classList.remove("hidden");
    fillVerdictOptions();
    await Promise.all([loadStats(), loadQueue()]);
    if (queue.length) selectCase(queue[0].id);

    document.getElementById("claimBtn").addEventListener("click", async () => {
      if (!activeId) return;
      const resp = await PD.postJson("/api/consults/" + activeId + "/claim", {});
      if (resp.ok) { await loadQueue(); await selectCase(activeId); }
    });

    document.getElementById("openVerdictModalBtn").addEventListener("click", () => {
      document.getElementById("verdictModal").classList.remove("hidden");
    });
    document.getElementById("closeVerdictBtn").addEventListener("click", () => {
      document.getElementById("verdictModal").classList.add("hidden");
    });

    document.getElementById("expCloseViewerBtn").addEventListener("click", () => {
      document.getElementById("expViewerModal").classList.add("hidden");
    });
    document.getElementById("expSendBtn").addEventListener("click", async () => {
      if (!activeId) return;
      const inp = document.getElementById("expChatInput");
      const fInp = document.getElementById("expChatFiles");
      const err = document.getElementById("expChatErr");
      const files = Array.from(fInp.files || []);
      if (!inp.value.trim() && !files.length) return;
      if (files.length > 3) {
        PDFilePicker.showError(fInp, "err_too_many_images");
        return;
      }
      PDFilePicker.clearError(fInp);
      err.classList.add("hidden");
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
    });

    document.getElementById("submitVerdictBtn").addEventListener("click", async () => {
      if (!activeId) return;
      const resp = await PD.postJson("/api/consults/" + activeId + "/verdict", {
        verdict_label: document.getElementById("verdictSelect").value,
        verdict_note: document.getElementById("verdictNoteInput").value,
      });
      if (resp.ok) {
        document.getElementById("verdictNoteInput").value = "";
        document.getElementById("verdictModal").classList.add("hidden");
        await Promise.all([loadStats(), loadQueue()]);
        await selectCase(activeId);
      }
    });
  });
})();
