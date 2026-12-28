/* What it does: Farmer messenger view, status filters, 5s polling chat with sound cue, and scan timeline. */
(function () {
  let cases = [];
  let activeId = null;
  let filterStatus = "all";
  let lastMsgId = 0;
  let pollTimer = null;
  let isPolling = false;
  const renderedMsgIds = new Set();
  let selectedStars = 5;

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

  function updateCaseFilterCounts() {
    const counts = {
      all: cases.length,
      open: cases.filter((c) => c.status === "open").length,
      claimed: cases.filter((c) => c.status === "claimed").length,
      closed: cases.filter((c) => c.status === "closed").length,
    };
    const labels = {
      all: PD.state.strings.filter_all || "All",
      open: PD.state.strings.case_status_open || "Open",
      claimed: PD.state.strings.case_status_claimed || "Claimed",
      closed: PD.state.strings.case_status_closed || "Closed",
    };
    document.querySelectorAll("#statusFilterBar .tab-btn").forEach((btn) => {
      const s = btn.getAttribute("data-status");
      btn.textContent = (labels[s] || s) + " (" + (counts[s] || 0) + ")";
      btn.classList.toggle("active", s === filterStatus);
    });
  }

  function renderCasesList() {
    updateCaseFilterCounts();
    const listEl = document.getElementById("casesList");
    const emptyEl = document.getElementById("casesEmpty");
    const qText = String((document.getElementById("casesSearch") || {}).value || "").trim().toLowerCase();
    listEl.textContent = "";
    const filtered = cases
      .filter((c) => filterStatus === "all" || c.status === filterStatus)
      .filter((c) => {
        if (!qText) return true;
        const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
        const eng = String(c.engineer_full_name || c.engineer_username || "").toLowerCase();
        return PD.displayLabel(pred).toLowerCase().includes(qText) || eng.includes(qText);
      });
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

    const delBtn = document.getElementById("deleteCaseBtn");
    if (delBtn) {
      delBtn.classList.toggle("hidden", !(c.status === "open" && !c.engineer_id));
    }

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
      const metaEl = document.getElementById("caseEngMeta");
      if (metaEl) {
        metaEl.textContent = "";
        if (c.engineer_specialty) {
          const sb = document.createElement("span");
          sb.className = "badge badge-accent";
          sb.textContent = PD.state.strings["spec_" + c.engineer_specialty] || c.engineer_specialty;
          metaEl.appendChild(sb);
        }
        if (c.engineer_governorate) {
          const gb = document.createElement("span");
          gb.className = "badge";
          gb.textContent = PD.state.strings["gov_" + c.engineer_governorate] || c.engineer_governorate;
          metaEl.appendChild(gb);
        }
        metaEl.classList.toggle("hidden", metaEl.children.length === 0);
      }
      document.getElementById("caseEngRating").textContent = c.engineer_rating_count
        ? ("★ " + c.engineer_avg_rating + " (" + c.engineer_rating_count + ")")
        : PD.state.strings.rating_none;
      const bioEl = document.getElementById("caseEngBio");
      bioEl.textContent = c.engineer_bio || "";
      bioEl.classList.toggle("hidden", !c.engineer_bio);
      const uWrap = document.getElementById("unassignWrap");
      const uBtn = document.getElementById("unassignEngBtn");
      const uNote = document.getElementById("unassignLimitNote");
      if (uWrap && uBtn && uNote) {
        const isClaimed = c.status === "claimed";
        uWrap.classList.toggle("hidden", !isClaimed);
        if (isClaimed) {
          const used = Number(c.engineer_switches || 0);
          const left = Math.max(0, 2 - used);
          uBtn.disabled = left <= 0;
          uNote.textContent = left > 0
            ? (PD.state.strings.switch_left_prefix || "Changes left") + ": " + left + "/2"
            : (PD.state.strings.err_switch_limit_reached || "Change limit reached");
        }
      }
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
    if (isPolling && !reset) return;
    const chatBox = document.getElementById("chatBox");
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
      if (!reset && added) playNotifyTone();
      showChatEmpty(chatBox, renderedMsgIds.size === 0);
      if (added) chatBox.scrollTop = chatBox.scrollHeight;
    } finally {
      isPolling = false;
    }
  }

  async function loadClaimRequests(cid) {
    const box = document.getElementById("claimRequestsBox");
    const emptyEl = document.getElementById("claimRequestsEmpty");
    const listEl = document.getElementById("claimRequestsList");
    if (!box || !emptyEl || !listEl) return;
    box.classList.remove("hidden");
    listEl.textContent = "";
    const resp = await fetch("/api/consults/" + cid + "/requests");
    if (!resp.ok) {
      emptyEl.classList.remove("hidden");
      return;
    }
    const reqs = ((await resp.json()).requests || []).filter((r) => r.status === "pending");
    emptyEl.classList.toggle("hidden", reqs.length > 0);
    reqs.forEach((r) => {
      const card = document.createElement("div");
      card.className = "request-card";
      const head = document.createElement("div");
      head.className = "request-card-head";

      const info = document.createElement("div");
      info.className = "request-eng-info";
      const engName = r.engineer_full_name || r.engineer_username || "-";
      if (r.engineer_avatar) {
        const av = document.createElement("img");
        av.src = "/api/auth/avatar/" + encodeURIComponent(r.engineer_avatar);
        av.alt = engName;
        av.className = "account-avatar";
        info.appendChild(av);
      } else {
        const ini = document.createElement("span");
        ini.className = "account-avatar account-initial";
        ini.textContent = engName.charAt(0).toUpperCase();
        info.appendChild(ini);
      }
      const textWrap = document.createElement("div");
      const nameEl = document.createElement("strong");
      nameEl.textContent = engName;
      const ratingEl = document.createElement("div");
      ratingEl.className = "muted";
      ratingEl.textContent = r.engineer_rating_count
        ? ("★ " + r.engineer_avg_rating + " (" + r.engineer_rating_count + ")")
        : (PD.state.strings.rating_none || "No ratings yet");
      textWrap.append(nameEl, ratingEl);
      info.appendChild(textWrap);

      const acceptBtn = document.createElement("button");
      acceptBtn.type = "button";
      acceptBtn.className = "btn btn-primary";
      acceptBtn.textContent = PD.state.strings.btn_accept_engineer || "Accept engineer";
      acceptBtn.addEventListener("click", async () => {
        acceptBtn.disabled = true;
        const acc = await PD.postJson("/api/consults/" + cid + "/accept-request/" + r.id, {});
        if (acc.ok) {
          const data = await acc.json();
          if (data.consultation) {
            const idx = cases.findIndex((x) => x.id === data.consultation.id);
            if (idx >= 0) cases[idx] = data.consultation;
            renderCasesList();
            renderCaseDetail(data.consultation);
          }
          await pollMessages(true);
        } else {
          const err = await acc.json().catch(() => ({}));
          PD.showToast(PD.translateError(err.error_code), "warn");
          acceptBtn.disabled = false;
        }
      });

      head.append(info, acceptBtn);
      card.appendChild(head);
      if (r.engineer_specialty || r.engineer_governorate) {
        const metaRow = document.createElement("div");
        metaRow.className = "badge-list";
        if (r.engineer_specialty) {
          const sb = document.createElement("span");
          sb.className = "badge badge-accent";
          sb.textContent = PD.state.strings["spec_" + r.engineer_specialty] || r.engineer_specialty;
          metaRow.appendChild(sb);
        }
        if (r.engineer_governorate) {
          const gb = document.createElement("span");
          gb.className = "badge";
          gb.textContent = PD.state.strings["gov_" + r.engineer_governorate] || r.engineer_governorate;
          metaRow.appendChild(gb);
        }
        card.appendChild(metaRow);
      }
      if (r.engineer_bio) {
        const bio = document.createElement("div");
        bio.className = "muted";
        bio.textContent = r.engineer_bio;
        card.appendChild(bio);
      }
      if (r.message) {
        const msg = document.createElement("div");
        msg.textContent = r.message;
        card.appendChild(msg);
      }
      listEl.appendChild(card);
    });
  }

  async function selectCase(cid) {
    activeId = cid;
    renderCasesList();
    const resp = await fetch("/api/consults/" + cid);
    if (!resp.ok) return;
    const c = (await resp.json()).consultation;
    renderCaseDetail(c);
    const reqBox = document.getElementById("claimRequestsBox");
    if (c.status === "open") {
      await loadClaimRequests(c.id);
    } else if (reqBox) {
      reqBox.classList.add("hidden");
    }
    await pollMessages(true);
    if (pollTimer) clearInterval(pollTimer);
    pollTimer = setInterval(() => pollMessages(false), 5000);
  }

  PD.onReady(async () => {
    window.addEventListener("pd:leave", () => { if (pollTimer) { clearInterval(pollTimer); pollTimer = null; } }, { once: true });
    await PD.initCommon(() => {
      renderCasesList();
      if (activeId) {
        const found = cases.find((x) => x.id === activeId);
        if (found) renderCaseDetail(found);
      }
    });
    if (!PD.state.user) {
      const g = document.getElementById("casesGuestCard");
      const a = document.getElementById("casesAuthedWrap");
      if (g) g.classList.remove("hidden");
      if (a) a.classList.add("hidden");
      return;
    }
    const gOk = document.getElementById("casesGuestCard");
    const aOk = document.getElementById("casesAuthedWrap");
    if (gOk) gOk.classList.add("hidden");
    if (aOk) aOk.classList.remove("hidden");

    document.querySelectorAll("#statusFilterBar .tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        filterStatus = btn.getAttribute("data-status");
        document.querySelectorAll("#statusFilterBar .tab-btn").forEach((x) => x.classList.toggle("active", x === btn));
        renderCasesList();
      });
    });
    const casesSearch = document.getElementById("casesSearch");
    if (casesSearch) casesSearch.addEventListener("input", renderCasesList);
    const printCaseBtn = document.getElementById("printCaseBtn");
    if (printCaseBtn) printCaseBtn.addEventListener("click", () => window.print());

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
    const deleteCaseBtn = document.getElementById("deleteCaseBtn");
    if (deleteCaseBtn) {
      deleteCaseBtn.addEventListener("click", async () => {
        if (!activeId) return;
        const ok = window.confirm(PD.state.strings.confirm_delete_case || "Delete this consultation and its photos?");
        if (!ok) return;
        deleteCaseBtn.disabled = true;
        try {
          const resp = await PD.postJson("/api/consults/" + activeId, null, "DELETE");
          if (resp.ok) {
            cases = cases.filter((x) => x.id !== activeId);
            activeId = null;
            if (pollTimer) { clearInterval(pollTimer); pollTimer = null; }
            document.getElementById("caseDetailCard").classList.add("hidden");
            renderCasesList();
            PD.showToast(PD.state.strings.toast_case_deleted || "Consultation deleted");
          } else {
            const err = await resp.json().catch(() => ({}));
            PD.showToast(PD.translateError(err.error_code), "warn");
          }
        } finally {
          deleteCaseBtn.disabled = false;
        }
      });
    }
    const unassignBtn = document.getElementById("unassignEngBtn");
    if (unassignBtn) {
      unassignBtn.addEventListener("click", async () => {
        if (!activeId) return;
        const ok = window.confirm(PD.state.strings.confirm_change_engineer || "Change the assigned engineer?");
        if (!ok) return;
        unassignBtn.disabled = true;
        const resp = await PD.postJson("/api/consults/" + activeId + "/unassign", {});
        if (resp.ok) {
          const data = await resp.json();
          PD.showToast(PD.state.strings.notif_unassigned_farmer || "Engineer removed");
          if (data.consultation) {
            const idx = cases.findIndex((x) => x.id === data.consultation.id);
            if (idx >= 0) cases[idx] = data.consultation;
            renderCasesList();
            renderCaseDetail(data.consultation);
            await loadClaimRequests(data.consultation.id);
          }
        } else {
          const err = await resp.json().catch(() => ({}));
          PD.showToast(PD.translateError(err.error_code), "warn");
          unassignBtn.disabled = false;
        }
      });
    }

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
      try {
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
      } finally {
        sendBtn.disabled = false;
      }
    };
    sendBtn.addEventListener("click", sendFn);
    inp.addEventListener("keydown", (e) => { if (e.key === "Enter") sendFn(); });
  });
})();
