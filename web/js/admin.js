/* What it does: Admin engineer approvals via dialog, searchable user table, counts, and audit log. */
(function () {
  let dashboardData = null;
  let pendingAction = null;
  let roleFilter = "all";

  function openDecisionModal(titleText, confirmText, isWarn, onConfirm) {
    document.getElementById("adminModalTitle").textContent = titleText;
    const cBtn = document.getElementById("adminModalConfirm");
    cBtn.textContent = confirmText;
    cBtn.className = isWarn ? "btn btn-warn" : "btn btn-primary";
    document.getElementById("adminReasonInput").value = "";
    pendingAction = onConfirm;
    document.getElementById("adminModal").classList.remove("hidden");
  }

  function renderUsersTable() {
    if (!dashboardData) return;
    const q = (document.getElementById("userSearch").value || "").trim().toLowerCase();
    const uBody = document.getElementById("usersBody");
    uBody.textContent = "";
    (dashboardData.users || [])
      .filter((u) => roleFilter === "all" || u.role === roleFilter)
      .filter((u) => !q || u.username.toLowerCase().includes(q) || u.role.toLowerCase().includes(q) || (u.full_name || "").toLowerCase().includes(q))
      .forEach((u) => {
        const tr = document.createElement("tr");
        const td1 = document.createElement("td");
        const roleName = PD.state.strings["role_" + u.role] || u.role;
        const engineerState = u.engineer_status !== "none" ? ": " + (PD.state.strings["engineer_status_" + u.engineer_status] || u.engineer_status) : "";
        td1.textContent = u.username + " (" + roleName + engineerState + ")";
        const td2 = document.createElement("td");
        td2.textContent = PD.state.strings[u.is_active ? "account_status_active" : "account_status_disabled"];
        const td3 = document.createElement("td");
        if (u.id !== PD.state.user.id) {
          const b = document.createElement("button");
          b.className = "btn btn-secondary";
          b.textContent = u.is_active ? PD.state.strings.btn_deactivate : PD.state.strings.btn_reactivate;
          b.addEventListener("click", () => {
            const ep = u.is_active ? "deactivate" : "reactivate";
            openDecisionModal(b.textContent + ": " + u.username, b.textContent, Boolean(u.is_active), async (reason) => {
              await PD.postJson("/api/admin/users/" + u.id + "/" + ep, { reason: reason });
              loadDashboard();
            });
          });
          td3.appendChild(b);
        }
        tr.appendChild(td1);
        tr.appendChild(td2);
        tr.appendChild(td3);
        uBody.appendChild(tr);
      });
  }

  async function loadDashboard() {
    const resp = await fetch("/api/admin/dashboard");
    if (!resp.ok) return;
    dashboardData = await resp.json();

    const cGrid = document.getElementById("adminCounts");
    cGrid.textContent = "";
    Object.entries(dashboardData.counts || {}).forEach(([k, v]) => {
      const box = document.createElement("div");
      box.className = "stat-card";
      const val = document.createElement("strong");
      val.textContent = String(v);
      const lbl = document.createElement("span");
      lbl.textContent = PD.state.strings["cnt_" + k] || k.replace(/_/g, " ");
      box.appendChild(val);
      box.appendChild(lbl);
      cGrid.appendChild(box);
    });

    const pList = document.getElementById("pendingList");
    const pEmpty = document.getElementById("pendingEmpty");
    pList.textContent = "";
    const pendingArr = dashboardData.pending_engineers || [];
    if (pEmpty) pEmpty.classList.toggle("hidden", pendingArr.length > 0);
    pendingArr.forEach((u) => {
      const card = document.createElement("div");
      card.className = "case-item";
      const title = document.createElement("strong");
      title.textContent = u.username + " — " + (u.full_name || "");
      const info = document.createElement("div");
      info.className = "muted";
      info.textContent = (u.credential_note || "") + (u.phone ? " · " + u.phone : "");
      card.appendChild(title);
      card.appendChild(info);
      if (u.specialty || u.governorate) {
        const badges = document.createElement("div");
        badges.className = "badge-list";
        if (u.specialty) {
          const sb = document.createElement("span");
          sb.className = "badge badge-accent";
          sb.textContent = PD.state.strings["spec_" + u.specialty] || u.specialty;
          badges.appendChild(sb);
        }
        if (u.governorate) {
          const gb = document.createElement("span");
          gb.className = "badge";
          gb.textContent = PD.state.strings["gov_" + u.governorate] || u.governorate;
          badges.appendChild(gb);
        }
        card.appendChild(badges);
      }
      if (u.id_card_file) {
        const idImg = document.createElement("img");
        idImg.src = "/api/admin/engineers/" + u.id + "/id-card";
        idImg.alt = PD.state.strings.admin_id_card || "ID card";
        idImg.className = "zoomable-img";
        idImg.style.maxInlineSize = "220px";
        idImg.style.maxBlockSize = "140px";
        idImg.style.borderRadius = "8px";
        idImg.style.marginBlock = "0.5rem";
        idImg.style.display = "block";
        idImg.addEventListener("click", () => PD.openLightbox(idImg.src, u.username + " — " + idImg.alt));
        card.appendChild(idImg);
      }
      const btns = document.createElement("div");
      btns.className = "chips";
      const okBtn = document.createElement("button");
      okBtn.className = "btn btn-primary";
      okBtn.textContent = PD.state.strings.btn_approve;
      okBtn.addEventListener("click", () => {
        openDecisionModal(PD.state.strings.btn_approve + ": " + u.username, PD.state.strings.btn_approve, false, async (reason) => {
          await PD.postJson("/api/admin/engineers/" + u.id + "/approve", { reason: reason });
          loadDashboard();
        });
      });
      const noBtn = document.createElement("button");
      noBtn.className = "btn btn-warn";
      noBtn.textContent = PD.state.strings.btn_reject;
      noBtn.addEventListener("click", () => {
        openDecisionModal(PD.state.strings.btn_reject + ": " + u.username, PD.state.strings.btn_reject, true, async (reason) => {
          await PD.postJson("/api/admin/engineers/" + u.id + "/reject", { reason: reason });
          loadDashboard();
        });
      });
      btns.appendChild(okBtn);
      btns.appendChild(noBtn);
      card.appendChild(btns);
      pList.appendChild(card);
    });

    renderUsersTable();

    const aBody = document.getElementById("auditBody");
    aBody.textContent = "";
    (dashboardData.audit_logs || []).forEach((a) => {
      const tr = document.createElement("tr");
      const td1 = document.createElement("td");
      const action = PD.state.strings["admin_audit_" + a.action] || PD.state.strings.admin_audit_action;
      td1.textContent = String(a.created_at).slice(0, 16).replace("T", " ") + " | " + a.admin_username + " → " + action + " → " + a.target_username;
      const td2 = document.createElement("td");
      td2.textContent = a.reason || "-";
      tr.appendChild(td1);
      tr.appendChild(td2);
      aBody.appendChild(tr);
    });
  }

  async function loadAdminTickets() {
    const tr = PD.state.strings;
    const host = document.getElementById("adminTicketsList");
    const empty = document.getElementById("adminTicketsEmpty");
    if (!host) return;
    const resp = await fetch("/api/admin/tickets");
    if (!resp.ok) return;
    const list = (await resp.json()).tickets || [];
    host.textContent = "";
    if (empty) empty.classList.toggle("hidden", list.length > 0);
    list.forEach((t) => {
      const card = document.createElement("div");
      card.className = "request-card";
      const head = document.createElement("div");
      head.className = "request-card-head";
      const title = document.createElement("strong");
      title.textContent = t.subject + " — " + (t.username || "");
      const badge = document.createElement("span");
      badge.className = "badge " + (t.status === "resolved" ? "" : "badge-accent");
      badge.textContent = tr["tk_status_" + t.status] || t.status;
      head.append(title, badge);
      const desc = document.createElement("div");
      desc.className = "muted";
      desc.textContent = t.description;
      const btns = document.createElement("div");
      btns.className = "chips";
      ["in_review", "resolved", "rejected"].forEach((st) => {
        const b = document.createElement("button");
        b.type = "button";
        b.className = st === "rejected" ? "btn btn-warn" : "btn btn-secondary";
        b.textContent = tr["tk_status_" + st] || st;
        b.addEventListener("click", () => {
          openDecisionModal(b.textContent + ": " + t.subject, b.textContent, st === "rejected", async (reason) => {
            await PD.postJson("/api/admin/tickets/" + t.id, { status: st, admin_reply: reason });
            loadAdminTickets();
            loadDashboard();
          });
        });
        btns.appendChild(b);
      });
      card.append(head, desc, btns);
      host.appendChild(card);
    });
  }

  async function loadAdminSupplies() {
    const tr = PD.state.strings;
    const host = document.getElementById("adminSuppliesList");
    if (!host) return;
    const resp = await fetch("/api/supplies");
    if (!resp.ok) return;
    const list = (await resp.json()).items || [];
    host.textContent = "";
    list.forEach((it) => {
      const row = document.createElement("div");
      row.className = "request-card-head";
      row.style.padding = "0.5rem 0.65rem";
      row.style.border = "1px solid var(--border)";
      row.style.borderRadius = "8px";
      const txt = document.createElement("span");
      txt.textContent = it.name + (it.price_info ? " — " + it.price_info : "") + (it.governorate ? " (" + (tr["gov_" + it.governorate] || it.governorate) + ")" : "");
      const del = document.createElement("button");
      del.type = "button";
      del.className = "btn btn-warn";
      del.textContent = tr.btn_delete || "Delete";
      del.addEventListener("click", async () => {
        await PD.postJson("/api/admin/supplies/" + it.id, null, "DELETE");
        loadAdminSupplies();
      });
      row.append(txt, del);
      host.appendChild(row);
    });
  }

  async function loadAdminConsults() {
    const resp = await fetch("/api/admin/consults");
    if (!resp.ok) return;
    const tr = PD.state.strings;
    const host = document.getElementById("adminConsultsList");
    const empty = document.getElementById("adminConsultsEmpty");
    if (!host) return;
    const items = (await resp.json()).consultations || [];
    host.textContent = "";
    if (empty) empty.classList.toggle("hidden", items.length > 0);
    items.forEach((c) => {
      const card = document.createElement("div");
      card.className = "request-card";
      const head = document.createElement("div");
      head.className = "request-card-head";
      const t = document.createElement("strong");
      t.textContent = "#" + c.id + " — " + PD.displayLabel(c.predicted_label);
      const b = document.createElement("span");
      b.className = "badge " + (c.status === "closed" ? "" : "badge-accent");
      b.textContent = tr["case_status_" + c.status] || c.status;
      head.append(t, b);
      const meta = document.createElement("div");
      meta.className = "muted";
      meta.style.fontSize = "0.86rem";
      meta.textContent = (tr.admin_lbl_farmer || "Farmer") + ": " + (c.farmer_username || "-")
        + " · " + (tr.admin_lbl_eng || "Engineer") + ": " + (c.engineer_username || (tr.admin_unassigned || "Unassigned"))
        + " · " + String(c.created_at || "").slice(0, 10);
      const img = document.createElement("img");
      img.src = "/api/consults/" + c.id + "/image";
      img.alt = PD.displayLabel(c.predicted_label);
      img.className = "zoomable-img";
      img.style.maxInlineSize = "220px";
      img.style.maxBlockSize = "150px";
      img.style.objectFit = "cover";
      img.style.borderRadius = "8px";
      img.style.border = "1px solid var(--border)";
      img.style.display = "block";
      img.addEventListener("click", () => PD.openLightbox(img.src, "#" + c.id + " — " + PD.displayLabel(c.predicted_label)));
      const noteEl = c.farmer_note ? document.createElement("div") : null;
      if (noteEl) {
        noteEl.className = "muted";
        noteEl.style.fontSize = "0.85rem";
        noteEl.textContent = (tr.admin_note_lbl || "Note") + ": " + c.farmer_note;
      }
      const acts = document.createElement("div");
      acts.className = "chips";
      const del = document.createElement("button");
      del.type = "button";
      del.className = "btn btn-warn";
      del.textContent = tr.btn_delete || "Delete";
      del.addEventListener("click", async () => {
        if (!window.confirm(tr.admin_confirm_del || "Delete this item?")) return;
        await PD.postJson("/api/admin/consults/" + c.id, null, "DELETE");
        loadAdminConsults();
        loadDashboard();
      });
      acts.appendChild(del);
      card.append(head, meta, img);
      if (noteEl) card.appendChild(noteEl);
      card.appendChild(acts);
      host.appendChild(card);
    });
    const tabBtn = document.querySelector('#adminTabBar [data-tab="consults"]');
    if (tabBtn) tabBtn.textContent = (tr.admin_consults_title || "Consultations") + " (" + items.length + ")";
  }

  async function loadAdminContacts() {
    const resp = await fetch("/api/admin/contact-messages");
    if (!resp.ok) return;
    const tr = PD.state.strings;
    const host = document.getElementById("adminContactsList");
    const empty = document.getElementById("adminContactsEmpty");
    if (!host) return;
    const items = (await resp.json()).messages || [];
    host.textContent = "";
    if (empty) empty.classList.toggle("hidden", items.length > 0);
    items.forEach((m) => {
      const card = document.createElement("div");
      card.className = "request-card";
      const head = document.createElement("div");
      head.className = "request-card-head";
      const t = document.createElement("strong");
      t.textContent = (m.subject || "-") + " — " + (m.name || "");
      const dt = document.createElement("span");
      dt.className = "muted";
      dt.style.fontSize = "0.8rem";
      dt.textContent = String(m.created_at || "").slice(0, 10);
      head.append(t, dt);
      const em = document.createElement("div");
      em.className = "muted";
      em.style.fontSize = "0.84rem";
      em.textContent = m.email || "";
      const body = document.createElement("div");
      body.style.fontSize = "0.9rem";
      body.textContent = m.message || "";
      const acts = document.createElement("div");
      acts.className = "chips";
      const del = document.createElement("button");
      del.type = "button";
      del.className = "btn btn-warn";
      del.textContent = tr.btn_delete || "Delete";
      del.addEventListener("click", async () => {
        if (!window.confirm(tr.admin_confirm_del || "Delete this item?")) return;
        await PD.postJson("/api/admin/contact-messages/" + m.id, null, "DELETE");
        loadAdminContacts();
      });
      acts.appendChild(del);
      card.append(head, em, body, acts);
      host.appendChild(card);
    });
  }

  async function loadAdminJobs() {
    const resp = await fetch("/api/jobs");
    if (!resp.ok) return;
    const tr = PD.state.strings;
    const host = document.getElementById("adminJobsList");
    const empty = document.getElementById("adminJobsEmpty");
    if (!host) return;
    const items = (await resp.json()).jobs || [];
    host.textContent = "";
    if (empty) empty.classList.toggle("hidden", items.length > 0);
    items.forEach((j) => {
      const row = document.createElement("div");
      row.className = "request-card";
      const txt = document.createElement("span");
      txt.textContent = (j.title || "") + (j.governorate ? " — " + (tr["gov_" + j.governorate] || j.governorate) : "") + (j.contact_phone ? " · " + j.contact_phone : "");
      const del = document.createElement("button");
      del.type = "button";
      del.className = "btn btn-warn";
      del.textContent = tr.btn_delete || "Delete";
      del.addEventListener("click", async () => {
        if (!window.confirm(tr.admin_confirm_del || "Delete this item?")) return;
        await PD.postJson("/api/jobs/" + j.id, null, "DELETE");
        loadAdminJobs();
      });
      row.append(txt, del);
      host.appendChild(row);
    });
  }

  async function loadAdminMarket() {
    const resp = await fetch("/api/market");
    if (!resp.ok) return;
    const tr = PD.state.strings;
    const host = document.getElementById("adminMarketList");
    const empty = document.getElementById("adminMarketEmpty");
    if (!host) return;
    const items = (await resp.json()).listings || [];
    host.textContent = "";
    if (empty) empty.classList.toggle("hidden", items.length > 0);
    items.forEach((m) => {
      const row = document.createElement("div");
      row.className = "request-card";
      const txt = document.createElement("span");
      txt.textContent = (m.crop || "") + " — " + (m.quantity_text || "") + (m.price_text ? " · " + m.price_text : "") + (m.governorate ? " (" + (tr["gov_" + m.governorate] || m.governorate) + ")" : "");
      const del = document.createElement("button");
      del.type = "button";
      del.className = "btn btn-warn";
      del.textContent = tr.btn_delete || "Delete";
      del.addEventListener("click", async () => {
        if (!window.confirm(tr.admin_confirm_del || "Delete this item?")) return;
        await PD.postJson("/api/market/" + m.id, null, "DELETE");
        loadAdminMarket();
      });
      row.append(txt, del);
      host.appendChild(row);
    });
  }

  PD.onReady(async () => {
    await PD.initCommon(() => {
      if (window.PDWeather) PDWeather.fillGovSelect(document.getElementById("admSpGov"), document.getElementById("admSpGov").value || "cairo");
      loadDashboard();
      loadAdminTickets();
      loadAdminSupplies();
      loadAdminConsults();
      loadAdminContacts();
      loadAdminJobs();
      loadAdminMarket();
    });
    if (!PD.state.user || PD.state.user.role !== "admin") {
      document.getElementById("adminDenied").classList.remove("hidden");
      return;
    }
    document.getElementById("adminContent").classList.remove("hidden");
    if (window.PDWeather) PDWeather.fillGovSelect(document.getElementById("admSpGov"), "cairo");
    const addSp = document.getElementById("admSpAddBtn");
    if (addSp) {
      addSp.addEventListener("click", async () => {
        const ok = PD.validateFields([
          { id: "admSpName", label: PD.state.strings.adm_sp_name || "Item name" },
        ], document.getElementById("admSpErr"));
        if (!ok) return;
        const resp = await PD.postJson("/api/admin/supplies", {
          category: document.getElementById("admSpCat").value,
          governorate: document.getElementById("admSpGov").value,
          name: document.getElementById("admSpName").value,
          price_info: document.getElementById("admSpPrice").value,
          outlet_location: document.getElementById("admSpLoc").value,
          availability: document.getElementById("admSpAvail").value,
        });
        if (resp.ok) {
          document.getElementById("admSpName").value = "";
          document.getElementById("admSpPrice").value = "";
          document.getElementById("admSpLoc").value = "";
          loadAdminSupplies();
        }
      });
    }
    document.getElementById("userSearch").addEventListener("input", renderUsersTable);
    document.querySelectorAll("#adminRoleFilterBar .tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        roleFilter = btn.getAttribute("data-role") || "all";
        document.querySelectorAll("#adminRoleFilterBar .tab-btn").forEach((x) => x.classList.toggle("active", x === btn));
        renderUsersTable();
      });
    });
    document.getElementById("adminModalCancel").addEventListener("click", () => {
      document.getElementById("adminModal").classList.add("hidden");
    });
    document.getElementById("adminModalConfirm").addEventListener("click", async () => {
      const reason = document.getElementById("adminReasonInput").value || "";
      document.getElementById("adminModal").classList.add("hidden");
      if (pendingAction) await pendingAction(reason);
    });
    const switchTab = (tabName) => {
      document.querySelectorAll("#adminTabBar .tab-btn").forEach((b) => {
        b.classList.toggle("active", b.getAttribute("data-tab") === tabName);
      });
      document.querySelectorAll(".admin-panel").forEach((p) => {
        p.classList.toggle("hidden", p.getAttribute("data-panel") !== tabName);
      });
    };
    document.querySelectorAll("#adminTabBar .tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        switchTab(btn.getAttribute("data-tab") || "overview");
      });
    });
    switchTab("overview");
    await Promise.all([loadDashboard(), loadAdminTickets(), loadAdminSupplies(), loadAdminConsults(), loadAdminContacts(), loadAdminJobs(), loadAdminMarket()]);
  });
})();
