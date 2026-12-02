/* What it does: Farmer messenger view, status filters, 5s polling chat with sound cue, and scan timeline. */
(function () {
  let cases = [];
  let activeId = null;
  let filterStatus = "all";
  let lastMsgId = 0;
  let pollTimer = null;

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

  function renderTimeline() {
    const wrap = document.getElementById("historyTimeline");
    const empty = document.getElementById("historyEmpty");
    wrap.textContent = "";
    let list = [];
    try { list = JSON.parse(localStorage.getItem("pd_history") || "[]"); } catch (e) {}
    if (!list.length) { empty.classList.remove("hidden"); return; }
    empty.classList.add("hidden");
    list.forEach((h) => {
      const sp = document.createElement("span");
      sp.className = "chip";
      sp.textContent = PD.displayLabel(h.label) + " (" + Math.round((h.confidence || 0) * 100) + "%) — " + String(h.at).slice(0, 16).replace("T", " ");
      wrap.appendChild(sp);
    });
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
      title.textContent = "#" + c.id + " — " + PD.displayLabel(pred);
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
    document.getElementById("caseTitle").textContent = "#" + c.id + " — " + PD.displayLabel(pred);
    const badge = document.getElementById("caseStatusBadge");
    badge.className = "badge " + (c.status === "closed" ? "" : "badge-accent");
    badge.textContent = PD.state.strings["case_status_" + c.status] || c.status;

    document.getElementById("casePhoto").src = "/api/consults/" + c.id + "/image";
    document.getElementById("caseFarmerNote").textContent = c.farmer_note || "-";

    const top3El = document.getElementById("caseTop3");
    top3El.textContent = "";
    ((c.ai_result && c.ai_result.top3) || []).forEach((t) => {
      const chip = document.createElement("span");
      chip.className = "chip";
      chip.textContent = PD.displayLabel(t.label) + " (" + Math.round(t.confidence * 100) + "%)";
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
      meta.textContent = m.sender_username + " · " + String(m.created_at).slice(11, 16);
      const body = document.createElement("div");
      body.textContent = m.text;
      b.appendChild(meta);
      b.appendChild(body);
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
      renderTimeline();
      if (activeId) {
        const found = cases.find((x) => x.id === activeId);
        if (found) renderCaseDetail(found);
      }
    });
    if (!PD.state.user) return;
    renderTimeline();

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
    const sendFn = async () => {
      if (!activeId || !inp.value.trim()) return;
      sendBtn.disabled = true;
      sendBtn.textContent = PD.state.strings.msg_sending;
      const resp = await PD.postJson("/api/consults/" + activeId + "/messages", { text: inp.value });
      if (resp.ok) { inp.value = ""; await pollMessages(false); }
      sendBtn.disabled = false;
      sendBtn.textContent = PD.state.strings.btn_send_msg;
    };
    sendBtn.addEventListener("click", sendFn);
    inp.addEventListener("keydown", (e) => { if (e.key === "Enter") sendFn(); });
  });
})();
