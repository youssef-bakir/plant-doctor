/* What it does: Farmer/engineer complaints & support tickets page with live status tracking. */
(function () {
  let tickets = [];

  function renderTickets() {
    const tr = PD.state.strings;
    const host = document.getElementById("tkList");
    const empty = document.getElementById("tkEmpty");
    host.textContent = "";
    empty.classList.toggle("hidden", tickets.length > 0);
    tickets.forEach((t) => {
      const card = document.createElement("div");
      card.className = "request-card";
      const head = document.createElement("div");
      head.className = "request-card-head";
      const subj = document.createElement("strong");
      subj.textContent = t.subject;
      const badge = document.createElement("span");
      badge.className = "badge " + (t.status === "resolved" ? "" : "badge-accent");
      badge.textContent = tr["tk_status_" + t.status] || t.status;
      head.append(subj, badge);
      const meta = document.createElement("div");
      meta.className = "muted";
      meta.style.fontSize = "0.84rem";
      const cat = tr["tk_cat_" + t.category] || t.category;
      const gov = t.governorate ? (" · " + (tr["gov_" + t.governorate] || t.governorate)) : "";
      meta.textContent = cat + gov + " · " + String(t.created_at || "").slice(0, 10);
      const desc = document.createElement("div");
      desc.textContent = t.description;
      card.append(head, meta, desc);
      if (t.admin_reply) {
        const rep = document.createElement("div");
        rep.className = "alert alert-ok";
        rep.style.margin = "0.35rem 0 0";
        rep.textContent = (tr.support_admin_reply || "Admin reply") + ": " + t.admin_reply;
        card.appendChild(rep);
      }
      host.appendChild(card);
    });
  }

  async function loadTickets() {
    const resp = await fetch("/api/tickets");
    if (resp.ok) {
      tickets = (await resp.json()).tickets || [];
      renderTickets();
    }
  }

  PD.onReady(async () => {
    await PD.initCommon(() => {
      const g = document.getElementById("tkGov");
      if (g && window.PDWeather) PDWeather.fillGovSelect(g, g.value || "cairo");
      renderTickets();
    });
    if (!PD.state.user) {
      document.getElementById("supportNeedLogin").classList.remove("hidden");
      return;
    }
    document.getElementById("supportContent").classList.remove("hidden");
    const govSel = document.getElementById("tkGov");
    if (window.PDWeather) PDWeather.fillGovSelect(govSel, PD.state.user.governorate || "cairo");
    await loadTickets();

    document.getElementById("tkSubmitBtn").addEventListener("click", async () => {
      const tr = PD.state.strings;
      const err = document.getElementById("tkErr");
      const ok = PD.validateFields([
        { id: "tkSubject", label: tr.support_subject || "Subject" },
        { id: "tkDesc", label: tr.support_desc || "Details" },
      ], err);
      if (!ok) return;
      const btn = document.getElementById("tkSubmitBtn");
      btn.disabled = true;
      const resp = await PD.postJson("/api/tickets", {
        category: document.getElementById("tkCat").value,
        governorate: govSel.value,
        subject: document.getElementById("tkSubject").value,
        description: document.getElementById("tkDesc").value,
      });
      btn.disabled = false;
      if (!resp.ok) {
        err.textContent = PD.translateError((await resp.json().catch(() => ({}))).error_code);
        err.classList.remove("hidden");
        return;
      }
      document.getElementById("tkSubject").value = "";
      document.getElementById("tkDesc").value = "";
      PD.showToast(PD.state.strings.support_sent || "Submitted");
      await loadTickets();
    });
  });
})();
