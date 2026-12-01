/* What it does: Engineer dashboard stats, case claiming, 5s polling chat, and verdict submission. */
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

    const tbody = document.getElementById("perDiseaseBody");
    tbody.textContent = "";
    (s.per_disease || []).forEach((row) => {
      const tr = document.createElement("tr");
      const td1 = document.createElement("td");
      td1.textContent = PD.displayLabel(row.label);
      const td2 = document.createElement("td");
      td2.textContent = row.cases + " | Top-1: " + Math.round(row.top1_rate * 100) + "%";
      tr.appendChild(td1);
      tr.appendChild(td2);
      tbody.appendChild(tr);
    });
  }

  function renderQueue() {
    const qEl = document.getElementById("expertQueue");
    qEl.textContent = "";
    queue.forEach((c) => {
      const item = document.createElement("div");
      item.className = "case-item" + (c.id === activeId ? " selected" : "");
      const title = document.createElement("strong");
      const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
      title.textContent = "#" + c.id + " (" + c.farmer_username + ") — " + PD.displayLabel(pred);
      const meta = document.createElement("div");
      meta.className = "muted";
      const stText = PD.state.strings["case_status_" + c.status] || c.status;
      meta.textContent = stText + " | " + c.created_at;
      item.appendChild(title);
      item.appendChild(meta);
      item.addEventListener("click", () => selectCase(c.id));
      qEl.appendChild(item);
    });
  }

  async function pollMessages(reset) {
    if (!activeId) return;
    const chatBox = document.getElementById("expChatBox");
    if (reset) {
      lastMsgId = 0;
      chatBox.textContent = "";
    }
    const resp = await fetch("/api/consults/" + activeId + "/messages?after=" + lastMsgId);
    if (!resp.ok) return;
    const data = await resp.json();
    (data.messages || []).forEach((m) => {
      lastMsgId = Math.max(lastMsgId, m.id);
      const row = document.createElement("div");
      row.className = "msg-row " + m.sender_role;
      const head = document.createElement("strong");
      head.textContent = m.sender_username + ": ";
      const body = document.createElement("span");
      body.textContent = m.text;
      row.appendChild(head);
      row.appendChild(body);
      chatBox.appendChild(row);
    });
  }

  async function selectCase(cid) {
    activeId = cid;
    renderQueue();
    const resp = await fetch("/api/consults/" + cid);
    if (!resp.ok) return;
    const c = (await resp.json()).consultation;
    document.getElementById("expertDetailCard").classList.remove("hidden");
    const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
    document.getElementById("expCaseTitle").textContent = "#" + c.id + " — " + PD.displayLabel(pred);
    document.getElementById("expPhoto").src = "/api/consults/" + c.id + "/image";
    document.getElementById("expFarmerNote").textContent = c.farmer_note || "-";

    const top3El = document.getElementById("expTop3");
    top3El.textContent = "";
    ((c.ai_result && c.ai_result.top3) || []).forEach((t) => {
      const chip = document.createElement("span");
      chip.className = "chip";
      chip.textContent = PD.displayLabel(t.label) + " (" + Math.round(t.confidence * 100) + "%)";
      top3El.appendChild(chip);
    });

    const claimBtn = document.getElementById("claimBtn");
    const vForm = document.getElementById("verdictForm");
    claimBtn.classList.toggle("hidden", c.status !== "open");
    vForm.classList.toggle("hidden", c.status === "closed");
    if (pred && PD.state.labelMap[pred]) {
      document.getElementById("verdictSelect").value = pred;
    }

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
    });

    if (!PD.state.user || PD.state.user.role !== "engineer" || PD.state.user.engineer_status !== "approved") {
      const denied = document.getElementById("expertDenied");
      denied.classList.remove("hidden");
      if (PD.state.user && PD.state.user.role === "engineer") {
        const p = denied.querySelector("p");
        p.textContent = PD.state.user.engineer_status === "pending"
          ? PD.state.strings.engineer_pending_msg
          : (PD.state.strings.engineer_rejected_msg + ": " + (PD.state.user.rejection_reason || "-"));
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
      if (resp.ok) {
        await loadQueue();
        await selectCase(activeId);
      }
    });

    document.getElementById("expSendBtn").addEventListener("click", async () => {
      if (!activeId) return;
      const inp = document.getElementById("expChatInput");
      if (!inp.value.trim()) return;
      const resp = await PD.postJson("/api/consults/" + activeId + "/messages", { text: inp.value });
      if (resp.ok) {
        inp.value = "";
        await pollMessages(false);
      }
    });

    document.getElementById("submitVerdictBtn").addEventListener("click", async () => {
      if (!activeId) return;
      const resp = await PD.postJson("/api/consults/" + activeId + "/verdict", {
        verdict_label: document.getElementById("verdictSelect").value,
        verdict_note: document.getElementById("verdictNoteInput").value,
      });
      if (resp.ok) {
        document.getElementById("verdictNoteInput").value = "";
        await Promise.all([loadStats(), loadQueue()]);
        await selectCase(activeId);
      }
    });
  });
})();
