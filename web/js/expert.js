/* What it does: Engineer dashboard stats bars, case queue cards, 5s polling chat, and verdict dialog. */
(function () {
  let queue = [];
  let activeId = null;
  let filterStatus = "all";
  let lastMsgId = 0;
  let pollTimer = null;
  let isPolling = false;
  const renderedMsgIds = new Set();

  function showChatEmpty(chatBox, show) {
    const existing = chatBox.querySelector(".chat-empty");
    if (show) {
      if (!existing) {
        const empty = document.createElement("p");
        empty.className = "chat-empty";
        empty.textContent = PD.state.strings.chat_empty || "No messages yet";
        chatBox.appendChild(empty);
      }
    } else if (existing) {
      existing.remove();
    }
  }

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
    const rb = document.getElementById("expertRatingBadge");
    if (rb && PD.state.user) {
      rb.classList.remove("hidden");
      rb.textContent = PD.state.user.rating_count
        ? (PD.state.strings.rating_summary_prefix + ": ★ " + PD.state.user.avg_rating + " (" + PD.state.user.rating_count + ")")
        : PD.state.strings.rating_none;
    }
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

  function updateFilterTabs() {
    const counts = {
      all: queue.length,
      open: queue.filter((c) => c.status === "open").length,
      claimed: queue.filter((c) => c.status === "claimed").length,
      closed: queue.filter((c) => c.status === "closed").length,
    };
    const labels = {
      all: PD.state.strings.filter_all || "All",
      open: PD.state.strings.expert_filter_open || "Open",
      claimed: PD.state.strings.expert_filter_claimed || "In Progress",
      closed: PD.state.strings.case_status_closed || "Closed",
    };
    document.querySelectorAll("#expertFilterBar .tab-btn").forEach((btn) => {
      const f = btn.getAttribute("data-filter");
      btn.textContent = labels[f] + " (" + counts[f] + ")";
      btn.classList.toggle("active", f === filterStatus);
    });
  }

  function renderQueue() {
    updateFilterTabs();
    const qEl = document.getElementById("expertQueue");
    const emptyEl = document.getElementById("expertQueueEmpty");
    const qText = String((document.getElementById("expertSearch") || {}).value || "").trim().toLowerCase();
    qEl.textContent = "";
    const filtered = queue
      .filter((c) => filterStatus === "all" || c.status === filterStatus)
      .filter((c) => {
        if (!qText) return true;
        const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
        return String(c.farmer_username || "").toLowerCase().includes(qText)
          || PD.displayLabel(pred).toLowerCase().includes(qText);
      });
    if (emptyEl) emptyEl.classList.toggle("hidden", filtered.length > 0);
    filtered.forEach((c) => {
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
    if (isPolling && !reset) return;
    const chatBox = document.getElementById("expChatBox");
    if (reset) { lastMsgId = 0; renderedMsgIds.clear(); chatBox.textContent = ""; }
    isPolling = true;
    try {
      const resp = await fetch("/api/consults/" + activeId + "/messages?after=" + lastMsgId);
      if (!resp.ok) return;
      const msgs = (await resp.json()).messages || [];
      let added = 0;
      msgs.forEach((m) => {
        if (renderedMsgIds.has(m.id)) return;
        renderedMsgIds.add(m.id);
        lastMsgId = Math.max(lastMsgId, m.id);
        added += 1;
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
      showChatEmpty(chatBox, renderedMsgIds.size === 0);
      if (added) chatBox.scrollTop = chatBox.scrollHeight;
    } finally {
      isPolling = false;
    }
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
    const expPhotoEl = document.getElementById("expPhoto");
    expPhotoEl.src = "/api/consults/" + c.id + "/image";
    expPhotoEl.onclick = () => PD.openLightbox(expPhotoEl.src, PD.displayLabel(pred));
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

    const isMine = PD.state.user && c.engineer_id === PD.state.user.id;
    document.getElementById("claimBtn").classList.add("hidden");
    document.getElementById("unclaimBtn").classList.toggle("hidden", !(c.status === "claimed" && isMine));
    document.getElementById("openVerdictModalBtn").classList.toggle("hidden", !(c.status === "claimed" && isMine));
    const reqBox = document.getElementById("requestClaimBox");
    if (reqBox) reqBox.classList.toggle("hidden", c.status !== "open");
    if (c.status === "open") {
      await loadMyRequestStatus(c.id);
    }
    const canChat = Boolean(isMine && c.status !== "open");
    document.getElementById("expChatFormRow").classList.toggle("hidden", !canChat);
    document.getElementById("expChatBox").classList.toggle("hidden", !canChat);
    document.getElementById("expChatClaimNotice").classList.toggle("hidden", canChat);
    if (pred && PD.state.labelMap[pred]) document.getElementById("verdictSelect").value = pred;

    if (pollTimer) { clearInterval(pollTimer); pollTimer = null; }
    if (canChat) {
      await pollMessages(true);
      pollTimer = setInterval(() => pollMessages(false), 5000);
    } else {
      lastMsgId = 0;
      renderedMsgIds.clear();
      document.getElementById("expChatBox").textContent = "";
    }
  }

  async function loadMyRequestStatus(cid) {
    const badge = document.getElementById("requestStatusBadge");
    const msgInp = document.getElementById("requestMsgInput");
    const btn = document.getElementById("requestClaimBtn");
    if (!badge || !msgInp || !btn) return;
    badge.classList.add("hidden");
    msgInp.classList.remove("hidden");
    btn.classList.remove("hidden");
    btn.disabled = false;
    const resp = await fetch("/api/consults/" + cid + "/requests");
    if (!resp.ok) return;
    const list = (await resp.json()).requests || [];
    const mine = list[0];
    if (!mine) return;
    if (mine.status === "pending") {
      badge.className = "badge badge-accent";
      badge.textContent = PD.state.strings.request_sent_badge || "Request sent";
      badge.classList.remove("hidden");
      msgInp.classList.add("hidden");
      btn.classList.add("hidden");
    } else if (mine.status === "rejected") {
      badge.className = "badge";
      badge.textContent = PD.state.strings.request_rejected_badge || "Not selected";
      badge.classList.remove("hidden");
    }
  }

  async function loadQueue() {
    const resp = await fetch("/api/consults");
    if (resp.ok) {
      queue = (await resp.json()).consultations || [];
      renderQueue();
    }
  }

  PD.onReady(async () => {
    window.addEventListener("pd:leave", () => { if (pollTimer) { clearInterval(pollTimer); pollTimer = null; } }, { once: true });
    await PD.initCommon(() => {
      fillVerdictOptions();
      renderQueue();
      loadStats();
      if (activeId) selectCase(activeId);
    });

    const u = PD.state.user;
    if (!u || u.role !== "engineer" || u.engineer_status !== "approved") {
      document.getElementById("expertDenied").classList.remove("hidden");
      const iconWrap = document.getElementById("expertStatusIcon");
      const titleEl = document.getElementById("expertDeniedTitle");
      const msgEl = document.getElementById("expertDeniedMsg");
      const reasonEl = document.getElementById("expertReasonBox");
      const loginBtn = document.getElementById("expertLoginBtn");
      const profileBtn = document.getElementById("expertProfileBtn");
      const logoutBtn = document.getElementById("expertLogoutBtn");

      const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
      svg.setAttribute("viewBox", "0 0 24 24");
      svg.setAttribute("fill", "none");
      svg.setAttribute("stroke", "currentColor");
      svg.setAttribute("stroke-width", "2");
      svg.setAttribute("stroke-linecap", "round");
      svg.setAttribute("stroke-linejoin", "round");
      const path = document.createElementNS("http://www.w3.org/2000/svg", "path");

      if (u && u.role === "engineer") {
        // Logged-in engineer awaiting or rejected: hide Login button.
        loginBtn.classList.add("hidden");
        profileBtn.classList.remove("hidden");
        logoutBtn.classList.remove("hidden");
        logoutBtn.addEventListener("click", async () => {
          try { sessionStorage.removeItem("pd_user_cache"); } catch (e) {}
          await PD.postJson("/api/auth/logout", {});
          window.location.href = "/login.html";
        });
        if (u.engineer_status === "pending") {
          iconWrap.classList.remove("is-rejected");
          path.setAttribute("d", "M12 6v6l4 2M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z");
          titleEl.textContent = PD.state.strings.engineer_pending_title || "Pending admin approval";
          msgEl.textContent = PD.state.strings.engineer_pending_msg;
          reasonEl.classList.add("hidden");
        } else {
          iconWrap.classList.add("is-rejected");
          path.setAttribute("d", "M12 9v4m0 4h.01M10.3 3.86L1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z");
          titleEl.textContent = PD.state.strings.engineer_rejected_title || "Request not approved";
          msgEl.textContent = PD.state.strings.engineer_rejected_msg;
          if (u.rejection_reason) {
            reasonEl.textContent = u.rejection_reason;
            reasonEl.classList.remove("hidden");
          }
        }
      } else {
        iconWrap.classList.remove("is-rejected");
        path.setAttribute("d", "M12 11V7a4 4 0 0 0-8 0v4M5 11h14a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2z");
        titleEl.textContent = PD.state.strings.err_forbidden;
        msgEl.textContent = PD.state.strings.err_forbidden;
      }
      svg.appendChild(path);
      iconWrap.textContent = "";
      iconWrap.appendChild(svg);
      return;
    }

    document.getElementById("expertContent").classList.remove("hidden");
    fillVerdictOptions();
    document.querySelectorAll("#expertFilterBar .tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        filterStatus = btn.getAttribute("data-filter") || "all";
        renderQueue();
      });
    });
    const expSearch = document.getElementById("expertSearch");
    if (expSearch) expSearch.addEventListener("input", renderQueue);

    await Promise.all([loadStats(), loadQueue()]);
    const qId = parseInt(new URLSearchParams(window.location.search).get("id"), 10);
    if (qId && queue.some((c) => c.id === qId)) selectCase(qId);
    else if (queue.length) selectCase(queue[0].id);

    const reqBtn = document.getElementById("requestClaimBtn");
    if (reqBtn) {
      reqBtn.addEventListener("click", async () => {
        if (!activeId) return;
        const msgInp = document.getElementById("requestMsgInput");
        reqBtn.disabled = true;
        const resp = await PD.postJson("/api/consults/" + activeId + "/request-claim", { message: msgInp ? msgInp.value : "" });
        if (resp.ok) {
          if (msgInp) msgInp.value = "";
          PD.showToast(PD.state.strings.request_sent_badge || "Request sent");
          await loadMyRequestStatus(activeId);
        } else {
          const err = await resp.json().catch(() => ({}));
          PD.showToast(PD.translateError(err.error_code), "warn");
          reqBtn.disabled = false;
        }
      });
    }

    document.getElementById("claimBtn").addEventListener("click", async () => {
      if (!activeId) return;
      const resp = await PD.postJson("/api/consults/" + activeId + "/claim", {});
      if (resp.ok) {
        await loadQueue();
        await selectCase(activeId);
      } else {
        const err = await resp.json().catch(() => ({}));
        PD.showToast(PD.translateError(err.error_code));
        await loadQueue();
      }
    });

    document.getElementById("unclaimBtn").addEventListener("click", async () => {
      if (!activeId) return;
      const resp = await PD.postJson("/api/consults/" + activeId + "/unclaim", {});
      if (resp.ok) {
        await loadQueue();
        await selectCase(activeId);
      }
    });

    document.getElementById("openVerdictModalBtn").addEventListener("click", () => {
      document.getElementById("verdictModal").classList.remove("hidden");
    });
    document.getElementById("closeVerdictBtn").addEventListener("click", () => {
      document.getElementById("verdictModal").classList.add("hidden");
    });
    const expPrintBtn = document.getElementById("expPrintBtn");
    if (expPrintBtn) expPrintBtn.addEventListener("click", () => window.print());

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
      const sendBtn = document.getElementById("expSendBtn");
      if (sendBtn) sendBtn.disabled = true;
      let resp;
      try {
        if (files.length) {
          const form = new FormData();
          form.append("text", inp.value);
          files.forEach((f) => form.append("files", f));
          resp = await fetch("/api/consults/" + activeId + "/messages", { method: "POST", headers: { "X-Requested-With": "fetch" }, body: form });
        } else {
          resp = await PD.postJson("/api/consults/" + activeId + "/messages", { text: inp.value });
        }
        if (resp.ok) { inp.value = ""; fInp.value = ""; PDFilePicker.sync(fInp); await pollMessages(false); }
      } finally {
        if (sendBtn) sendBtn.disabled = false;
      }
    });

    document.getElementById("expChatInput").addEventListener("keydown", (e) => {
      if (e.key === "Enter") document.getElementById("expSendBtn").click();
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
