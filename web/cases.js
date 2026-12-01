/* What it does: Farmer consultation list, detail view, and 5s polling chat. */
(function () {
  let cases = [];
  let activeId = null;
  let lastMsgId = 0;
  let pollTimer = null;

  function renderCasesList() {
    const listEl = document.getElementById("casesList");
    const emptyEl = document.getElementById("casesEmpty");
    listEl.textContent = "";
    if (!cases.length) {
      emptyEl.classList.remove("hidden");
      return;
    }
    emptyEl.classList.add("hidden");
    cases.forEach((c) => {
      const item = document.createElement("div");
      item.className = "case-item" + (c.id === activeId ? " selected" : "");
      const title = document.createElement("strong");
      const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
      title.textContent = "#" + c.id + " — " + PD.displayLabel(pred);
      const meta = document.createElement("div");
      meta.className = "muted";
      const stText = PD.state.strings["case_status_" + c.status] || c.status;
      meta.textContent = stText + " | " + c.created_at;
      item.appendChild(title);
      item.appendChild(meta);
      item.addEventListener("click", () => selectCase(c.id));
      listEl.appendChild(item);
    });
  }

  function renderCaseDetail(c) {
    const detail = document.getElementById("caseDetailCard");
    detail.classList.remove("hidden");
    const pred = (c.ai_result && c.ai_result.predicted_label) || "unknown";
    document.getElementById("caseTitle").textContent = "#" + c.id + " — " + PD.displayLabel(pred);
    const badge = document.getElementById("caseStatusBadge");
    badge.className = "alert " + (c.status === "closed" ? "alert-ok" : "alert-warn");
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
    renderCasesList();
    const resp = await fetch("/api/consults/" + cid);
    if (!resp.ok) return;
    const data = await resp.json();
    renderCaseDetail(data.consultation);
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

    if (!PD.state.user) {
      document.getElementById("needLoginBox").classList.remove("hidden");
      return;
    }
    document.getElementById("casesContent").classList.remove("hidden");
    const res = await fetch("/api/consults");
    if (res.ok) {
      cases = (await res.json()).consultations || [];
      renderCasesList();
      const params = new URLSearchParams(window.location.search);
      const qId = parseInt(params.get("id"), 10);
      if (qId && cases.some((c) => c.id === qId)) {
        selectCase(qId);
      } else if (cases.length) {
        selectCase(cases[0].id);
      }
    }

    document.getElementById("sendMsgBtn").addEventListener("click", async () => {
      if (!activeId) return;
      const inp = document.getElementById("chatInput");
      if (!inp.value.trim()) return;
      const resp = await PD.postJson("/api/consults/" + activeId + "/messages", { text: inp.value });
      if (resp.ok) {
        inp.value = "";
        await pollMessages(false);
      }
    });
  });
})();
